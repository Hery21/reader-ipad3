#import "RDLocation.h"
#import "RDTest.h"

static NSArray *Lengths(NSUInteger a, NSUInteger b, NSUInteger c) {
    return @[
        [NSNumber numberWithUnsignedInteger:a], [NSNumber numberWithUnsignedInteger:b],
        [NSNumber numberWithUnsignedInteger:c]
    ];
}

RDTest(locationsCompareByValue) {
    RDLocation *a = [RDLocation locationWithSpineIndex:2 offset:40];
    RDLocation *b = [RDLocation locationWithSpineIndex:2 offset:40];
    RDAssertTrue([a isEqual:b]);
    RDAssertEqualInt(a.hash, b.hash);
    RDAssertTrue(![a isEqual:[RDLocation locationWithSpineIndex:2 offset:41]]);
    RDAssertTrue(![a isEqual:[RDLocation locationWithSpineIndex:3 offset:40]]);
    RDAssertTrue(![a isEqual:@"not a location"]);
}

RDTest(locationsRoundTripThroughADictionary) {
    RDLocation *location = [RDLocation locationWithSpineIndex:7 offset:18674];
    NSDictionary *dictionary = [location dictionaryRepresentation];
    RDAssertEqualObjects(location, [RDLocation locationFromDictionary:dictionary]);
    // The stored form is plain JSON: numbers under stable names.
    RDAssertEqualObjects([NSNumber numberWithInt:7], [dictionary objectForKey:@"spine"]);
    RDAssertEqualObjects([NSNumber numberWithInt:18674], [dictionary objectForKey:@"offset"]);
}

RDTest(locationsRejectDictionariesThatAreNotLocations) {
    NSNumber *one = [NSNumber numberWithInt:1];
    NSNumber *minusOne = [NSNumber numberWithInt:-1];
    NSNumber *half = [NSNumber numberWithDouble:1.5];
    NSArray *bad = @[
        [NSDictionary dictionary],
        @{@"spine" : one},
        @{@"offset" : one},
        @{@"spine" : @"1", @"offset" : one},
        @{@"spine" : one, @"offset" : minusOne},
        @{@"spine" : minusOne, @"offset" : one},
        @{@"spine" : half, @"offset" : one},
    ];
    for (NSDictionary *dictionary in bad)
        RDAssertTrue([RDLocation locationFromDictionary:dictionary] == nil);
    RDAssertTrue([RDLocation locationFromDictionary:(NSDictionary *)@"nope"] == nil);
    NSDictionary *withExtra = @{@"spine" : one, @"offset" : one, @"extra" : @"ignored"};
    RDAssertTrue([RDLocation locationFromDictionary:withExtra] != nil);
}

RDTest(progressIsTheShareOfTextBeforeTheLocation) {
    RDBookProgress *progress =
        [[RDBookProgress alloc] initWithChapterLengths:Lengths(100, 300, 600)];
    RDAssertEqualInt(
        0, (long long)([progress fractionAtLocation:[RDLocation locationWithSpineIndex:0
                                                                                offset:0]] *
                       1000));
    RDAssertEqualInt(
        50, (long long)([progress fractionAtLocation:[RDLocation locationWithSpineIndex:0
                                                                                 offset:50]] *
                        1000));
    RDAssertEqualInt(
        100, (long long)([progress fractionAtLocation:[RDLocation locationWithSpineIndex:1
                                                                                  offset:0]] *
                         1000));
    RDAssertEqualInt(
        250, (long long)([progress fractionAtLocation:[RDLocation locationWithSpineIndex:1
                                                                                  offset:150]] *
                         1000));
    RDAssertEqualInt(
        1000, (long long)([progress fractionAtLocation:[RDLocation locationWithSpineIndex:2
                                                                                   offset:600]] *
                          1000));
}

RDTest(progressClampsLocationsOutsideTheBook) {
    RDBookProgress *progress =
        [[RDBookProgress alloc] initWithChapterLengths:Lengths(100, 300, 600)];
    // An offset past the end of its chapter means the end of that chapter.
    RDAssertEqualInt(
        100, (long long)([progress fractionAtLocation:[RDLocation locationWithSpineIndex:0
                                                                                  offset:99999]] *
                         1000));
    // A chapter past the end of the book means the end of the book.
    RDAssertEqualInt(
        1000, (long long)([progress fractionAtLocation:[RDLocation locationWithSpineIndex:9
                                                                                   offset:0]] *
                          1000));
}

RDTest(progressOfABookWithNoTextIsZero) {
    RDBookProgress *empty = [[RDBookProgress alloc] initWithChapterLengths:Lengths(0, 0, 0)];
    RDAssertEqualInt(
        0, (long long)([empty fractionAtLocation:[RDLocation locationWithSpineIndex:1 offset:5]] *
                       1000));
    RDLocation *start = [empty locationAtFraction:0.7];
    RDAssertEqualInt(0, start.spineIndex);
    RDAssertEqualInt(0, start.offset);
    RDBookProgress *none = [[RDBookProgress alloc] initWithChapterLengths:@[]];
    RDAssertEqualInt(
        0, (long long)([none fractionAtLocation:[RDLocation locationWithSpineIndex:0 offset:0]] *
                       1000));
}

RDTest(aFractionMapsBackToALocation) {
    RDBookProgress *progress =
        [[RDBookProgress alloc] initWithChapterLengths:Lengths(100, 300, 600)];
    RDLocation *middle = [progress locationAtFraction:0.25];
    RDAssertEqualInt(1, middle.spineIndex);
    RDAssertEqualInt(150, middle.offset);
    RDLocation *boundary = [progress
        locationAtFraction:0.1]; // exactly where chapter 1 starts: the reader is in chapter 1
    RDAssertEqualInt(1, boundary.spineIndex);
    RDAssertEqualInt(0, boundary.offset);
    RDLocation *start = [progress locationAtFraction:0];
    RDAssertEqualInt(0, start.spineIndex);
    RDAssertEqualInt(0, start.offset);
    RDLocation *end = [progress locationAtFraction:1];
    RDAssertEqualInt(2, end.spineIndex);
    RDAssertEqualInt(600, end.offset);
    RDAssertEqualObjects(end, [progress locationAtFraction:7.5]);
    RDAssertEqualObjects(start, [progress locationAtFraction:-3]);
}

RDTest(locationAndFractionRoundTrip) {
    RDBookProgress *progress = [[RDBookProgress alloc] initWithChapterLengths:Lengths(120, 0, 880)];
    for (NSUInteger spine = 0; spine < 3; spine += 2) {
        for (NSUInteger offset = 0; offset <= (spine == 0 ? 119 : 879); offset += 37) {
            RDLocation *location = [RDLocation locationWithSpineIndex:spine offset:offset];
            RDAssertEqualObjects(
                location, [progress locationAtFraction:[progress fractionAtLocation:location]]);
        }
    }
}

RDTest(aFractionAtTheEndSkipsTrailingChaptersWithoutText) {
    RDBookProgress *progress = [[RDBookProgress alloc] initWithChapterLengths:Lengths(100, 0, 0)];
    RDLocation *end = [progress locationAtFraction:1];
    RDAssertEqualInt(0, end.spineIndex);
    RDAssertEqualInt(100, end.offset);
}

RDTest(aNonsenseFractionIsHandledWithoutCrashing) {
    RDBookProgress *progress =
        [[RDBookProgress alloc] initWithChapterLengths:Lengths(100, 300, 600)];
    RDLocation *start = [progress locationAtFraction:0];
    RDLocation *end = [progress locationAtFraction:1];
    RDAssertEqualObjects(start, [progress locationAtFraction:NAN]);
    RDAssertEqualObjects(end, [progress locationAtFraction:1e30]);
    RDAssertEqualObjects(end, [progress locationAtFraction:INFINITY]);
    RDAssertEqualObjects(start, [progress locationAtFraction:-INFINITY]);
}

RDTest(aFractionBetweenCharactersRoundsToTheNearestOne) {
    RDBookProgress *progress = [[RDBookProgress alloc] initWithChapterLengths:Lengths(1000, 0, 0)];
    RDAssertEqualInt(137, [progress locationAtFraction:0.1374].offset);
    RDAssertEqualInt(138, [progress locationAtFraction:0.1376].offset);
}

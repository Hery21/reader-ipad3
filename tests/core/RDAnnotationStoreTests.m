#import "RDAnnotationStore.h"
#import "RDTest.h"

static RDHighlight *Add(RDAnnotationStore *store, NSUInteger spine, NSUInteger start,
                        NSUInteger end) {
    return [store addHighlightInSpine:spine start:start end:end quote:@"quoted text" colorIndex:1];
}

RDTest(aNewStoreIsEmpty) {
    RDAnnotationStore *store = [RDAnnotationStore emptyStore];
    RDAssertEqualInt(0, store.highlights.count);
    RDAssertEqualInt(0, store.bookmarks.count);
    RDAssertEqualInt(0, store.pins.count);
    RDAssertTrue(store.position == nil);
}

RDTest(addingAHighlightKeepsWhatWasGiven) {
    RDAnnotationStore *store = [RDAnnotationStore emptyStore];
    RDHighlight *highlight = [store addHighlightInSpine:3
                                                  start:120
                                                    end:150
                                                  quote:@"a bright cold day"
                                             colorIndex:2];
    RDAssertTrue(highlight != nil);
    RDAssertEqualInt(3, highlight.spineIndex);
    RDAssertEqualInt(120, highlight.start);
    RDAssertEqualInt(150, highlight.end);
    RDAssertEqualObjects(@"a bright cold day", highlight.quote);
    RDAssertEqualInt(2, highlight.colorIndex);
    RDAssertTrue(highlight.note == nil);
    RDAssertTrue(highlight.created > 0);
    RDAssertEqualInt(1, store.highlights.count);
}

RDTest(highlightsGetDistinctIdentifiers) {
    RDAnnotationStore *store = [RDAnnotationStore emptyStore];
    RDHighlight *first = Add(store, 0, 0, 5);
    RDHighlight *second = Add(store, 0, 0, 5); // the same range twice is allowed
    RDAssertTrue(first.identifier.length > 0);
    RDAssertTrue(![first.identifier isEqualToString:second.identifier]);
    RDAssertEqualInt(2, store.highlights.count);
}

RDTest(invalidHighlightsAreRefused) {
    RDAnnotationStore *store = [RDAnnotationStore emptyStore];
    RDAssertTrue([store addHighlightInSpine:0 start:10 end:10 quote:@"x"
                                 colorIndex:0] == nil); // empty range
    RDAssertTrue([store addHighlightInSpine:0 start:11 end:10 quote:@"x"
                                 colorIndex:0] == nil); // backwards
    RDAssertTrue([store addHighlightInSpine:0
                                      start:1
                                        end:5
                                      quote:@"x"
                                 colorIndex:RDHighlightColorCount] == nil);
    RDAssertTrue([store addHighlightInSpine:0
                                      start:1
                                        end:5
                                      quote:@"x"
                                 colorIndex:RDHighlightColorCount - 1] != nil);
    RDAssertEqualInt(1, store.highlights.count);
}

RDTest(highlightsAreListedInReadingOrder) {
    RDAnnotationStore *store = [RDAnnotationStore emptyStore];
    Add(store, 2, 50, 60);
    Add(store, 0, 90, 99);
    Add(store, 2, 10, 20);
    Add(store, 0, 5, 8);
    NSMutableArray *order = [NSMutableArray array];
    for (RDHighlight *h in store.highlights)
        [order addObject:[NSString stringWithFormat:@"%lu:%lu", (unsigned long)h.spineIndex,
                                                    (unsigned long)h.start]];
    NSArray *expected = @[ @"0:5", @"0:90", @"2:10", @"2:50" ];
    RDAssertEqualObjects(expected, order);
    RDAssertEqualInt(2, [store highlightsInSpine:2].count);
    RDAssertEqualInt(0, [store highlightsInSpine:1].count);
    RDAssertEqualInt(10, [[[store highlightsInSpine:2] objectAtIndex:0] start]);
}

RDTest(aHighlightCanBeRemovedByIdentifier) {
    RDAnnotationStore *store = [RDAnnotationStore emptyStore];
    RDHighlight *keep = Add(store, 0, 0, 5);
    RDHighlight *drop = Add(store, 0, 10, 15);
    RDAssertTrue([store removeHighlightWithIdentifier:drop.identifier]);
    RDAssertEqualInt(1, store.highlights.count);
    RDAssertEqualObjects(keep.identifier, [[store.highlights objectAtIndex:0] identifier]);
    RDAssertTrue(![store removeHighlightWithIdentifier:drop.identifier]); // already gone
    RDAssertTrue(![store removeHighlightWithIdentifier:@"never existed"]);
}

RDTest(highlightsSurviveTheDictionaryForm) {
    RDAnnotationStore *store = [RDAnnotationStore emptyStore];
    RDHighlight *original = [store addHighlightInSpine:4
                                                 start:7
                                                   end:99
                                                 quote:@"café 日本 \"quoted\""
                                            colorIndex:3];
    NSDictionary *form = [store dictionaryRepresentation];
    NSError *error = nil;
    RDAnnotationStore *copy = [RDAnnotationStore storeFromDictionary:form error:&error];
    RDAssertTrue(copy != nil);
    RDAssertEqualInt(1, copy.highlights.count);
    RDHighlight *restored = [copy.highlights objectAtIndex:0];
    RDAssertEqualObjects(original.identifier, restored.identifier);
    RDAssertEqualInt(4, restored.spineIndex);
    RDAssertEqualInt(7, restored.start);
    RDAssertEqualInt(99, restored.end);
    RDAssertEqualObjects(original.quote, restored.quote);
    RDAssertEqualInt(3, restored.colorIndex);
    RDAssertEqualInt((long long)original.created, (long long)restored.created);
}

static NSDictionary *HighlightForm(NSUInteger start, NSUInteger end, NSUInteger color) {
    return @{
        @"id" : [NSString stringWithFormat:@"h-%lu-%lu", (unsigned long)start, (unsigned long)end],
        @"spine" : [NSNumber numberWithInt:0],
        @"start" : [NSNumber numberWithUnsignedInteger:start],
        @"end" : [NSNumber numberWithUnsignedInteger:end],
        @"quote" : @"q",
        @"color" : [NSNumber numberWithUnsignedInteger:color],
        @"created" : [NSNumber numberWithDouble:1000],
    };
}

static NSDictionary *FileForm(NSNumber *version, NSArray *highlights) {
    return @{@"version" : version, @"highlights" : highlights};
}

RDTest(highlightsAreOrderedByStartNotByEnd) {
    RDAnnotationStore *store = [RDAnnotationStore emptyStore];
    [store addHighlightInSpine:0 start:10 end:20 quote:@"short" colorIndex:0];
    [store addHighlightInSpine:0 start:5 end:100 quote:@"long" colorIndex:0];
    RDAssertEqualInt(5, [[store.highlights objectAtIndex:0] start]);
}

RDTest(loadingSortsHighlightsIntoReadingOrder) {
    NSDictionary *form =
        FileForm([NSNumber numberWithInt:1],
                 @[ HighlightForm(50, 60, 0), HighlightForm(5, 100, 0), HighlightForm(10, 20, 0) ]);
    RDAnnotationStore *store = [RDAnnotationStore storeFromDictionary:form error:NULL];
    RDAssertEqualInt(5, [[store.highlights objectAtIndex:0] start]);
    RDAssertEqualInt(10, [[store.highlights objectAtIndex:1] start]);
    RDAssertEqualInt(50, [[store.highlights objectAtIndex:2] start]);
}

RDTest(loadingRefusesMalformedHighlights) {
    NSNumber *one = [NSNumber numberWithInt:1];
    NSMutableDictionary *noId = [HighlightForm(1, 5, 0) mutableCopy];
    [noId removeObjectForKey:@"id"];
    NSMutableDictionary *badNote = [HighlightForm(1, 5, 0) mutableCopy];
    [badNote setObject:[NSNumber numberWithInt:5] forKey:@"note"];
    NSMutableDictionary *negative = [HighlightForm(1, 5, 0) mutableCopy];
    [negative setObject:[NSNumber numberWithInt:-1] forKey:@"spine"];
    NSArray *bad = @[
        HighlightForm(5, 5, 0), HighlightForm(9, 5, 0), HighlightForm(1, 5, RDHighlightColorCount),
        noId, badNote, negative, @"not a dictionary"
    ];
    for (id form in bad) {
        NSError *error = nil;
        RDAssertTrue([RDAnnotationStore
                         storeFromDictionary:FileForm(one, @[ HighlightForm(1, 2, 0), form ])
                                       error:&error] == nil);
        RDAssertEqualInt(RDAnnotationErrorCorrupt, error.code);
    }
}

RDTest(loadingRefusesFilesThatAreNotAnnotationFiles) {
    NSArray *bad = @[ [NSDictionary dictionary], @{@"highlights" : @[]}, @{@"version" : @"1"} ];
    for (NSDictionary *form in bad) {
        NSError *error = nil;
        RDAssertTrue([RDAnnotationStore storeFromDictionary:form error:&error] == nil);
        RDAssertEqualInt(RDAnnotationErrorCorrupt, error.code);
    }
}

RDTest(aNewerFileVersionIsReportedNotMisread) {
    NSError *error = nil;
    NSDictionary *future = FileForm([NSNumber numberWithInt:2], @[ HighlightForm(1, 5, 0) ]);
    RDAssertTrue([RDAnnotationStore storeFromDictionary:future error:&error] == nil);
    RDAssertEqualInt(RDAnnotationErrorUnsupportedVersion, error.code);
}

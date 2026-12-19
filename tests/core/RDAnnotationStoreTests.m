#import "RDAnnotationStore.h"
#import "RDTest.h"
#import <unistd.h>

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

// ---- editing highlights ----

RDTest(aHighlightsColourCanBeChanged) {
    RDAnnotationStore *store = [RDAnnotationStore emptyStore];
    RDHighlight *original = Add(store, 2, 10, 20);
    RDHighlight *changed = [store setColorIndex:4 forHighlightWithIdentifier:original.identifier];
    RDAssertEqualInt(4, changed.colorIndex);
    RDAssertEqualObjects(original.identifier, changed.identifier);
    RDAssertEqualInt(10, changed.start);
    RDAssertEqualInt(20, changed.end);
    RDAssertEqualObjects(original.quote, changed.quote);
    RDAssertEqualInt((long long)original.created, (long long)changed.created);
    RDAssertEqualInt(4, [[store.highlights objectAtIndex:0] colorIndex]);
    RDAssertEqualInt(1, store.highlights.count);
}

RDTest(changingToAnInvalidColourOrUnknownHighlightDoesNothing) {
    RDAnnotationStore *store = [RDAnnotationStore emptyStore];
    RDHighlight *original = Add(store, 0, 1, 5);
    RDAssertTrue([store setColorIndex:RDHighlightColorCount
                     forHighlightWithIdentifier:original.identifier] == nil);
    RDAssertTrue([store setColorIndex:0 forHighlightWithIdentifier:@"unknown"] == nil);
    RDAssertEqualInt(1, [[store.highlights objectAtIndex:0] colorIndex]);
}

RDTest(aNoteCanBeAddedChangedAndRemoved) {
    RDAnnotationStore *store = [RDAnnotationStore emptyStore];
    RDHighlight *highlight = Add(store, 0, 1, 5);
    RDAssertEqualObjects(@"first thought",
                         [[store setNote:@"first thought"
                             forHighlightWithIdentifier:highlight.identifier] note]);
    RDAssertEqualObjects(@"second thought",
                         [[store setNote:@"second thought"
                             forHighlightWithIdentifier:highlight.identifier] note]);
    RDAssertEqualObjects(@"second thought", [[store.highlights objectAtIndex:0] note]);
    RDAssertTrue([[store setNote:nil forHighlightWithIdentifier:highlight.identifier] note] == nil);
    [store setNote:@"again" forHighlightWithIdentifier:highlight.identifier];
    RDAssertTrue([[store setNote:@"" forHighlightWithIdentifier:highlight.identifier] note] == nil);
    [store setNote:@"again" forHighlightWithIdentifier:highlight.identifier];
    RDAssertTrue([[store setNote:@" \n\t "
                     forHighlightWithIdentifier:highlight.identifier] note] == nil);
    RDAssertTrue([store setNote:@"x" forHighlightWithIdentifier:@"unknown"] == nil);
}

RDTest(aNoteSurvivesTheDictionaryFormAndEditsKeepTheRange) {
    RDAnnotationStore *store = [RDAnnotationStore emptyStore];
    RDHighlight *highlight = Add(store, 1, 30, 44);
    [store setNote:@"café — \"why?\"\nsecond line" forHighlightWithIdentifier:highlight.identifier];
    RDAnnotationStore *copy =
        [RDAnnotationStore storeFromDictionary:[store dictionaryRepresentation] error:NULL];
    RDHighlight *restored = [copy.highlights objectAtIndex:0];
    RDAssertEqualObjects(@"café — \"why?\"\nsecond line", restored.note);
    RDAssertEqualInt(30, restored.start);
    RDAssertEqualInt(44, restored.end);
}

// ---- bookmarks ----

RDTest(bookmarksAreKeptInReadingOrderWithOptionalLabels) {
    RDAnnotationStore *store = [RDAnnotationStore emptyStore];
    RDBookmark *late = [store addBookmarkAtLocation:[RDLocation locationWithSpineIndex:3 offset:10]
                                              label:@"the twist"];
    RDBookmark *early = [store addBookmarkAtLocation:[RDLocation locationWithSpineIndex:0 offset:99]
                                               label:nil];
    RDAssertTrue(late.identifier.length > 0);
    RDAssertTrue(![late.identifier isEqualToString:early.identifier]);
    RDAssertTrue(early.label == nil);
    RDAssertEqualObjects(@"the twist", late.label);
    RDAssertEqualInt(2, store.bookmarks.count);
    RDAssertEqualObjects(early.identifier, [[store.bookmarks objectAtIndex:0] identifier]);
    RDAssertEqualObjects(early.location, [RDLocation locationWithSpineIndex:0 offset:99]);
}

RDTest(aBookmarkCanBeRelabelledAndRemoved) {
    RDAnnotationStore *store = [RDAnnotationStore emptyStore];
    RDBookmark *bookmark =
        [store addBookmarkAtLocation:[RDLocation locationWithSpineIndex:1 offset:5] label:@"old"];
    RDAssertEqualObjects(@"new", [[store setLabel:@"new"
                                     forBookmarkWithIdentifier:bookmark.identifier] label]);
    RDAssertTrue([[store setLabel:@"  "
                     forBookmarkWithIdentifier:bookmark.identifier] label] == nil);
    RDAssertEqualInt(1, [[store.bookmarks objectAtIndex:0] location].spineIndex);
    RDAssertTrue([store setLabel:@"x" forBookmarkWithIdentifier:@"unknown"] == nil);
    RDAssertTrue([store removeBookmarkWithIdentifier:bookmark.identifier]);
    RDAssertTrue(![store removeBookmarkWithIdentifier:bookmark.identifier]);
    RDAssertEqualInt(0, store.bookmarks.count);
}

// ---- PDF pins ----

RDTest(pinsLiveOnAPageAtAPointAndAreOrdered) {
    RDAnnotationStore *store = [RDAnnotationStore emptyStore];
    RDPin *lower = [store addPinOnPage:4 x:0.5 y:0.9 text:@"lower"];
    RDPin *upper = [store addPinOnPage:4 x:0.5 y:0.1 text:@"upper"];
    [store addPinOnPage:1 x:0.2 y:0.2 text:@"first page"];
    RDAssertEqualInt(4, lower.page);
    RDAssertTrue(lower.x == 0.5 && lower.y == 0.9);
    RDAssertEqualObjects(@"lower", lower.text);
    NSMutableArray *texts = [NSMutableArray array];
    for (RDPin *pin in store.pins)
        [texts addObject:pin.text];
    NSArray *expected = @[ @"first page", @"upper", @"lower" ];
    RDAssertEqualObjects(expected, texts);
    RDAssertEqualInt(2, [store pinsOnPage:4].count);
    RDAssertEqualObjects(upper.identifier, [[[store pinsOnPage:4] objectAtIndex:0] identifier]);
    RDAssertEqualInt(0, [store pinsOnPage:2].count);
}

RDTest(pinsOutsideThePageAreRefused) {
    RDAnnotationStore *store = [RDAnnotationStore emptyStore];
    RDAssertTrue([store addPinOnPage:0 x:-0.01 y:0.5 text:@"t"] == nil);
    RDAssertTrue([store addPinOnPage:0 x:0.5 y:1.01 text:@"t"] == nil);
    RDAssertTrue([store addPinOnPage:0 x:NAN y:0.5 text:@"t"] == nil);
    RDAssertTrue([store addPinOnPage:0 x:0 y:1 text:@"t"] != nil); // the corners are on the page
    RDAssertEqualInt(1, store.pins.count);
}

RDTest(aPinsTextCanBeChangedAndThePinRemoved) {
    RDAnnotationStore *store = [RDAnnotationStore emptyStore];
    RDPin *pin = [store addPinOnPage:2 x:0.3 y:0.4 text:@"before"];
    RDPin *changed = [store setText:@"after" forPinWithIdentifier:pin.identifier];
    RDAssertEqualObjects(@"after", changed.text);
    RDAssertTrue(changed.x == 0.3 && changed.y == 0.4 && changed.page == 2);
    RDAssertTrue([store setText:@"x" forPinWithIdentifier:@"unknown"] == nil);
    RDAssertTrue([store removePinWithIdentifier:pin.identifier]);
    RDAssertTrue(![store removePinWithIdentifier:pin.identifier]);
}

// ---- position and the whole file ----

RDTest(thePositionCanBeSetAndCleared) {
    RDAnnotationStore *store = [RDAnnotationStore emptyStore];
    [store setPosition:[RDLocation locationWithSpineIndex:5 offset:1234]];
    RDAssertEqualObjects([RDLocation locationWithSpineIndex:5 offset:1234], store.position);
    [store setPosition:nil];
    RDAssertTrue(store.position == nil);
}

RDTest(everythingSurvivesTheDictionaryForm) {
    RDAnnotationStore *store = [RDAnnotationStore emptyStore];
    RDHighlight *highlight = Add(store, 1, 5, 25);
    [store setNote:@"remember" forHighlightWithIdentifier:highlight.identifier];
    [store addBookmarkAtLocation:[RDLocation locationWithSpineIndex:2 offset:7] label:@"here"];
    [store addPinOnPage:9 x:0.25 y:0.75 text:@"pin"];
    [store setPosition:[RDLocation locationWithSpineIndex:2 offset:70]];
    NSError *error = nil;
    RDAnnotationStore *copy =
        [RDAnnotationStore storeFromDictionary:[store dictionaryRepresentation] error:&error];
    RDAssertTrue(copy != nil);
    RDAssertEqualObjects(@"remember", [[copy.highlights objectAtIndex:0] note]);
    RDAssertEqualObjects(@"here", [[copy.bookmarks objectAtIndex:0] label]);
    RDAssertEqualObjects([RDLocation locationWithSpineIndex:2 offset:7],
                         [[copy.bookmarks objectAtIndex:0] location]);
    RDPin *pin = [copy.pins objectAtIndex:0];
    RDAssertTrue(pin.page == 9 && pin.x == 0.25 && pin.y == 0.75);
    RDAssertEqualObjects(@"pin", pin.text);
    RDAssertEqualObjects([RDLocation locationWithSpineIndex:2 offset:70], copy.position);
}

static NSDictionary *PinForm(double x, double y) {
    return @{
        @"id" : @"p",
        @"page" : [NSNumber numberWithInt:1],
        @"x" : [NSNumber numberWithDouble:x],
        @"y" : [NSNumber numberWithDouble:y],
        @"text" : @"t",
        @"created" : [NSNumber numberWithInt:1]
    };
}

static NSDictionary *BookmarkFormWithLabel(id label) {
    return @{
        @"id" : @"b",
        @"location" :
            @{@"spine" : [NSNumber numberWithInt:1], @"offset" : [NSNumber numberWithInt:1]},
        @"label" : label,
        @"created" : [NSNumber numberWithInt:1]
    };
}

RDTest(loadingRefusesMalformedBookmarksPinsAndPosition) {
    NSNumber *one = [NSNumber numberWithInt:1];
    NSArray *bad = @[
        @{@"version" : one,
          @"bookmarks" : @[ @{@"id" : @"b"} ]},
        @{
            @"version" : one,
            @"bookmarks" : @[
                @{@"id" : @"b",
                  @"location" : @{@"spine" : @"x"},
                  @"created" : one}
            ]
        },
        @{
            @"version" : one,
            @"pins" : @[ @{
                @"id" : @"p",
                @"page" : one,
                @"x" : [NSNumber numberWithDouble:2],
                @"y" : one,
                @"text" : @"t",
                @"created" : one
            } ]
        },
        @{@"version" : one,
          @"pins" : @[ PinForm(0.5, -0.2) ]},
        @{@"version" : one,
          @"bookmarks" : @[ BookmarkFormWithLabel([NSNumber numberWithInt:1]) ]},
        @{@"version" : one,
          @"pins" : @[ @"nope" ]},
        @{@"version" : one,
          @"position" : @{@"spine" : one}},
        @{@"version" : one, @"bookmarks" : @"nope"},
    ];
    for (NSDictionary *form in bad) {
        NSError *error = nil;
        RDAssertTrue([RDAnnotationStore storeFromDictionary:form error:&error] == nil);
        RDAssertEqualInt(RDAnnotationErrorCorrupt, error.code);
    }
}

RDTest(loadingSortsBookmarksAndPinsIntoReadingOrder) {
    NSNumber *zero = [NSNumber numberWithInt:0];
    NSDictionary *late = @{
        @"id" : @"b2",
        @"location" : @{@"spine" : [NSNumber numberWithInt:4], @"offset" : zero},
        @"created" : zero
    };
    NSDictionary *early = @{
        @"id" : @"b1",
        @"location" : @{@"spine" : [NSNumber numberWithInt:1], @"offset" : zero},
        @"created" : zero
    };
    NSDictionary *low = @{
        @"id" : @"p2",
        @"page" : zero,
        @"x" : zero,
        @"y" : [NSNumber numberWithDouble:0.8],
        @"text" : @"low",
        @"created" : zero
    };
    NSDictionary *high = @{
        @"id" : @"p1",
        @"page" : zero,
        @"x" : zero,
        @"y" : [NSNumber numberWithDouble:0.1],
        @"text" : @"high",
        @"created" : zero
    };
    NSDictionary *form = @{
        @"version" : [NSNumber numberWithInt:1],
        @"bookmarks" : @[ late, early ],
        @"pins" : @[ low, high ]
    };
    RDAnnotationStore *store = [RDAnnotationStore storeFromDictionary:form error:NULL];
    RDAssertEqualObjects(@"b1", [[store.bookmarks objectAtIndex:0] identifier]);
    RDAssertEqualObjects(@"p1", [[store.pins objectAtIndex:0] identifier]);
}

// ---- saving and loading files ----

static int gDirectoryCounter = 0;

static NSString *TemporaryDirectory(void) {
    NSString *path = [NSTemporaryDirectory()
        stringByAppendingPathComponent:[NSString stringWithFormat:@"rd-annotations-%d-%d", getpid(),
                                                                  gDirectoryCounter++]];
    [[NSFileManager defaultManager] removeItemAtPath:path error:NULL];
    [[NSFileManager defaultManager] createDirectoryAtPath:path
                              withIntermediateDirectories:YES
                                               attributes:nil
                                                    error:NULL];
    return path;
}

static NSData *Bytes(NSString *string) {
    return [string dataUsingEncoding:NSUTF8StringEncoding];
}

static BOOL Exists(NSString *path) {
    return [[NSFileManager defaultManager] fileExistsAtPath:path];
}

RDTest(aMissingFileGivesAnEmptyStoreForThatPath) {
    NSString *path = [TemporaryDirectory() stringByAppendingPathComponent:@"book.json"];
    NSError *error = nil;
    RDAnnotationStore *store = [RDAnnotationStore storeAtPath:path error:&error];
    RDAssertTrue(store != nil);
    RDAssertTrue(error == nil);
    RDAssertEqualObjects(path, store.path);
    RDAssertEqualInt(0, store.highlights.count);
    RDAssertTrue(!store.wasRecovered);
    RDAssertTrue(!store.hasUnsavedChanges);
    RDAssertTrue(!Exists(path)); // loading does not create the file
}

RDTest(savedAnnotationsComeBackFromTheFile) {
    NSString *path = [TemporaryDirectory() stringByAppendingPathComponent:@"book.json"];
    RDAnnotationStore *store = [RDAnnotationStore storeAtPath:path error:NULL];
    RDHighlight *highlight = [store addHighlightInSpine:2
                                                  start:10
                                                    end:40
                                                  quote:@"café 日本"
                                             colorIndex:3];
    [store setNote:@"a note\nwith \"quotes\"" forHighlightWithIdentifier:highlight.identifier];
    [store addBookmarkAtLocation:[RDLocation locationWithSpineIndex:1 offset:8] label:@"mark"];
    [store addPinOnPage:6 x:0.125 y:0.875 text:@"pin"];
    [store setPosition:[RDLocation locationWithSpineIndex:2 offset:33]];
    NSError *error = nil;
    RDAssertTrue([store save:&error]);
    RDAssertTrue(error == nil);

    RDAnnotationStore *reloaded = [RDAnnotationStore storeAtPath:path error:NULL];
    RDAssertTrue(!reloaded.wasRecovered);
    RDHighlight *restored = [reloaded.highlights objectAtIndex:0];
    RDAssertEqualObjects(highlight.identifier, restored.identifier);
    RDAssertEqualObjects(@"café 日本", restored.quote);
    RDAssertEqualObjects(@"a note\nwith \"quotes\"", restored.note);
    RDAssertEqualInt(3, restored.colorIndex);
    RDAssertEqualObjects(@"mark", [[reloaded.bookmarks objectAtIndex:0] label]);
    RDAssertTrue([[reloaded.pins objectAtIndex:0] x] == 0.125);
    RDAssertEqualObjects([RDLocation locationWithSpineIndex:2 offset:33], reloaded.position);
    RDAssertTrue(!reloaded.hasUnsavedChanges);
}

RDTest(thefileIsPlainJSON) {
    NSString *path = [TemporaryDirectory() stringByAppendingPathComponent:@"book.json"];
    RDAnnotationStore *store = [RDAnnotationStore storeAtPath:path error:NULL];
    [store addHighlightInSpine:0 start:1 end:2 quote:@"x" colorIndex:0];
    [store save:NULL];
    id parsed = [NSJSONSerialization JSONObjectWithData:[NSData dataWithContentsOfFile:path]
                                                options:0
                                                  error:NULL];
    RDAssertTrue([parsed isKindOfClass:[NSDictionary class]]);
    RDAssertEqualObjects([NSNumber numberWithInt:1], [parsed objectForKey:@"version"]);
}

RDTest(changesAreTrackedUntilSaved) {
    NSString *path = [TemporaryDirectory() stringByAppendingPathComponent:@"book.json"];
    RDAnnotationStore *store = [RDAnnotationStore storeAtPath:path error:NULL];
    RDAssertTrue(!store.hasUnsavedChanges);
    RDHighlight *highlight = [store addHighlightInSpine:0 start:1 end:5 quote:@"x" colorIndex:0];
    RDAssertTrue(store.hasUnsavedChanges);
    [store save:NULL];
    RDAssertTrue(!store.hasUnsavedChanges);
    [store setPosition:[RDLocation locationWithSpineIndex:0 offset:3]];
    RDAssertTrue(store.hasUnsavedChanges);
    [store save:NULL];
    [store setNote:@"n" forHighlightWithIdentifier:highlight.identifier];
    RDAssertTrue(store.hasUnsavedChanges);
    [store save:NULL];
    [store removeHighlightWithIdentifier:highlight.identifier];
    RDAssertTrue(store.hasUnsavedChanges);
}

RDTest(savingWithoutChangesLeavesTheFileAlone) {
    NSString *path = [TemporaryDirectory() stringByAppendingPathComponent:@"book.json"];
    RDAnnotationStore *store = [RDAnnotationStore storeAtPath:path error:NULL];
    [store addHighlightInSpine:0 start:1 end:5 quote:@"x" colorIndex:0];
    [store save:NULL];
    [[NSFileManager defaultManager] removeItemAtPath:path error:NULL];
    RDAssertTrue([store save:NULL]); // nothing changed, so nothing is written
    RDAssertTrue(!Exists(path));
}

RDTest(savingCreatesMissingFolders) {
    NSString *path = [[TemporaryDirectory() stringByAppendingPathComponent:@"Annotations/deep"]
        stringByAppendingPathComponent:@"book.json"];
    RDAnnotationStore *store = [RDAnnotationStore storeAtPath:path error:NULL];
    [store setPosition:[RDLocation locationWithSpineIndex:0 offset:1]];
    RDAssertTrue([store save:NULL]);
    RDAssertTrue(Exists(path));
}

RDTest(aFailedSaveReportsAnErrorAndKeepsTheChangesUnsaved) {
    NSString *directory = TemporaryDirectory();
    NSString *blocker = [directory stringByAppendingPathComponent:@"file"];
    [Bytes(@"i am a file, not a folder") writeToFile:blocker atomically:YES];
    RDAnnotationStore *store =
        [RDAnnotationStore storeAtPath:[blocker stringByAppendingPathComponent:@"book.json"]
                                 error:NULL];
    [store addHighlightInSpine:0 start:1 end:5 quote:@"x" colorIndex:0];
    NSError *error = nil;
    RDAssertTrue(![store save:&error]);
    RDAssertEqualInt(RDAnnotationErrorIO, error.code);
    RDAssertTrue(store.hasUnsavedChanges);
}

RDTest(aStoreWithoutAPathCannotBeSaved) {
    RDAnnotationStore *store = [RDAnnotationStore emptyStore];
    [store addHighlightInSpine:0 start:1 end:5 quote:@"x" colorIndex:0];
    NSError *error = nil;
    RDAssertTrue(![store save:&error]);
    RDAssertEqualInt(RDAnnotationErrorIO, error.code);
}

RDTest(aCorruptFileIsMovedAsideAndTheStoreStartsEmpty) {
    NSString *directory = TemporaryDirectory();
    NSString *path = [directory stringByAppendingPathComponent:@"book.json"];
    NSData *garbage = Bytes(@"{ this is not json at all");
    [garbage writeToFile:path atomically:YES];
    NSError *error = nil;
    RDAnnotationStore *store = [RDAnnotationStore storeAtPath:path error:&error];
    RDAssertTrue(store != nil);
    RDAssertTrue(store.wasRecovered);
    RDAssertEqualInt(0, store.highlights.count);
    RDAssertTrue(!Exists(path));
    RDAssertEqualObjects(garbage,
                         [NSData dataWithContentsOfFile:[path stringByAppendingString:@".bad"]]);
}

RDTest(aFileWithMalformedContentIsAlsoMovedAside) {
    NSString *path = [TemporaryDirectory() stringByAppendingPathComponent:@"book.json"];
    NSData *wrong = Bytes(@"{\"version\":1,\"highlights\":[{\"id\":\"h\"}]}");
    [wrong writeToFile:path atomically:YES];
    RDAnnotationStore *store = [RDAnnotationStore storeAtPath:path error:NULL];
    RDAssertTrue(store.wasRecovered);
    RDAssertEqualObjects(wrong,
                         [NSData dataWithContentsOfFile:[path stringByAppendingString:@".bad"]]);
    // Saving afterwards writes a fresh, valid file and leaves the quarantined one alone.
    [store addHighlightInSpine:0 start:1 end:5 quote:@"x" colorIndex:0];
    RDAssertTrue([store save:NULL]);
    RDAssertTrue(![RDAnnotationStore storeAtPath:path error:NULL].wasRecovered);
    RDAssertEqualObjects(wrong,
                         [NSData dataWithContentsOfFile:[path stringByAppendingString:@".bad"]]);
}

RDTest(aLaterCorruptionReplacesTheEarlierQuarantinedCopy) {
    NSString *path = [TemporaryDirectory() stringByAppendingPathComponent:@"book.json"];
    [Bytes(@"first bad") writeToFile:path atomically:YES];
    [RDAnnotationStore storeAtPath:path error:NULL];
    [Bytes(@"second bad") writeToFile:path atomically:YES];
    RDAssertTrue([RDAnnotationStore storeAtPath:path error:NULL].wasRecovered);
    RDAssertEqualObjects(Bytes(@"second bad"),
                         [NSData dataWithContentsOfFile:[path stringByAppendingString:@".bad"]]);
}

RDTest(aFileFromANewerAppIsNeverTouched) {
    NSString *path = [TemporaryDirectory() stringByAppendingPathComponent:@"book.json"];
    NSData *future = Bytes(@"{\"version\":99,\"highlights\":[],\"somethingNew\":true}");
    [future writeToFile:path atomically:YES];
    NSError *error = nil;
    RDAssertTrue([RDAnnotationStore storeAtPath:path error:&error] == nil);
    RDAssertEqualInt(RDAnnotationErrorUnsupportedVersion, error.code);
    RDAssertEqualObjects(future, [NSData dataWithContentsOfFile:path]);
    RDAssertTrue(!Exists([path stringByAppendingString:@".bad"]));
}

RDTest(aPathThatCannotBeReadIsAnErrorNotACorruptFile) {
    NSString *path = [TemporaryDirectory() stringByAppendingPathComponent:@"book.json"];
    [[NSFileManager defaultManager]
              createDirectoryAtPath:path
        withIntermediateDirectories:YES
                         attributes:nil
                              error:NULL]; // a folder where the file should be
    NSError *error = nil;
    RDAssertTrue([RDAnnotationStore storeAtPath:path error:&error] == nil);
    RDAssertEqualInt(RDAnnotationErrorIO, error.code);
    BOOL isDirectory = NO;
    RDAssertTrue([[NSFileManager defaultManager] fileExistsAtPath:path isDirectory:&isDirectory] &&
                 isDirectory);
    RDAssertTrue(!Exists([path stringByAppendingString:@".bad"]));
}

static RDBookmark *Mark(RDAnnotationStore *store, NSUInteger spine, NSUInteger offset) {
    return [store addBookmarkAtLocation:[RDLocation locationWithSpineIndex:spine offset:offset]
                                  label:nil];
}

RDTest(bookmarksOnAPageAreThoseInsideItsRange) {
    RDAnnotationStore *store = [RDAnnotationStore emptyStore];
    Mark(store, 1, 100);
    RDBookmark *inside = Mark(store, 2, 100);
    Mark(store, 2, 200); // the next page starts here
    Mark(store, 2, 99);
    NSArray *found = [store bookmarksInSpine:2 from:100 to:200];
    RDAssertEqualInt(1, found.count);
    RDAssertEqualObjects(inside.identifier, [[found objectAtIndex:0] identifier]);
    RDAssertEqualInt(0, [store bookmarksInSpine:3 from:0 to:1000].count);
}

RDTest(annotationsInReadingOrderMixHighlightsAndBookmarks) {
    RDAnnotationStore *store = [RDAnnotationStore emptyStore];
    RDHighlight *second = Add(store, 0, 50, 60);
    RDBookmark *third = Mark(store, 1, 0);
    RDBookmark *first = Mark(store, 0, 10);
    RDHighlight *fourth = Add(store, 1, 0, 5); // same place as a bookmark: the bookmark comes first
    NSArray *all = store.annotationsInReadingOrder;
    RDAssertEqualInt(4, all.count);
    RDAssertTrue([all objectAtIndex:0] == first);
    RDAssertTrue([all objectAtIndex:1] == second);
    RDAssertTrue([all objectAtIndex:2] == third);
    RDAssertTrue([all objectAtIndex:3] == fourth);
}

RDTest(readingOrderComparesChaptersBeforeOffsets) {
    RDAnnotationStore *store = [RDAnnotationStore emptyStore];
    RDHighlight *later = Add(store, 1, 5, 9);
    RDBookmark *earlier = Mark(store, 0, 999); // a bigger offset, but an earlier chapter
    NSArray *all = store.annotationsInReadingOrder;
    RDAssertTrue([all objectAtIndex:0] == earlier);
    RDAssertTrue([all objectAtIndex:1] == later);
}

RDTest(pdfMarksAreBookmarksAndPinsInPageOrder) {
    RDAnnotationStore *store = [RDAnnotationStore emptyStore];
    RDPin *lowOnTwo = [store addPinOnPage:2 x:0.5 y:0.9 text:@"low"];
    RDPin *highOnTwo = [store addPinOnPage:2 x:0.5 y:0.1 text:@"high"];
    RDBookmark *two = Mark(store, 2, 0);
    RDBookmark *zero = Mark(store, 0, 0);
    RDPin *five = [store addPinOnPage:5 x:0.1 y:0.5 text:@"five"];
    NSArray *marks = store.pdfMarksInPageOrder;
    RDAssertEqualInt(5, marks.count);
    RDAssertTrue([marks objectAtIndex:0] == zero);
    RDAssertTrue([marks objectAtIndex:1] == two); // a page's bookmark before its pins
    RDAssertTrue([marks objectAtIndex:2] == highOnTwo);
    RDAssertTrue([marks objectAtIndex:3] == lowOnTwo);
    RDAssertTrue([marks objectAtIndex:4] == five);
}

RDTest(pdfMarksPutAPagesHighlightsBetweenItsBookmarkAndItsPins) {
    RDAnnotationStore *store = [RDAnnotationStore emptyStore];
    RDPin *pinOnTwo = [store addPinOnPage:2 x:0.5 y:0.5 text:@"pin"];
    RDHighlight *secondOnTwo = Add(store, 2, 50, 60);
    RDHighlight *firstOnTwo = Add(store, 2, 5, 9);
    RDBookmark *markOnTwo = Mark(store, 2, 0);
    RDHighlight *onOne = Add(store, 1, 1, 3);
    RDPin *onThree = [store addPinOnPage:3 x:0.1 y:0.1 text:@"three"];
    NSArray *marks = store.pdfMarksInPageOrder;
    RDAssertEqualInt(6, marks.count);
    RDAssertTrue([marks objectAtIndex:0] == onOne);
    RDAssertTrue([marks objectAtIndex:1] == markOnTwo);
    RDAssertTrue([marks objectAtIndex:2] == firstOnTwo);
    RDAssertTrue([marks objectAtIndex:3] == secondOnTwo);
    RDAssertTrue([marks objectAtIndex:4] == pinOnTwo);
    RDAssertTrue([marks objectAtIndex:5] == onThree);
}

RDTest(pdfMarksKeepEverythingWhicheverListEndsFirst) {
    RDAnnotationStore *store = [RDAnnotationStore emptyStore];
    RDBookmark *late = Mark(store, 4, 0);
    RDPin *early = [store addPinOnPage:1 x:0.5 y:0.5 text:@"early"];
    RDHighlight *last = Add(store, 9, 1, 2);
    NSArray *marks = store.pdfMarksInPageOrder;
    RDAssertEqualInt(3, marks.count);
    RDAssertTrue([marks objectAtIndex:0] == early); // a pin before the first bookmark
    RDAssertTrue([marks objectAtIndex:1] == late);
    RDAssertTrue([marks objectAtIndex:2] == last); // a highlight after everything else
}

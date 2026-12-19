#import "RDEPUBFixture.h"
#import "RDLibrary.h"
#import "RDLibraryQuery.h"
#import "RDTest.h"
#import <unistd.h>

static int gQueryCounter = 0;

static RDLibrary *Fresh(void) {
    NSString *path = [NSTemporaryDirectory()
        stringByAppendingPathComponent:[NSString stringWithFormat:@"rd-query-%d-%d", getpid(),
                                                                  gQueryCounter++]];
    [[NSFileManager defaultManager] removeItemAtPath:path error:NULL];
    [[NSFileManager defaultManager] createDirectoryAtPath:path
                              withIntermediateDirectories:YES
                                               attributes:nil
                                                    error:NULL];
    return [RDLibrary libraryAtPath:[path stringByAppendingPathComponent:@"Library"] error:NULL];
}

/// Adds a book and records its reading: `progress` 0 leaves it unread, `read` is its last-read
/// time.
static RDBook *Add(RDLibrary *library, NSString *title, NSString *author, double progress,
                   NSTimeInterval read) {
    NSString *file = [NSTemporaryDirectory()
        stringByAppendingPathComponent:[NSString stringWithFormat:@"rd-query-%d-%d.epub", getpid(),
                                                                  gQueryCounter++]];
    [[RDEPUBFixture epubDataWithTitle:title author:author
                                cover:nil] writeToFile:file atomically:YES];
    RDBook *book = [library importBookAtPath:file isNew:NULL error:NULL];
    return read > 0 ? [library recordReadingOfBook:book progress:progress at:read] : book;
}

static NSString *Titles(NSArray *books) {
    NSMutableArray *titles = [NSMutableArray array];
    for (RDBook *book in books)
        [titles addObject:book.title];
    return [titles componentsJoinedByString:@","];
}

/// Five books: unread, two in progress, one just finished, one at the threshold.
static NSArray *Sample(void) {
    RDLibrary *library = Fresh();
    Add(library, @"Alpha", @"Zed Author", 0, 0);
    Add(library, @"beta", @"Ann Author", 0.3, 100);
    Add(library, @"Gamma", nil, 0.6, 300);
    Add(library, @"Delta", @"Ann Author", 1.0, 200);
    Add(library, @"Epsilon", @"Mo", 0.95, 50);
    return library.books;
}

// ---- status ----

RDTest(aBookIsNewReadingOrFinishedByItsProgress) {
    NSArray *books = Sample();
    RDAssertEqualInt(RDBookStatusNew, [RDLibraryQuery statusOfBook:[books objectAtIndex:0]]);
    RDAssertEqualInt(RDBookStatusReading, [RDLibraryQuery statusOfBook:[books objectAtIndex:1]]);
    RDAssertEqualInt(RDBookStatusFinished, [RDLibraryQuery statusOfBook:[books objectAtIndex:3]]);
    RDAssertEqualInt(RDBookStatusFinished,
                     [RDLibraryQuery statusOfBook:[books objectAtIndex:4]]); // 0.95
}

RDTest(justUnderTheThresholdIsStillReading) {
    RDLibrary *library = Fresh();
    RDBook *book = Add(library, @"Almost", nil, 0.94, 10);
    RDAssertEqualInt(RDBookStatusReading, [RDLibraryQuery statusOfBook:book]);
}

// ---- filter and search ----

RDTest(filteringByStatusKeepsOnlyThatStatus) {
    NSArray *books = Sample();
    RDAssertEqualObjects(@"Epsilon,Delta,Gamma,beta,Alpha",
                         Titles([RDLibraryQuery booksFrom:books
                                                 matching:nil
                                                   filter:RDLibraryFilterAll
                                                 sortedBy:RDLibrarySortDateAdded]));
    RDAssertEqualObjects(@"Gamma,beta", Titles([RDLibraryQuery booksFrom:books
                                                                matching:@""
                                                                  filter:RDLibraryFilterReading
                                                                sortedBy:RDLibrarySortDateAdded]));
    RDAssertEqualObjects(@"Alpha", Titles([RDLibraryQuery booksFrom:books
                                                           matching:nil
                                                             filter:RDLibraryFilterNotStarted
                                                           sortedBy:RDLibrarySortDateAdded]));
    RDAssertEqualObjects(@"Epsilon,Delta",
                         Titles([RDLibraryQuery booksFrom:books
                                                 matching:nil
                                                   filter:RDLibraryFilterFinished
                                                 sortedBy:RDLibrarySortDateAdded]));
}

RDTest(searchMatchesTitleOrAuthorIgnoringCaseAndSpaces) {
    NSArray *books = Sample();
    RDAssertEqualObjects(@"Delta,beta", Titles([RDLibraryQuery booksFrom:books
                                                                matching:@"  ANN "
                                                                  filter:RDLibraryFilterAll
                                                                sortedBy:RDLibrarySortDateAdded]));
    RDAssertEqualObjects(@"beta", Titles([RDLibraryQuery booksFrom:books
                                                          matching:@"BET"
                                                            filter:RDLibraryFilterAll
                                                          sortedBy:RDLibrarySortDateAdded]));
    RDAssertEqualObjects(@"", Titles([RDLibraryQuery booksFrom:books
                                                      matching:@"nothing like it"
                                                        filter:RDLibraryFilterAll
                                                      sortedBy:RDLibrarySortDateAdded]));
}

RDTest(everyWordOfASearchMustMatchTheTitleOrTheAuthor) {
    NSArray *books = Sample();
    RDAssertEqualObjects(@"Delta", Titles([RDLibraryQuery booksFrom:books
                                                           matching:@"ann delta"
                                                             filter:RDLibraryFilterAll
                                                           sortedBy:RDLibrarySortDateAdded]));
    RDAssertEqualObjects(@"", Titles([RDLibraryQuery booksFrom:books
                                                      matching:@"ann alpha"
                                                        filter:RDLibraryFilterAll
                                                      sortedBy:RDLibrarySortDateAdded]));
}

RDTest(searchIgnoresAccents) {
    RDLibrary *library = Fresh();
    Add(library, @"Café Society", nil, 0, 0);
    Add(library, @"Plain", nil, 0, 0);
    RDAssertEqualObjects(@"Café Society",
                         Titles([RDLibraryQuery booksFrom:library.books
                                                 matching:@"cafe"
                                                   filter:RDLibraryFilterAll
                                                 sortedBy:RDLibrarySortDateAdded]));
    RDAssertEqualObjects(@"Café Society",
                         Titles([RDLibraryQuery booksFrom:library.books
                                                 matching:@"Café"
                                                   filter:RDLibraryFilterAll
                                                 sortedBy:RDLibrarySortDateAdded]));
}

RDTest(searchAndFilterTogetherNeedBoth) {
    NSArray *books = Sample();
    RDAssertEqualObjects(@"Delta", Titles([RDLibraryQuery booksFrom:books
                                                           matching:@"ann"
                                                             filter:RDLibraryFilterFinished
                                                           sortedBy:RDLibrarySortDateAdded]));
}

// ---- sorting ----

RDTest(sortsOrderBooksTheWayTheyAreNamed) {
    NSArray *books = Sample();
    // Added order is the order Sample() made them in, newest first.
    RDAssertEqualObjects(@"Epsilon,Delta,Gamma,beta,Alpha",
                         Titles([RDLibraryQuery booksFrom:books
                                                 matching:nil
                                                   filter:RDLibraryFilterAll
                                                 sortedBy:RDLibrarySortDateAdded]));
    RDAssertEqualObjects(@"Gamma,Delta,beta,Epsilon,Alpha",
                         Titles([RDLibraryQuery booksFrom:books
                                                 matching:nil
                                                   filter:RDLibraryFilterAll
                                                 sortedBy:RDLibrarySortLastRead]));
    RDAssertEqualObjects(@"Alpha,beta,Delta,Epsilon,Gamma",
                         Titles([RDLibraryQuery booksFrom:books
                                                 matching:nil
                                                   filter:RDLibraryFilterAll
                                                 sortedBy:RDLibrarySortTitle]));
    RDAssertEqualObjects(@"Gamma,Epsilon,Delta,beta,Alpha",
                         Titles([RDLibraryQuery booksFrom:books
                                                 matching:nil
                                                   filter:RDLibraryFilterAll
                                                 sortedBy:RDLibrarySortTitleDescending]));
}

RDTest(sortingByAuthorPutsBooksWithoutOneLastAndTiesGoByTitle) {
    NSArray *books = Sample();
    RDAssertEqualObjects(@"beta,Delta,Epsilon,Alpha,Gamma",
                         Titles([RDLibraryQuery booksFrom:books
                                                 matching:nil
                                                   filter:RDLibraryFilterAll
                                                 sortedBy:RDLibrarySortAuthor]));
}

RDTest(sortingByProgressPutsTheFurthestFirstAndTiesGoByTitle) {
    NSArray *books = Sample();
    RDAssertEqualObjects(@"Delta,Epsilon,Gamma,beta,Alpha",
                         Titles([RDLibraryQuery booksFrom:books
                                                 matching:nil
                                                   filter:RDLibraryFilterAll
                                                 sortedBy:RDLibrarySortProgress]));
}

RDTest(theLibraryAndTheQueryOrderTheOriginalSortsAlike) {
    RDLibrary *library = Fresh();
    Add(library, @"b", nil, 0.2, 5);
    Add(library, @"a", nil, 0, 0);
    Add(library, @"c", nil, 0.5, 9);
    RDAssertEqualObjects(Titles([library booksSortedBy:RDLibrarySortLastRead]),
                         Titles([RDLibraryQuery booksFrom:library.books
                                                 matching:nil
                                                   filter:RDLibraryFilterAll
                                                 sortedBy:RDLibrarySortLastRead]));
}

// ---- the featured book ----

RDTest(theFeaturedBookIsTheMostRecentlyReadOneInProgress) {
    RDBook *featured = [RDLibraryQuery continueReadingBook:Sample()];
    RDAssertEqualObjects(@"Gamma", featured.title); // read at 300; Delta (200) is finished
}

RDTest(noBookInProgressMeansNoFeaturedBook) {
    RDLibrary *library = Fresh();
    Add(library, @"New", nil, 0, 0);
    Add(library, @"Done", nil, 1, 5);
    RDAssertTrue([RDLibraryQuery continueReadingBook:library.books] == nil);
    RDAssertTrue([RDLibraryQuery continueReadingBook:[NSArray array]] == nil);
}

// ---- greeting and dates ----

RDTest(theGreetingFollowsTheHour) {
    RDAssertEqualObjects(@"Good evening!", [RDLibraryQuery greetingForHour:4]);
    RDAssertEqualObjects(@"Good morning!", [RDLibraryQuery greetingForHour:5]);
    RDAssertEqualObjects(@"Good morning!", [RDLibraryQuery greetingForHour:11]);
    RDAssertEqualObjects(@"Good afternoon!", [RDLibraryQuery greetingForHour:12]);
    RDAssertEqualObjects(@"Good afternoon!", [RDLibraryQuery greetingForHour:16]);
    RDAssertEqualObjects(@"Good evening!", [RDLibraryQuery greetingForHour:17]);
    RDAssertEqualObjects(@"Good evening!", [RDLibraryQuery greetingForHour:23]);
    RDAssertEqualObjects(@"Good evening!", [RDLibraryQuery greetingForHour:0]);
}

RDTest(relativeDatesCountCalendarDays) {
    NSTimeInterval day = 86400, now = 100 * day + 3600; // 01:00 on day 100, UTC
    RDAssertEqualObjects(@"Never opened", [RDLibraryQuery relativeDate:0 now:now secondsFromGMT:0]);
    RDAssertEqualObjects(@"Today", [RDLibraryQuery relativeDate:100 * day + 10
                                                            now:now
                                                 secondsFromGMT:0]);
    // Only 2 hours ago, but yesterday on the calendar.
    RDAssertEqualObjects(@"Yesterday", [RDLibraryQuery relativeDate:99 * day + 82800
                                                                now:now
                                                     secondsFromGMT:0]);
    RDAssertEqualObjects(@"3 days ago", [RDLibraryQuery relativeDate:97 * day
                                                                 now:now
                                                      secondsFromGMT:0]);
    RDAssertEqualObjects(@"13 days ago", [RDLibraryQuery relativeDate:87 * day
                                                                  now:now
                                                       secondsFromGMT:0]);
    RDAssertEqualObjects(@"2 weeks ago", [RDLibraryQuery relativeDate:86 * day
                                                                  now:now
                                                       secondsFromGMT:0]);
    RDAssertEqualObjects(@"8 weeks ago", [RDLibraryQuery relativeDate:44 * day
                                                                  now:now
                                                       secondsFromGMT:0]);
    RDAssertEqualObjects(@"2 months ago", [RDLibraryQuery relativeDate:40 * day
                                                                   now:now
                                                        secondsFromGMT:0]);
    // 01:00 and 10:00 UTC on one day: the same day there, but the evening before and the morning
    // after in a zone 5 hours behind.
    RDAssertEqualObjects(@"Today", [RDLibraryQuery relativeDate:100 * day + 3600
                                                            now:100 * day + 36000
                                                 secondsFromGMT:0]);
    RDAssertEqualObjects(@"Yesterday", [RDLibraryQuery relativeDate:100 * day + 3600
                                                                now:100 * day + 36000
                                                     secondsFromGMT:-5 * 3600]);
    // Late on a day in UTC is already the next day in a zone 5 hours ahead.
    RDAssertEqualObjects(@"Yesterday", [RDLibraryQuery relativeDate:100 * day + 3600
                                                                now:100 * day + 80000
                                                     secondsFromGMT:5 * 3600]);
    // A time in the future (clock changed) reads as today.
    RDAssertEqualObjects(@"Today", [RDLibraryQuery relativeDate:now + 10 * day
                                                            now:now
                                                 secondsFromGMT:0]);
}

// ---- place labels ----

RDTest(anEPUBPlaceIsTheTopLevelEntryHoldingTheCurrentChapter) {
    // Entries at spine items 1, 4 and 7 (a cover and notes sit outside them).
    NSArray *entries =
        [NSArray arrayWithObjects:[NSNumber numberWithInt:1], [NSNumber numberWithInt:4],
                                  [NSNumber numberWithInt:7], nil];
    RDAssertEqualObjects(@"Chapter 1 of 3", [RDLibraryQuery placeForSpineIndex:1
                                                             entrySpineIndexes:entries]);
    RDAssertEqualObjects(@"Chapter 1 of 3", [RDLibraryQuery placeForSpineIndex:3
                                                             entrySpineIndexes:entries]);
    RDAssertEqualObjects(@"Chapter 2 of 3", [RDLibraryQuery placeForSpineIndex:4
                                                             entrySpineIndexes:entries]);
    RDAssertEqualObjects(@"Chapter 3 of 3", [RDLibraryQuery placeForSpineIndex:9
                                                             entrySpineIndexes:entries]);
    RDAssertTrue([RDLibraryQuery placeForSpineIndex:0 entrySpineIndexes:entries] == nil);
    RDAssertTrue([RDLibraryQuery
                     placeForSpineIndex:4
                      entrySpineIndexes:[NSArray arrayWithObject:[NSNumber numberWithInt:1]]] ==
                 nil);
    RDAssertTrue([RDLibraryQuery placeForSpineIndex:4 entrySpineIndexes:[NSArray array]] == nil);
}

RDTest(aPDFPlaceIsThePageNumber) {
    RDAssertEqualObjects(@"Page 204 of 311", [RDLibraryQuery placeForPage:203 of:311]);
    RDAssertEqualObjects(@"Page 1 of 1", [RDLibraryQuery placeForPage:0 of:1]);
    RDAssertEqualObjects(@"Page 3 of 3", [RDLibraryQuery placeForPage:5
                                                                   of:3]); // never past the end
    RDAssertTrue([RDLibraryQuery placeForPage:0 of:0] == nil);
}

// ---- the card's extras ----

RDTest(whatIsLeftComesFromThePlaceLabel) {
    RDAssertEqualObjects(@"7 chapters left", [RDLibraryQuery remainingForPlace:@"Chapter 7 of 14"]);
    RDAssertEqualObjects(@"1 chapter left", [RDLibraryQuery remainingForPlace:@"Chapter 13 of 14"]);
    RDAssertEqualObjects(@"Last chapter", [RDLibraryQuery remainingForPlace:@"Chapter 14 of 14"]);
    RDAssertEqualObjects(@"Last chapter", [RDLibraryQuery remainingForPlace:@"Chapter 20 of 14"]);
    RDAssertEqualObjects(@"107 pages left", [RDLibraryQuery remainingForPlace:@"Page 204 of 311"]);
    RDAssertEqualObjects(@"1 page left", [RDLibraryQuery remainingForPlace:@"Page 310 of 311"]);
    RDAssertEqualObjects(@"Last page", [RDLibraryQuery remainingForPlace:@"Page 311 of 311"]);
    RDAssertTrue([RDLibraryQuery remainingForPlace:nil] == nil);
    RDAssertTrue([RDLibraryQuery remainingForPlace:@""] == nil);
    RDAssertTrue([RDLibraryQuery remainingForPlace:@"Somewhere"] == nil);
    RDAssertTrue([RDLibraryQuery remainingForPlace:@"Chapter x of y"] == nil);
    RDAssertTrue([RDLibraryQuery remainingForPlace:@"Chapter 7 of 14 and more"] == nil);
    RDAssertTrue([RDLibraryQuery remainingForPlace:@"Section 7 of 14"] == nil);
}

RDTest(markLinesCountHighlightsNotesAndBookmarks) {
    RDAssertEqualObjects(@"12 highlights · 3 notes|2 bookmarks",
                         [[RDLibraryQuery markLinesWithHighlights:12 notes:3 bookmarks:2]
                             componentsJoinedByString:@"|"]);
    RDAssertEqualObjects(@"1 highlight · 1 note|1 bookmark",
                         [[RDLibraryQuery markLinesWithHighlights:1 notes:1 bookmarks:1]
                             componentsJoinedByString:@"|"]);
    RDAssertEqualObjects(@"5 highlights", [[RDLibraryQuery markLinesWithHighlights:5
                                                                             notes:0
                                                                         bookmarks:0]
                                              componentsJoinedByString:@"|"]);
    RDAssertEqualObjects(@"2 notes", [[RDLibraryQuery markLinesWithHighlights:0 notes:2 bookmarks:0]
                                         componentsJoinedByString:@"|"]);
    RDAssertEqualObjects(
        @"1 bookmark", [[RDLibraryQuery markLinesWithHighlights:0 notes:0
                                                      bookmarks:1] componentsJoinedByString:@"|"]);
    RDAssertEqualInt(0, [RDLibraryQuery markLinesWithHighlights:0 notes:0 bookmarks:0].count);
}

RDTest(anExcerptIsOneTidyLineCutAtAWord) {
    RDAssertEqualObjects(@"a b c", [RDLibraryQuery excerptOfText:@"  a   b\nc " maxLength:100]);
    RDAssertEqualObjects(@"the quick…", [RDLibraryQuery excerptOfText:@"the quick brown fox jumps"
                                                            maxLength:12]);
    RDAssertEqualObjects(@"abcde…", [RDLibraryQuery excerptOfText:@"abcdefghijklmnop" maxLength:5]);
    RDAssertEqualObjects(@"exactly ten", [RDLibraryQuery excerptOfText:@"exactly ten"
                                                             maxLength:11]);
    RDAssertEqualObjects(@"", [RDLibraryQuery excerptOfText:@"   " maxLength:10]);
    RDAssertEqualObjects(@"", [RDLibraryQuery excerptOfText:nil maxLength:10]);
    RDAssertEqualObjects(@"", [RDLibraryQuery excerptOfText:@"anything" maxLength:0]);
}

// ---- the chapter named in the reader's bar ----

static RDEPUBTOCEntry *Entry(NSString *title, NSUInteger level, NSUInteger spine) {
    return [[RDEPUBTOCEntry alloc] initWithTitle:title
                                            path:nil
                                        fragment:nil
                                           level:level
                                      spineIndex:spine];
}

RDTest(theBarNamesTheLastContentsEntryAtOrBeforeTheChapter) {
    NSArray *entries = [NSArray
        arrayWithObjects:Entry(@"Cover", 0, 0), Entry(@"Part One", 0, 1), Entry(@"Chapter 1", 1, 1),
                         Entry(@"Chapter 2", 1, 3), Entry(@"Notes", 0, NSNotFound), nil];
    RDAssertEqualObjects(@"Cover", [RDLibraryQuery titleForSpineIndex:0 entries:entries]);
    RDAssertEqualObjects(@"Chapter 1", [RDLibraryQuery titleForSpineIndex:1 entries:entries]);
    RDAssertEqualObjects(@"Chapter 1", [RDLibraryQuery titleForSpineIndex:2 entries:entries]);
    RDAssertEqualObjects(@"Chapter 2", [RDLibraryQuery titleForSpineIndex:3 entries:entries]);
    // An entry that goes nowhere never names a place.
    RDAssertEqualObjects(@"Chapter 2", [RDLibraryQuery titleForSpineIndex:99 entries:entries]);
}

RDTest(theBarNamesNothingBeforeTheFirstEntryOrWithoutContents) {
    NSArray *entries = [NSArray arrayWithObject:Entry(@"Chapter 1", 0, 2)];
    RDAssertTrue([RDLibraryQuery titleForSpineIndex:1 entries:entries] == nil);
    RDAssertTrue([RDLibraryQuery titleForSpineIndex:5 entries:[NSArray array]] == nil);
    RDAssertTrue([RDLibraryQuery titleForSpineIndex:5 entries:nil] == nil);
}

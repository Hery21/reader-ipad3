#import "RDLibraryQuery.h"

static const double kFinished = 0.95;

@implementation RDLibraryQuery

+ (RDBookStatus)statusOfBook:(RDBook *)book {
    if (book.progress >= kFinished)
        return RDBookStatusFinished;
    return book.progress > 0 ? RDBookStatusReading : RDBookStatusNew;
}

/// Lower case with accents taken off, for comparing what the reader typed with a title.
static NSString *Folded(NSString *text) {
    NSString *decomposed = [[text decomposedStringWithCanonicalMapping] lowercaseString];
    NSCharacterSet *marks = [NSCharacterSet nonBaseCharacterSet];
    NSMutableString *plain = [NSMutableString stringWithCapacity:decomposed.length];
    for (NSUInteger i = 0; i < decomposed.length; i++) {
        unichar c = [decomposed characterAtIndex:i];
        if (![marks characterIsMember:c])
            [plain appendFormat:@"%C", c];
    }
    return plain;
}

static BOOL Matches(RDBook *book, NSArray *words) {
    if (!words.count)
        return YES;
    NSString *haystack =
        Folded(book.author.length ? [NSString stringWithFormat:@"%@ %@", book.title, book.author]
                                  : book.title);
    for (NSString *word in words)
        if ([haystack rangeOfString:word].location == NSNotFound)
            return NO;
    return YES;
}

static BOOL Passes(RDBook *book, RDLibraryFilter filter) {
    RDBookStatus status = [RDLibraryQuery statusOfBook:book];
    switch (filter) {
    case RDLibraryFilterReading:
        return status == RDBookStatusReading;
    case RDLibraryFilterNotStarted:
        return status == RDBookStatusNew;
    case RDLibraryFilterFinished:
        return status == RDBookStatusFinished;
    default:
        return YES;
    }
}

+ (NSArray *)booksFrom:(NSArray *)books
              matching:(NSString *)search
                filter:(RDLibraryFilter)filter
              sortedBy:(RDLibrarySort)sort {
    NSMutableArray *words = [NSMutableArray array];
    for (NSString *word in [Folded(search ?: @"")
             componentsSeparatedByCharactersInSet:[NSCharacterSet
                                                      whitespaceAndNewlineCharacterSet]])
        if (word.length)
            [words addObject:word];
    NSMutableArray *kept = [NSMutableArray array];
    for (RDBook *book in books)
        if (Passes(book, filter) && Matches(book, words))
            [kept addObject:book];
    return [self sortedBooks:kept by:sort];
}

// ---- sorting ----

static NSComparisonResult Newest(NSTimeInterval a, NSTimeInterval b) {
    return a > b ? NSOrderedAscending : (a < b ? NSOrderedDescending : NSOrderedSame);
}

/// Ties in the newer sorts go by title, then identifier, so the order never flickers.
static NSComparisonResult ThenTitle(RDBook *a, RDBook *b) {
    NSComparisonResult order = [a.title caseInsensitiveCompare:b.title];
    return order == NSOrderedSame ? [a.identifier compare:b.identifier] : order;
}

static NSComparisonResult ByLastRead(RDBook *a, RDBook *b, void *context) {
    if ((a.lastRead > 0) != (b.lastRead > 0))
        return a.lastRead > 0 ? NSOrderedAscending : NSOrderedDescending;
    NSComparisonResult order = a.lastRead > 0 ? Newest(a.lastRead, b.lastRead) : NSOrderedSame;
    return order == NSOrderedSame ? Newest(a.added, b.added) : order;
}

static NSComparisonResult ByTitle(RDBook *a, RDBook *b, void *context) {
    NSComparisonResult order = [a.title caseInsensitiveCompare:b.title];
    return order == NSOrderedSame ? Newest(a.added, b.added) : order;
}

static NSComparisonResult ByTitleDescending(RDBook *a, RDBook *b, void *context) {
    NSComparisonResult order = [b.title caseInsensitiveCompare:a.title];
    return order == NSOrderedSame ? Newest(a.added, b.added) : order;
}

static NSComparisonResult ByDateAdded(RDBook *a, RDBook *b, void *context) {
    return Newest(a.added, b.added);
}

static NSComparisonResult ByAuthor(RDBook *a, RDBook *b, void *context) {
    BOOL aHas = a.author.length > 0, bHas = b.author.length > 0;
    if (aHas != bHas)
        return aHas ? NSOrderedAscending : NSOrderedDescending;
    NSComparisonResult order = aHas ? [a.author caseInsensitiveCompare:b.author] : NSOrderedSame;
    return order == NSOrderedSame ? ThenTitle(a, b) : order;
}

static NSComparisonResult ByProgress(RDBook *a, RDBook *b, void *context) {
    if (a.progress != b.progress)
        return a.progress > b.progress ? NSOrderedAscending : NSOrderedDescending;
    return ThenTitle(a, b);
}

+ (NSArray *)sortedBooks:(NSArray *)books by:(RDLibrarySort)sort {
    NSComparisonResult (*compare)(id, id, void *) = ByLastRead;
    switch (sort) {
    case RDLibrarySortTitle:
        compare = ByTitle;
        break;
    case RDLibrarySortDateAdded:
        compare = ByDateAdded;
        break;
    case RDLibrarySortTitleDescending:
        compare = ByTitleDescending;
        break;
    case RDLibrarySortAuthor:
        compare = ByAuthor;
        break;
    case RDLibrarySortProgress:
        compare = ByProgress;
        break;
    default:
        break;
    }
    return [books sortedArrayUsingFunction:compare context:NULL];
}

// ---- the rest ----

+ (RDBook *)continueReadingBook:(NSArray *)books {
    RDBook *best = nil;
    for (RDBook *book in books)
        if ([self statusOfBook:book] == RDBookStatusReading &&
            (!best || book.lastRead > best.lastRead))
            best = book;
    return best;
}

+ (NSString *)greetingForHour:(NSInteger)hour {
    if (hour >= 5 && hour < 12)
        return @"Good morning!";
    return hour >= 12 && hour < 17 ? @"Good afternoon!" : @"Good evening!";
}

+ (NSString *)relativeDate:(NSTimeInterval)time
                       now:(NSTimeInterval)now
            secondsFromGMT:(NSInteger)secondsFromGMT {
    if (time <= 0)
        return @"Never opened";
    long long today = (long long)floor((now + secondsFromGMT) / 86400);
    long long then = (long long)floor((time + secondsFromGMT) / 86400);
    long long days = today - then;
    if (days <= 0)
        return @"Today";
    if (days == 1)
        return @"Yesterday";
    if (days < 14)
        return [NSString stringWithFormat:@"%lld days ago", days];
    if (days < 60)
        return [NSString stringWithFormat:@"%lld weeks ago", days / 7];
    return [NSString stringWithFormat:@"%lld months ago", days / 30];
}

+ (NSString *)placeForSpineIndex:(NSUInteger)spineIndex entrySpineIndexes:(NSArray *)entries {
    if (entries.count < 2)
        return nil;
    NSUInteger reached = 0;
    for (NSNumber *entry in entries)
        if ([entry unsignedIntegerValue] <= spineIndex)
            reached++;
    if (reached == 0)
        return nil;
    return [NSString stringWithFormat:@"Chapter %lu of %lu", (unsigned long)reached,
                                      (unsigned long)entries.count];
}

+ (NSString *)titleForSpineIndex:(NSUInteger)spineIndex entries:(NSArray *)entries {
    NSString *title = nil;
    for (RDEPUBTOCEntry *entry in entries)
        if (entry.spineIndex <= spineIndex) // an entry that goes nowhere is NSNotFound: never <=
            title = entry.title;
    return title;
}

+ (NSString *)placeForPage:(NSUInteger)page of:(NSUInteger)count {
    if (count == 0)
        return nil;
    return [NSString stringWithFormat:@"Page %lu of %lu", (unsigned long)MIN(page, count - 1) + 1,
                                      (unsigned long)count];
}

+ (NSString *)remainingForPlace:(NSString *)place {
    if (!place.length)
        return nil;
    NSScanner *scanner = [NSScanner scannerWithString:place];
    NSString *unit = nil;
    if ([scanner scanString:@"Chapter " intoString:NULL])
        unit = @"chapter";
    else if ([scanner scanString:@"Page " intoString:NULL])
        unit = @"page";
    NSInteger at = 0, of = 0;
    if (!unit || ![scanner scanInteger:&at] || ![scanner scanString:@"of" intoString:NULL] ||
        ![scanner scanInteger:&of] || !scanner.isAtEnd)
        return nil;
    if (at >= of)
        return [NSString stringWithFormat:@"Last %@", unit];
    return [NSString
        stringWithFormat:@"%ld %@%@ left", (long)(of - at), unit, of - at == 1 ? @"" : @"s"];
}

static NSString *Counted(NSUInteger count, NSString *noun) {
    return [NSString
        stringWithFormat:@"%lu %@%@", (unsigned long)count, noun, count == 1 ? @"" : @"s"];
}

+ (NSArray *)markLinesWithHighlights:(NSUInteger)highlights
                               notes:(NSUInteger)notes
                           bookmarks:(NSUInteger)bookmarks {
    NSMutableArray *lines = [NSMutableArray array];
    NSMutableArray *parts = [NSMutableArray array];
    if (highlights)
        [parts addObject:Counted(highlights, @"highlight")];
    if (notes)
        [parts addObject:Counted(notes, @"note")];
    if (parts.count)
        [lines addObject:[parts componentsJoinedByString:@" \u00b7 "]];
    if (bookmarks)
        [lines addObject:Counted(bookmarks, @"bookmark")];
    return lines;
}

+ (NSString *)excerptOfText:(NSString *)text maxLength:(NSUInteger)maxLength {
    NSMutableArray *words = [NSMutableArray array];
    for (NSString *word in
         [text componentsSeparatedByCharactersInSet:[NSCharacterSet
                                                        whitespaceAndNewlineCharacterSet]])
        if (word.length)
            [words addObject:word];
    NSString *line = [words componentsJoinedByString:@" "];
    if (maxLength == 0)
        return @"";
    if (line.length <= maxLength)
        return line;
    NSString *cut = [line substringToIndex:maxLength];
    NSRange space = [cut rangeOfString:@" " options:NSBackwardsSearch];
    if (space.location != NSNotFound && space.location > maxLength / 3)
        cut = [cut substringToIndex:space.location];
    return [cut stringByAppendingString:@"\u2026"];
}

@end

#import "RDScrollStrip.h"
#import "RDTest.h"

/// Chapters 4, 5 and 6 of a book, with 3, 1 and 2 pages: rows 0-2, 3, 4-5.
static RDScrollStrip *Sample(void) {
    RDScrollStrip *strip = [[RDScrollStrip alloc] initWithChapter:5 pageCount:1];
    [strip prependChapterWithPageCount:3];
    [strip appendChapterWithPageCount:2];
    return strip;
}

RDTest(scrollStripNumbersPagesAcrossItsChapters) {
    RDScrollStrip *strip = Sample();
    RDAssertEqualInt(4, strip.firstChapter);
    RDAssertEqualInt(6, strip.lastChapter);
    RDAssertEqualInt(6, strip.rowCount);
    RDAssertEqualInt(0, [strip rowOfChapter:4 page:0]);
    RDAssertEqualInt(3, [strip rowOfChapter:5 page:0]);
    RDAssertEqualInt(5, [strip rowOfChapter:6 page:1]);
    RDAssertEqualInt(NSNotFound, [strip rowOfChapter:3 page:0]);
    RDAssertEqualInt(NSNotFound, [strip rowOfChapter:7 page:0]);
    RDAssertEqualInt(NSNotFound, [strip rowOfChapter:5 page:1]); // past the chapter's pages
}

RDTest(scrollStripFindsTheChapterAndPageOfARow) {
    RDScrollStrip *strip = Sample();
    NSUInteger expected[6][2] = {{4, 0}, {4, 1}, {4, 2}, {5, 0}, {6, 0}, {6, 1}};
    for (NSUInteger row = 0; row < 6; row++) {
        NSUInteger chapter = 99, page = 99;
        RDAssertTrue([strip getChapter:&chapter page:&page atRow:row]);
        RDAssertEqualInt(expected[row][0], chapter);
        RDAssertEqualInt(expected[row][1], page);
    }
    NSUInteger chapter = 99, page = 99;
    RDAssertTrue(![strip getChapter:&chapter page:&page atRow:6]);
}

RDTest(scrollStripDropsChaptersFromEitherEnd) {
    RDScrollStrip *strip = Sample();
    RDAssertEqualInt(3, [strip dropFirstChapter]); // its page count, to move the scroll by
    RDAssertEqualInt(5, strip.firstChapter);
    RDAssertEqualInt(0, [strip rowOfChapter:5 page:0]);
    RDAssertEqualInt(2, [strip dropLastChapter]);
    RDAssertEqualInt(5, strip.lastChapter);
    RDAssertEqualInt(1, strip.rowCount);
    RDAssertEqualInt(1, strip.chapterCount);
    // The last chapter is never dropped.
    RDAssertEqualInt(0, [strip dropFirstChapter]);
    RDAssertEqualInt(0, [strip dropLastChapter]);
    RDAssertEqualInt(1, strip.rowCount);
}

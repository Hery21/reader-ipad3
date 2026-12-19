#import "RDPageKey.h"
#import "RDTest.h"

RDTest(aPageKeyNamesTheBookLayoutChapterAndPage) {
    NSString *key = [RDPageKey pathForBook:@"abc123"
                                    layout:@"t1f0s20"
                                     width:768
                                    height:1024
                                   chapter:4
                                      page:7];
    RDAssertEqualObjects(@"abc123/t1f0s20-768x1024/4-7.jpg", key);
}

RDTest(theLastPageOfAChapterHasItsOwnName) {
    NSString *key = [RDPageKey pathForBook:@"b"
                                    layout:@"l"
                                     width:768
                                    height:1024
                                   chapter:2
                                      page:RDPageLast];
    RDAssertEqualObjects(@"b/l-768x1024/2-last.jpg", key);
}

RDTest(differentPagesLayoutsAndSizesNeverShareAKey) {
    NSMutableSet *keys = [NSMutableSet set];
    for (NSString *book in @[ @"a", @"b" ])
        for (NSString *layout in @[ @"x", @"y" ])
            for (int landscape = 0; landscape < 2; landscape++)
                for (NSUInteger chapter = 0; chapter < 2; chapter++)
                    for (NSInteger page = RDPageLast; page < 2; page++)
                        [keys addObject:[RDPageKey pathForBook:book
                                                        layout:layout
                                                         width:landscape ? 1024 : 768
                                                        height:landscape ? 768 : 1024
                                                       chapter:chapter
                                                          page:page]];
    RDAssertEqualInt(2 * 2 * 2 * 2 * 3, keys.count);
}

RDTest(aLayoutFolderIsNamedLikeTheStartOfItsPageKeys) {
    NSString *folder = [RDPageKey layoutFolderForBook:@"abc" layout:@"l" width:768 height:1024];
    RDAssertEqualObjects(@"abc/l-768x1024", folder);
    RDAssertTrue([[RDPageKey pathForBook:@"abc" layout:@"l" width:768 height:1024 chapter:0
                                    page:0] hasPrefix:[folder stringByAppendingString:@"/"]]);
}

RDTest(awkwardNamesCannotEscapeTheCacheFolder) {
    NSString *key = [RDPageKey pathForBook:@"../../etc"
                                    layout:@"a/b"
                                     width:768
                                    height:1024
                                   chapter:0
                                      page:0];
    RDAssertTrue([key rangeOfString:@".."].location == NSNotFound);
    RDAssertEqualInt(2, [key componentsSeparatedByString:@"/"].count -
                            1); // book/layout/file, nothing more
    RDAssertTrue(![key hasPrefix:@"/"]);
}

RDTest(sizesAreWholeNumbersInTheKey) {
    NSString *key = [RDPageKey pathForBook:@"b"
                                    layout:@"l"
                                     width:767.6
                                    height:1023.5
                                   chapter:0
                                      page:0];
    RDAssertTrue([key rangeOfString:@"768x1024"].location != NSNotFound);
}

RDTest(emptyNamesStillGiveARealPath) {
    NSString *key = [RDPageKey pathForBook:@"" layout:@"" width:768 height:1024 chapter:0 page:0];
    RDAssertTrue(![key hasPrefix:@"/"]);
    RDAssertTrue([key rangeOfString:@"//"].location == NSNotFound);
    RDAssertEqualInt(2, [key componentsSeparatedByString:@"/"].count - 1);
}

RDTest(aChapterHasAMarkerForAllItsPagesBeingDone) {
    NSString *marker = [RDPageKey pathForBook:@"b"
                                       layout:@"l"
                                        width:768
                                       height:1024
                                      chapter:3
                                         page:RDPageDone];
    RDAssertEqualObjects(@"b/l-768x1024/3-done.jpg", marker);
    RDAssertTrue(![marker isEqualToString:[RDPageKey pathForBook:@"b"
                                                          layout:@"l"
                                                           width:768
                                                          height:1024
                                                         chapter:3
                                                            page:RDPageLast]]);
    RDAssertTrue(![marker isEqualToString:[RDPageKey pathForBook:@"b"
                                                          layout:@"l"
                                                           width:768
                                                          height:1024
                                                         chapter:3
                                                            page:0]]);
    RDAssertTrue(![marker isEqualToString:[RDPageKey pathForBook:@"b"
                                                          layout:@"l"
                                                           width:768
                                                          height:1024
                                                         chapter:4
                                                            page:RDPageDone]]);
}

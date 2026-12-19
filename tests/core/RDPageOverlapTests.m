#import "RDPageOverlap.h"
#import "RDTest.h"

/// Three pages: characters 0-99, 100-199 and 200-299.
static NSArray *Starts(void) {
    return [NSArray arrayWithObjects:[NSNumber numberWithInt:0], [NSNumber numberWithInt:100],
                                     [NSNumber numberWithInt:200], nil];
}

RDTest(pageOverlapPicksThePageHoldingMostOfTheRange) {
    RDAssertEqualInt(1, [RDPageOverlap pageForRange:NSMakeRange(80, 60)
                                         pageStarts:Starts()
                                              total:300]); // 20 on page 0, 40 on page 1
    RDAssertEqualInt(0, [RDPageOverlap pageForRange:NSMakeRange(10, 60)
                                         pageStarts:Starts()
                                              total:300]);
    RDAssertEqualInt(2, [RDPageOverlap pageForRange:NSMakeRange(150, 150)
                                         pageStarts:Starts()
                                              total:300]); // 50 on page 1, 100 on page 2
}

RDTest(pageOverlapTieGoesToTheEarlierPage) {
    RDAssertEqualInt(0, [RDPageOverlap pageForRange:NSMakeRange(50, 100)
                                         pageStarts:Starts()
                                              total:300]);
}

RDTest(pageOverlapOfAnEmptyOrOutOfRangeRangeIsThePageHoldingItsStart) {
    RDAssertEqualInt(1, [RDPageOverlap pageForRange:NSMakeRange(150, 0)
                                         pageStarts:Starts()
                                              total:300]);
    RDAssertEqualInt(1, [RDPageOverlap pageForRange:NSMakeRange(100, 0)
                                         pageStarts:Starts()
                                              total:300]);
    RDAssertEqualInt(2, [RDPageOverlap pageForRange:NSMakeRange(999, 5)
                                         pageStarts:Starts()
                                              total:300]);
    RDAssertEqualInt(2, [RDPageOverlap pageForRange:NSMakeRange(300, 0)
                                         pageStarts:Starts()
                                              total:300]);
}

RDTest(pageOverlapWithOnePageIsThatPage) {
    NSArray *one = [NSArray arrayWithObject:[NSNumber numberWithInt:0]];
    RDAssertEqualInt(0, [RDPageOverlap pageForRange:NSMakeRange(5, 10) pageStarts:one total:40]);
}

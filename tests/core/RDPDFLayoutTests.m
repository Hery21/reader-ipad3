#import "RDPDFLayout.h"
#import "RDTest.h"

static NSArray *Size(double width, double height) {
    return [NSArray arrayWithObjects:[NSNumber numberWithDouble:width],
                                     [NSNumber numberWithDouble:height], nil];
}

/// Pages of 100x200, 200x100 and a sizeless one, in a 300-wide column with 10 between pages:
/// heights 600, 150 and 300 (square); tops 0, 610 and 770.
static RDPDFLayout *Sample(void) {
    return [[RDPDFLayout alloc]
        initWithPageSizes:[NSArray arrayWithObjects:Size(100, 200), Size(200, 100), Size(0, 0), nil]
                    width:300
                  spacing:10];
}

RDTest(pdfLayoutScalesEachPageToTheWidthAndStacksThem) {
    RDPDFLayout *layout = Sample();
    RDAssertEqualInt(3, layout.pageCount);
    RDAssertTrue([layout heightOfPage:0] == 600);
    RDAssertTrue([layout heightOfPage:1] == 150);
    RDAssertTrue([layout heightOfPage:2] == 300); // no size: square
    RDAssertTrue([layout topOfPage:0] == 0);
    RDAssertTrue([layout topOfPage:1] == 610);
    RDAssertTrue([layout topOfPage:2] == 770);
    RDAssertTrue(layout.totalHeight == 1070);
}

RDTest(pdfLayoutFindsThePageAtAHeight) {
    RDPDFLayout *layout = Sample();
    RDAssertEqualInt(0, [layout pageAtY:-5]);
    RDAssertEqualInt(0, [layout pageAtY:0]);
    RDAssertEqualInt(0, [layout pageAtY:605]); // the gap belongs to the page above
    RDAssertEqualInt(1, [layout pageAtY:610]);
    RDAssertEqualInt(1, [layout pageAtY:765]);
    RDAssertEqualInt(2, [layout pageAtY:770]);
    RDAssertEqualInt(2, [layout pageAtY:5000]);
}

RDTest(pdfLayoutListsThePagesInABand) {
    RDPDFLayout *layout = Sample();
    NSRange all = [layout pagesFrom:590 to:780];
    RDAssertEqualInt(0, all.location);
    RDAssertEqualInt(3, all.length);
    NSRange one = [layout pagesFrom:605 to:700]; // starts in the gap: page 0 is not showing
    RDAssertEqualInt(1, one.location);
    RDAssertEqualInt(1, one.length);
    RDPDFLayout *empty = [[RDPDFLayout alloc] initWithPageSizes:[NSArray array]
                                                          width:300
                                                        spacing:10];
    RDAssertEqualInt(0, [empty pagesFrom:0 to:100].length);
    RDAssertTrue(empty.totalHeight == 0);
}

RDTest(pdfLayoutTellsHowFarDownItsPageAHeightIs) {
    RDPDFLayout *layout = Sample();
    RDAssertTrue([layout fractionDownPageAtY:300] == 0.5);
    RDAssertTrue([layout fractionDownPageAtY:605] == 1); // in the gap below page 0
    RDAssertTrue([layout fractionDownPageAtY:685] == 0.5);
    RDAssertTrue([layout fractionDownPageAtY:-10] == 0);
}

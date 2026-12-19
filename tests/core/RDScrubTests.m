#import "RDScrub.h"
#import "RDTest.h"

RDTest(theEndsOfTheSliderAreTheFirstAndLastPage) {
    RDAssertEqualInt(0, [RDScrub pageAtFraction:0 pageCount:300]);
    RDAssertEqualInt(299, [RDScrub pageAtFraction:1 pageCount:300]);
}

RDTest(theSliderMapsEvenlyAndRoundsToTheNearestPage) {
    RDAssertEqualInt(150, [RDScrub pageAtFraction:0.5 pageCount:301]); // exactly the middle
    RDAssertEqualInt(1, [RDScrub pageAtFraction:0.26 pageCount:5]);    // 1.04 -> 1
    RDAssertEqualInt(2, [RDScrub pageAtFraction:0.40 pageCount:5]);    // 1.6 -> 2
}

RDTest(aFingerPastTheEndsOrANonsenseNumberStaysOnARealPage) {
    RDAssertEqualInt(0, [RDScrub pageAtFraction:-3 pageCount:10]);
    RDAssertEqualInt(9, [RDScrub pageAtFraction:7 pageCount:10]);
    RDAssertEqualInt(0, [RDScrub pageAtFraction:NAN pageCount:10]);
    RDAssertEqualInt(0, [RDScrub pageAtFraction:0.5 pageCount:0]);
    RDAssertEqualInt(0, [RDScrub pageAtFraction:0.9 pageCount:1]);
}

RDTest(aPageHasItsPlaceOnTheSlider) {
    RDAssertTrue([RDScrub fractionOfPage:0 pageCount:300] == 0);
    RDAssertTrue([RDScrub fractionOfPage:299 pageCount:300] == 1);
    RDAssertTrue([RDScrub fractionOfPage:50 pageCount:101] == 0.5);
    RDAssertTrue([RDScrub fractionOfPage:5 pageCount:1] == 0);
    RDAssertTrue([RDScrub fractionOfPage:5 pageCount:0] == 0);
    RDAssertTrue([RDScrub fractionOfPage:999 pageCount:10] == 1); // past the end: the end
}

RDTest(everyPageIsFoundAtItsOwnPlace) {
    for (NSUInteger page = 0; page < 47; page++)
        RDAssertEqualInt(page, [RDScrub pageAtFraction:[RDScrub fractionOfPage:page pageCount:47]
                                             pageCount:47]);
}

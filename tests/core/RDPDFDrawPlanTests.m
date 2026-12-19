#import "RDPDFDrawPlan.h"
#import "RDTest.h"

static NSNumber *N(double value) {
    return [NSNumber numberWithDouble:value];
}

/// The plan's answer as "page@scale", or "none".
static NSString *Next(NSArray *wanted, NSUInteger visible, NSDictionary *scales,
                      NSDictionary *times) {
    NSUInteger page = 0;
    double scale = 0;
    if (![RDPDFDrawPlan nextPageFromWanted:wanted
                              visibleCount:visible
                               drawnScales:scales
                               fastSeconds:times
                                sharpScale:2
                                      page:&page
                                     scale:&scale])
        return @"none";
    return [NSString stringWithFormat:@"%lu@%g", (unsigned long)page, scale];
}

RDTest(pdfPlanDrawsMissingPagesFastInOrderFirst) {
    NSArray *wanted = [NSArray arrayWithObjects:N(5), N(6), N(4), nil];
    RDAssertEqualObjects(@"5@1",
                         Next(wanted, 1, [NSDictionary dictionary], [NSDictionary dictionary]));
    NSDictionary *five = [NSDictionary dictionaryWithObject:N(1) forKey:N(5)];
    NSDictionary *fiveTime = [NSDictionary dictionaryWithObject:N(0.05) forKey:N(5)];
    // 5 is drawn and cheap, but 6 is still missing: missing pages come before sharpening.
    RDAssertEqualObjects(@"6@1", Next(wanted, 1, five, fiveTime));
}

RDTest(pdfPlanSharpensCheapPagesOnScreenOnly) {
    NSArray *wanted = [NSArray arrayWithObjects:N(5), N(6), N(4), nil];
    NSDictionary *drawn =
        [NSDictionary dictionaryWithObjectsAndKeys:N(1), N(5), N(1), N(6), N(1), N(4), nil];
    NSDictionary *times = [NSDictionary
        dictionaryWithObjectsAndKeys:N(0.05), N(5), N(0.05), N(6), N(0.05), N(4), nil];
    RDAssertEqualObjects(@"5@2", Next(wanted, 1, drawn, times));
    // 6 and 4 are cheap too, but not on screen.
    NSMutableDictionary *sharpFive = [drawn mutableCopy];
    [sharpFive setObject:N(2) forKey:N(5)];
    RDAssertEqualObjects(@"none", Next(wanted, 1, sharpFive, times));
    RDAssertEqualObjects(@"6@2", Next(wanted, 2, sharpFive, times));
}

RDTest(pdfPlanLeavesSlowPagesAtOneX) {
    NSArray *wanted = [NSArray arrayWithObjects:N(1), N(2), nil];
    NSDictionary *drawn = [NSDictionary dictionaryWithObjectsAndKeys:N(1), N(1), N(1), N(2), nil];
    NSDictionary *times = [NSDictionary
        dictionaryWithObjectsAndKeys:N(0.8), N(1), N(RDPDFCheapPageSeconds), N(2), nil];
    // Page 1 is slow; page 2 is exactly at the limit, which is not cheap.
    RDAssertEqualObjects(@"none", Next(wanted, 2, drawn, times));
    // A page with no time recorded is not known to be cheap.
    RDAssertEqualObjects(@"none", Next(wanted, 2, drawn, [NSDictionary dictionary]));
}

RDTest(pdfPlanHasNothingToDoWithNothingWanted) {
    RDAssertEqualObjects(
        @"none", Next([NSArray array], 0, [NSDictionary dictionary], [NSDictionary dictionary]));
}

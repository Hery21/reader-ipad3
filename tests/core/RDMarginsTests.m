#import "RDMargins.h"
#import "RDTest.h"

/// A `width` x `height` white picture with a dark rectangle at columns [x0, x1) and rows [y0, y1).
static NSData *Picture(NSUInteger width, NSUInteger height, NSUInteger x0, NSUInteger y0,
                       NSUInteger x1, NSUInteger y1) {
    NSMutableData *data = [NSMutableData dataWithLength:width * height];
    unsigned char *bytes = data.mutableBytes;
    memset(bytes, 255, width * height);
    for (NSUInteger y = y0; y < y1; y++)
        for (NSUInteger x = x0; x < x1; x++)
            bytes[y * width + x] = 20;
    return data;
}

RDTest(theContentBoxIsWhereTheDarkPixelsAre) {
    RDBox *box = [RDMargins contentBoxOfPixels:Picture(100, 200, 10, 20, 70, 180)
                                         width:100
                                        height:200
                                     threshold:200
                                        minInk:1];
    RDAssertTrue(box != nil);
    RDAssertTrue(box.x0 == 0.10 && box.x1 == 0.70);
    RDAssertTrue(box.y0 == 0.10 && box.y1 == 0.90);
}

RDTest(aBlankPictureHasNoContentBox) {
    RDAssertTrue([RDMargins contentBoxOfPixels:Picture(50, 50, 0, 0, 0, 0)
                                         width:50
                                        height:50
                                     threshold:200
                                        minInk:1] == nil);
    RDAssertTrue([RDMargins contentBoxOfPixels:[NSData data]
                                         width:50
                                        height:50
                                     threshold:200
                                        minInk:1] == nil); // too little data
    RDAssertTrue([RDMargins contentBoxOfPixels:Picture(10, 10, 1, 1, 2, 2)
                                         width:0
                                        height:10
                                     threshold:200
                                        minInk:1] == nil);
}

RDTest(theThresholdSaysHowDarkIsDark) {
    NSMutableData *data = [NSMutableData dataWithLength:100];
    memset(data.mutableBytes, 255, 100);
    ((unsigned char *)data.mutableBytes)[5 * 10 + 5] = 220; // a pale grey pixel
    RDAssertTrue([RDMargins contentBoxOfPixels:data width:10 height:10 threshold:200
                                        minInk:1] == nil);
    RDAssertTrue([RDMargins contentBoxOfPixels:data width:10 height:10 threshold:230
                                        minInk:1] != nil);
}

RDTest(aSpeckBelowTheMinimumInkIsIgnored) {
    // A real block, and one stray dark pixel far away.
    NSMutableData *data = [Picture(100, 100, 40, 40, 60, 60) mutableCopy];
    ((unsigned char *)data.mutableBytes)[2 * 100 + 95] = 0;
    RDBox *box = [RDMargins contentBoxOfPixels:data width:100 height:100 threshold:200 minInk:2];
    RDAssertTrue(box.x0 == 0.40 && box.x1 == 0.60 && box.y0 == 0.40 && box.y1 == 0.60);
    box = [RDMargins contentBoxOfPixels:data width:100 height:100 threshold:200 minInk:1];
    RDAssertTrue(box.x1 == 0.96 && box.y0 == 0.02); // with minInk 1 the speck counts
}

static RDBox *B(double x0, double y0, double x1, double y1) {
    return [RDBox boxWithX0:x0 y0:y0 x1:x1 y1:y1];
}

RDTest(theCropIsTheUnionOfTheSampleBoxesWithAPad) {
    NSArray *boxes = [NSArray arrayWithObjects:B(0.15, 0.10, 0.80, 0.90), B(0.12, 0.12, 0.85, 0.88),
                                               B(0.16, 0.08, 0.78, 0.92), nil];
    RDBox *crop = [RDMargins cropFromSampleBoxes:boxes pad:0.01 minimumSamples:3];
    RDAssertTrue(crop != nil);
    RDAssertTrue(fabs(crop.x0 - 0.11) < 1e-9 && fabs(crop.x1 - 0.86) < 1e-9);
    RDAssertTrue(fabs(crop.y0 - 0.07) < 1e-9 && fabs(crop.y1 - 0.93) < 1e-9);
}

RDTest(theCropIsKeptInsideThePage) {
    NSArray *boxes =
        [NSArray arrayWithObjects:B(0.005, 0.30, 0.60, 0.70), B(0.01, 0.31, 0.62, 0.69),
                                  B(0.01, 0.30, 0.61, 0.71), nil];
    RDBox *crop = [RDMargins cropFromSampleBoxes:boxes pad:0.02 minimumSamples:3];
    RDAssertTrue(crop.x0 == 0 && crop.y0 > 0.27 && crop.y0 < 0.29);
}

RDTest(aFullPageSampleIsLeftOutOfTheCrop) {
    // A picture page covering nearly everything must not stop the text pages being trimmed.
    NSArray *boxes =
        [NSArray arrayWithObjects:B(0.0, 0.0, 1.0, 1.0), B(0.15, 0.10, 0.80, 0.90),
                                  B(0.14, 0.11, 0.81, 0.89), B(0.15, 0.12, 0.79, 0.90), nil];
    RDBox *crop = [RDMargins cropFromSampleBoxes:boxes pad:0 minimumSamples:3];
    RDAssertTrue(crop != nil);
    RDAssertTrue(crop.x0 == 0.14 && crop.x1 == 0.81);
}

RDTest(tooFewUsableSamplesMeansNoCrop) {
    NSArray *boxes =
        [NSArray arrayWithObjects:B(0.15, 0.10, 0.80, 0.90), B(0.14, 0.11, 0.81, 0.89), nil];
    RDAssertTrue([RDMargins cropFromSampleBoxes:boxes pad:0.01 minimumSamples:3] == nil);
    RDAssertTrue([RDMargins cropFromSampleBoxes:[NSArray array] pad:0.01 minimumSamples:1] == nil);
}

RDTest(aCropThatWouldTrimAlmostNothingIsNoCrop) {
    NSArray *boxes = [NSArray arrayWithObjects:B(0.01, 0.01, 0.99, 0.99), B(0.02, 0.02, 0.98, 0.98),
                                               B(0.01, 0.02, 0.99, 0.98), nil];
    RDAssertTrue([RDMargins cropFromSampleBoxes:boxes pad:0.005 minimumSamples:3] == nil);
}

RDTest(aBoxIsRoundedAndCountsForItsOwnArea) {
    RDBox *box = B(0.1, 0.2, 0.6, 0.8);
    RDAssertTrue(fabs([RDMargins areaOfBox:box] - 0.30) < 1e-9);
}

RDTest(aPixelExactlyAtTheThresholdIsNotDark) {
    NSMutableData *data = [NSMutableData dataWithLength:100];
    memset(data.mutableBytes, 255, 100);
    ((unsigned char *)data.mutableBytes)[55] = 200;
    RDAssertTrue([RDMargins contentBoxOfPixels:data width:10 height:10 threshold:200
                                        minInk:1] == nil);
}

RDTest(thePadStopsAtTheFarEdgeOfThePageToo) {
    NSArray *boxes =
        [NSArray arrayWithObjects:B(0.30, 0.30, 0.995, 0.70), B(0.31, 0.31, 0.99, 0.69),
                                  B(0.30, 0.32, 0.99, 0.70), nil];
    RDBox *crop = [RDMargins cropFromSampleBoxes:boxes pad:0.02 minimumSamples:3];
    RDAssertTrue(crop.x1 == 1 && crop.y1 > 0.71 && crop.y1 < 0.73);
}

RDTest(aCropOfTheWholePageIsNoCropButTrimmingOneWayIsStillACrop) {
    // A wide strip and a tall strip together fill the page: nothing to trim.
    NSArray *full = [NSArray arrayWithObjects:B(0.01, 0.30, 0.99, 0.50), B(0.40, 0.01, 0.60, 0.99),
                                              B(0.02, 0.31, 0.98, 0.49), nil];
    RDAssertTrue([RDMargins cropFromSampleBoxes:full pad:0.005 minimumSamples:3] == nil);
    // Full width but only the middle of the height: still worth cropping.
    NSArray *wide = [NSArray arrayWithObjects:B(0.01, 0.30, 0.99, 0.70), B(0.02, 0.31, 0.98, 0.69),
                                              B(0.01, 0.32, 0.99, 0.68), nil];
    RDBox *crop = [RDMargins cropFromSampleBoxes:wide pad:0.005 minimumSamples:3];
    RDAssertTrue(crop != nil && crop.y0 > 0.28 && crop.y1 < 0.72);
}

RDTest(thePadStopsAtTheTopAndBottomOfThePageToo) {
    NSArray *boxes =
        [NSArray arrayWithObjects:B(0.30, 0.005, 0.60, 0.995), B(0.31, 0.01, 0.59, 0.99),
                                  B(0.30, 0.01, 0.60, 0.99), nil];
    RDBox *crop = [RDMargins cropFromSampleBoxes:boxes pad:0.02 minimumSamples:3];
    RDAssertTrue(crop != nil && crop.y0 == 0 && crop.y1 == 1);
}

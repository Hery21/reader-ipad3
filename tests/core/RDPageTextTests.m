#import "RDPageText.h"
#import "RDTest.h"

/// "Hello world" on a line (characters 0-10, each 10 wide from x 10, y 10-20), a line break
/// (index 11, no box), then "Foo bar" (12-18, y 30-40).
static RDPageText *Sample(void) {
    NSString *string = @"Hello world\nFoo bar";
    NSMutableData *boxes = [NSMutableData data];
    for (NSUInteger i = 0; i < string.length; i++) {
        double box[4] = {0, 0, 0, 0};
        if (i < 11) {
            box[0] = 10 + 10 * i;
            box[1] = 10;
            box[2] = box[0] + 10;
            box[3] = 20;
        } else if (i > 11) {
            box[0] = 10 + 10 * (i - 12);
            box[1] = 30;
            box[2] = box[0] + 10;
            box[3] = 40;
        }
        [boxes appendBytes:box length:sizeof box];
    }
    return [RDPageText pageTextWithString:string boxes:boxes];
}

RDTest(pageTextFindsTheCharacterUnderAPoint) {
    RDPageText *page = Sample();
    RDAssertEqualInt(6, [page indexAtX:75 y:15 slop:0]);          // the "w"
    RDAssertEqualInt(18, [page indexAtX:75 y:35 slop:0]);         // the last "r"
    RDAssertEqualInt(NSNotFound, [page indexAtX:75 y:25 slop:0]); // between the lines
    RDAssertEqualInt(NSNotFound, [page indexAtX:500 y:15 slop:0]);
    RDAssertTrue([page indexAtX:80 y:15 slop:0] != NSNotFound); // on the edge of two characters
}

RDTest(aLittleSlopCatchesATouchJustOutsideTheText) {
    RDPageText *page = Sample();
    RDAssertEqualInt(6, [page indexAtX:75 y:21.5 slop:2]);
    RDAssertEqualInt(NSNotFound, [page indexAtX:75 y:23 slop:2]);
    RDAssertEqualInt(6, [page indexAtX:75 y:23 slop:3]);
}

RDTest(theNearestCharacterIsFoundAnywhereOnThePage) {
    RDPageText *page = Sample();
    RDAssertEqualInt(18, [page nearestIndexAtX:75 y:26]); // 4 above the "r", 6 below the "d"
    RDAssertEqualInt(6, [page nearestIndexAtX:75 y:24]);  // 4 below the "w"
    RDAssertEqualInt(0, [page nearestIndexAtX:0 y:0]);
    RDAssertEqualInt(10, [page nearestIndexAtX:900
                                             y:900]);   // the corner is nearer the "d" than the "r"
    RDAssertTrue([page nearestIndexAtX:75 y:15] != 11); // never the line break
}

RDTest(aWordIsFoundAtACharacter) {
    RDPageText *page = Sample();
    RDAssertTrue(NSEqualRanges(NSMakeRange(6, 5), [page wordRangeAtIndex:8]));
    RDAssertTrue(NSEqualRanges(NSMakeRange(5, 1), [page wordRangeAtIndex:5]));   // a space
    RDAssertTrue(NSEqualRanges(NSMakeRange(11, 1), [page wordRangeAtIndex:11])); // the line break
    RDAssertTrue(NSEqualRanges(NSMakeRange(12, 3), [page wordRangeAtIndex:12]));
}

RDTest(aRangeIsCoveredByOneBoxPerLine) {
    RDPageText *page = Sample();
    NSArray *boxes = [page boxesForRange:NSMakeRange(3, 10)]; // "lo world" + break + "F"
    RDAssertEqualInt(2, boxes.count);
    RDBox *first = [boxes objectAtIndex:0], *second = [boxes objectAtIndex:1];
    RDAssertTrue(first.x0 == 40 && first.x1 == 120 && first.y0 == 10 && first.y1 == 20);
    RDAssertTrue(second.x0 == 10 && second.x1 == 20 && second.y0 == 30 && second.y1 == 40);
    boxes = [page boxesForRange:NSMakeRange(7, 2)];
    RDAssertEqualInt(1, boxes.count);
    RDAssertTrue([[boxes objectAtIndex:0] x0] == 80 && [[boxes objectAtIndex:0] x1] == 100);
}

RDTest(rangesWithNothingToDrawGiveNoBoxes) {
    RDPageText *page = Sample();
    RDAssertEqualInt(0, [page boxesForRange:NSMakeRange(3, 0)].count);
    RDAssertEqualInt(0, [page boxesForRange:NSMakeRange(11, 1)].count); // only the line break
    RDAssertEqualInt(0, [page boxesForRange:NSMakeRange(100, 5)].count);
    RDAssertEqualInt(1, [page boxesForRange:NSMakeRange(16, 100)].count); // cut at the end: "bar"
}

RDTest(pageTextClampsRangesWhenGivingStrings) {
    RDPageText *page = Sample();
    RDAssertEqualObjects(@" bar", [page stringWithRange:NSMakeRange(15, 100)]);
    RDAssertEqualObjects(@"Hello", [page stringWithRange:NSMakeRange(0, 5)]);
    RDAssertEqualObjects(@"", [page stringWithRange:NSMakeRange(100, 5)]);
    RDAssertEqualInt(19, page.length);
}

RDTest(pageTextWithTooFewBoxesFindsNothingInsteadOfFailing) {
    RDPageText *page = [RDPageText pageTextWithString:@"abc" boxes:[NSData data]];
    RDAssertEqualInt(3, page.length);
    RDAssertEqualInt(NSNotFound, [page indexAtX:1 y:1 slop:100]);
    RDAssertEqualInt(NSNotFound, [page nearestIndexAtX:1 y:1]);
    RDAssertEqualInt(0, [page boxesForRange:NSMakeRange(0, 3)].count);
    RDAssertTrue(NSEqualRanges(NSMakeRange(0, 3), [page wordRangeAtIndex:1]));
}

RDTest(aLineBoxGrowsToHoldEveryCharacterOnTheLine) {
    // Two characters on one line, the second taller and further left than the first.
    double boxes[8] = {50, 10, 60, 20, 40, 8, 50, 22};
    RDPageText *page = [RDPageText pageTextWithString:@"AB"
                                                boxes:[NSData dataWithBytes:boxes
                                                                     length:sizeof boxes]];
    NSArray *lines = [page boxesForRange:NSMakeRange(0, 2)];
    RDAssertEqualInt(1, lines.count);
    RDBox *box = [lines objectAtIndex:0];
    RDAssertTrue(box.x0 == 40 && box.y0 == 8 && box.x1 == 60 && box.y1 == 22);
}

RDTest(aCharacterAboveTheLineStartsANewBox) {
    // "A" low on the page, then "B" higher up (the next column): two boxes, not one tall one.
    double boxes[8] = {10, 30, 20, 40, 30, 10, 40, 20};
    RDPageText *page = [RDPageText pageTextWithString:@"AB"
                                                boxes:[NSData dataWithBytes:boxes
                                                                     length:sizeof boxes]];
    RDAssertEqualInt(2, [page boxesForRange:NSMakeRange(0, 2)].count);
}

#import "RDPaintCheck.h"
#import "RDTest.h"

// A grid of columns x rows RGBA cells, filled with one colour.
static NSMutableData *Grid(NSUInteger columns, NSUInteger rows, uint8_t r, uint8_t g, uint8_t b) {
    NSMutableData *data = [NSMutableData dataWithLength:columns * rows * 4];
    uint8_t *bytes = data.mutableBytes;
    for (NSUInteger i = 0; i < columns * rows; i++) {
        bytes[i * 4] = r;
        bytes[i * 4 + 1] = g;
        bytes[i * 4 + 2] = b;
        bytes[i * 4 + 3] = 255;
    }
    return data;
}

static void SetCell(NSMutableData *grid, NSUInteger columns, NSUInteger column, NSUInteger row,
                    uint8_t r, uint8_t g, uint8_t b) {
    uint8_t *cell = (uint8_t *)grid.mutableBytes + (row * columns + column) * 4;
    cell[0] = r;
    cell[1] = g;
    cell[2] = b;
}

static RDPaintResult Check(NSData *grid) {
    return [RDPaintCheck checkGrid:grid columns:16 rows:16 backgroundRed:244 green:236 blue:216];
}

RDTest(aPageWithTextInsideCleanMarginsIsPainted) {
    NSMutableData *grid = Grid(16, 16, 244, 236, 216);
    for (NSUInteger row = 3; row < 12; row++)
        for (NSUInteger column = 2; column < 14; column += 3)
            SetCell(grid, 16, column, row, 91, 70, 54);
    RDAssertEqualInt(RDPaintResultPainted, Check(grid));
}

RDTest(aPageThatIsOnlyBackgroundIsBlank) {
    RDAssertEqualInt(RDPaintResultBlank, Check(Grid(16, 16, 244, 236, 216)));
}

RDTest(aPageWithDarkMarginsWasCapturedBeforeItWasPainted) {
    NSMutableData *grid = Grid(16, 16, 0, 0, 0); // an unpainted capture comes out black
    RDAssertEqualInt(RDPaintResultBadMargins, Check(grid));
    NSMutableData *halfDone = Grid(16, 16, 244, 236, 216);
    for (NSUInteger row = 8; row < 16; row++)
        for (NSUInteger column = 0; column < 16; column++)
            SetCell(halfDone, 16, column, row, 20, 20, 20); // the lower half is dark
    RDAssertEqualInt(RDPaintResultBadMargins, Check(halfDone));
}

RDTest(aFewOddMarginCellsAreForgiven) {
    NSMutableData *grid = Grid(16, 16, 244, 236, 216);
    for (NSUInteger row = 3; row < 12; row++)
        SetCell(grid, 16, 8, row, 91, 70, 54);
    SetCell(grid, 16, 0, 0, 30, 30, 30);
    SetCell(grid, 16, 15, 9, 30, 30, 30);
    RDAssertEqualInt(RDPaintResultPainted, Check(grid));
    SetCell(grid, 16, 5, 15, 30, 30, 30);
    RDAssertEqualInt(RDPaintResultBadMargins, Check(grid)); // three is too many
}

RDTest(aSmallColourDifferenceIsNotInk) {
    NSMutableData *grid = Grid(16, 16, 244, 236, 216);
    for (NSUInteger row = 3; row < 12; row++)
        SetCell(grid, 16, 8, row, 236, 228, 208); // slightly darker paper, not text
    RDAssertEqualInt(RDPaintResultBlank, Check(grid));
}

RDTest(aSingleDarkCellIsNotEnoughInk) {
    NSMutableData *grid = Grid(16, 16, 244, 236, 216);
    SetCell(grid, 16, 8, 8, 0, 0, 0);
    RDAssertEqualInt(RDPaintResultBlank, Check(grid));
}

RDTest(aGridOfTheWrongSizeIsNotTrusted) {
    RDAssertEqualInt(RDPaintResultBadMargins, [RDPaintCheck checkGrid:[NSData dataWithBytes:"x"
                                                                                     length:1]
                                                              columns:16
                                                                 rows:16
                                                        backgroundRed:0
                                                                green:0
                                                                 blue:0]);
    RDAssertEqualInt(RDPaintResultBadMargins,
                     [RDPaintCheck checkGrid:Grid(3, 3, 0, 0, 0)
                                     columns:3
                                        rows:3
                               backgroundRed:0
                                       green:0
                                        blue:0]); // too small to have a margin
    RDAssertEqualInt(RDPaintResultBadMargins, [RDPaintCheck checkGrid:nil
                                                              columns:16
                                                                 rows:16
                                                        backgroundRed:0
                                                                green:0
                                                                 blue:0]);
}

RDTest(theMarginIsAllFourEdges) {
    for (int edge = 0; edge < 4; edge++) {
        NSMutableData *grid = Grid(16, 16, 244, 236, 216);
        for (NSUInteger row = 3; row < 12; row++)
            SetCell(grid, 16, 8, row, 91, 70, 54);
        for (NSUInteger i = 0; i < 16; i++) {
            NSUInteger column = edge == 0 ? i : (edge == 1 ? i : (edge == 2 ? 0 : 15)),
                       row = edge == 0 ? 0 : (edge == 1 ? 15 : i);
            SetCell(grid, 16, column, row, 20, 20, 20);
        }
        RDAssertEqualInt(RDPaintResultBadMargins, Check(grid));
    }
}

RDTest(everyColourChannelCounts) {
    NSMutableData *greenOff = Grid(16, 16, 244, 236, 216);
    for (NSUInteger i = 0; i < 16; i++)
        SetCell(greenOff, 16, i, 0, 244, 90, 216); // only green is wrong along the top edge
    RDAssertEqualInt(RDPaintResultBadMargins, Check(greenOff));
    NSMutableData *blueInk = Grid(16, 16, 244, 236, 216);
    for (NSUInteger row = 3; row < 12; row++)
        SetCell(blueInk, 16, 8, row, 244, 236, 120); // ink that differs only in blue
    RDAssertEqualInt(RDPaintResultPainted, Check(blueInk));
}

RDTest(aMarginThatIsNearlyThePageColourIsFine) {
    NSMutableData *grid = Grid(16, 16, 244, 236, 216);
    for (NSUInteger row = 3; row < 12; row++)
        SetCell(grid, 16, 8, row, 91, 70, 54);
    for (NSUInteger i = 0; i < 16; i++)
        SetCell(grid, 16, i, 0, 238, 230,
                210); // a shade darker along the top, as text beside a narrow margin averages
    RDAssertEqualInt(RDPaintResultPainted, Check(grid));
}

#import "RDPaintCheck.h"

static const int kMarginTolerance =
    40; // per colour channel; text near a narrow margin still averages well inside this
static const NSUInteger kMarginMisses = 2; // a stray cell or two is forgiven
static const int kInkTolerance =
    12; // text covers only a fifth of a cell, so its average is only slightly off the paper
static const NSUInteger kInkCells = 6;

static int Difference(const uint8_t *cell, uint8_t red, uint8_t green, uint8_t blue) {
    int dr = abs((int)cell[0] - red), dg = abs((int)cell[1] - green), db = abs((int)cell[2] - blue);
    return MAX(dr, MAX(dg, db));
}

@implementation RDPaintCheck

+ (RDPaintResult)checkGrid:(NSData *)grid
                   columns:(NSUInteger)columns
                      rows:(NSUInteger)rows
             backgroundRed:(uint8_t)red
                     green:(uint8_t)green
                      blue:(uint8_t)blue {
    if (columns < 4 || rows < 4 || grid.length != columns * rows * 4)
        return RDPaintResultBadMargins;
    const uint8_t *bytes = grid.bytes;
    NSUInteger misses = 0, ink = 0;
    for (NSUInteger row = 0; row < rows; row++) {
        for (NSUInteger column = 0; column < columns; column++) {
            int difference = Difference(bytes + (row * columns + column) * 4, red, green, blue);
            BOOL inMargin = row == 0 || row == rows - 1 || column == 0 || column == columns - 1;
            if (inMargin && difference > kMarginTolerance)
                misses++;
            if (!inMargin && difference > kInkTolerance)
                ink++;
        }
    }
    if (misses > kMarginMisses)
        return RDPaintResultBadMargins;
    return ink >= kInkCells ? RDPaintResultPainted : RDPaintResultBlank;
}

@end

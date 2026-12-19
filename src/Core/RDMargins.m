#import "RDMargins.h"

@implementation RDMargins

+ (RDBox *)contentBoxOfPixels:(NSData *)gray
                        width:(NSUInteger)width
                       height:(NSUInteger)height
                    threshold:(unsigned)threshold
                       minInk:(NSUInteger)minInk {
    if (width == 0 || height == 0 || gray.length < width * height)
        return nil;
    const unsigned char *pixels = gray.bytes;
    NSUInteger *columns = calloc(width, sizeof(NSUInteger));
    NSUInteger *rows = calloc(height, sizeof(NSUInteger));
    for (NSUInteger y = 0; y < height; y++) {
        for (NSUInteger x = 0; x < width; x++) {
            if (pixels[y * width + x] < threshold) {
                columns[x]++;
                rows[y]++;
            }
        }
    }
    NSUInteger x0 = NSNotFound, x1 = 0, y0 = NSNotFound, y1 = 0;
    for (NSUInteger x = 0; x < width; x++) {
        if (columns[x] >= minInk) {
            if (x0 == NSNotFound)
                x0 = x;
            x1 = x + 1;
        }
    }
    for (NSUInteger y = 0; y < height; y++) {
        if (rows[y] >= minInk) {
            if (y0 == NSNotFound)
                y0 = y;
            y1 = y + 1;
        }
    }
    free(columns);
    free(rows);
    if (x0 == NSNotFound || y0 == NSNotFound)
        return nil;
    return [RDBox boxWithX0:(double)x0 / width
                         y0:(double)y0 / height
                         x1:(double)x1 / width
                         y1:(double)y1 / height];
}

+ (double)areaOfBox:(RDBox *)box {
    return (box.x1 - box.x0) * (box.y1 - box.y0);
}

+ (RDBox *)cropFromSampleBoxes:(NSArray *)boxes pad:(double)pad minimumSamples:(NSUInteger)n {
    double x0 = 1, y0 = 1, x1 = 0, y1 = 0;
    NSUInteger used = 0;
    for (RDBox *box in boxes) {
        if ([self areaOfBox:box] > 0.9)
            continue; // a picture page: it would stop the text pages being trimmed
        x0 = MIN(x0, box.x0);
        y0 = MIN(y0, box.y0);
        x1 = MAX(x1, box.x1);
        y1 = MAX(y1, box.y1);
        used++;
    }
    if (used == 0 || used < n)
        return nil;
    x0 = MAX(0, x0 - pad);
    y0 = MAX(0, y0 - pad);
    x1 = MIN(1, x1 + pad);
    y1 = MIN(1, y1 + pad);
    if (x1 - x0 >= 0.95 && y1 - y0 >= 0.95)
        return nil;
    return [RDBox boxWithX0:x0 y0:y0 x1:x1 y1:y1];
}

@end

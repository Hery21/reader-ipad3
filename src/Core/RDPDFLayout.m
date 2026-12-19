#import "RDPDFLayout.h"

@implementation RDPDFLayout

- (instancetype)initWithPageSizes:(NSArray *)pageSizes width:(double)width spacing:(double)spacing {
    if ((self = [super init])) {
        NSMutableArray *tops = [NSMutableArray array], *heights = [NSMutableArray array];
        double y = 0;
        for (NSUInteger i = 0; i < pageSizes.count; i++) {
            NSArray *size = [pageSizes objectAtIndex:i];
            double w = size.count == 2 ? [[size objectAtIndex:0] doubleValue] : 0;
            double h = size.count == 2 ? [[size objectAtIndex:1] doubleValue] : 0;
            double height = w > 0 && h > 0 ? width * h / w : width;
            if (i > 0)
                y += spacing;
            [tops addObject:[NSNumber numberWithDouble:y]];
            [heights addObject:[NSNumber numberWithDouble:height]];
            y += height;
        }
        _tops = [tops copy];
        _heights = [heights copy];
        _width = width;
        _spacing = spacing;
        _totalHeight = y;
    }
    return self;
}

- (NSUInteger)pageCount {
    return _tops.count;
}

- (double)totalHeight {
    return _totalHeight;
}

- (double)topOfPage:(NSUInteger)page {
    return [[_tops objectAtIndex:page] doubleValue];
}

- (double)heightOfPage:(NSUInteger)page {
    return [[_heights objectAtIndex:page] doubleValue];
}

- (NSUInteger)pageAtY:(double)y {
    // Binary search for the last page whose top is at or above y.
    NSUInteger low = 0, high = _tops.count;
    while (high - low > 1) {
        NSUInteger middle = (low + high) / 2;
        if ([self topOfPage:middle] <= y)
            low = middle;
        else
            high = middle;
    }
    return low;
}

- (NSRange)pagesFrom:(double)top to:(double)bottom {
    if (_tops.count == 0)
        return NSMakeRange(0, 0);
    NSUInteger first = [self pageAtY:top], last = [self pageAtY:bottom];
    // A band that starts in a gap does not show the page above it.
    if (first < last && top >= [self topOfPage:first] + [self heightOfPage:first])
        first++;
    return NSMakeRange(first, last - first + 1);
}

- (double)fractionDownPageAtY:(double)y {
    if (_tops.count == 0)
        return 0;
    NSUInteger page = [self pageAtY:y];
    double fraction = (y - [self topOfPage:page]) / [self heightOfPage:page];
    return fraction < 0 ? 0 : (fraction > 1 ? 1 : fraction);
}

@end

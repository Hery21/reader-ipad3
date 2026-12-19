#import "RDPageText.h"
#import "RDWords.h"

@implementation RDBox

@synthesize x0 = _x0, y0 = _y0, x1 = _x1, y1 = _y1;

+ (RDBox *)boxWithX0:(double)x0 y0:(double)y0 x1:(double)x1 y1:(double)y1 {
    RDBox *box = [[RDBox alloc] init];
    box->_x0 = x0;
    box->_y0 = y0;
    box->_x1 = x1;
    box->_y1 = y1;
    return box;
}

@end

@implementation RDPageText

@synthesize string = _string;

+ (RDPageText *)pageTextWithString:(NSString *)string boxes:(NSData *)boxes {
    RDPageText *page = [[RDPageText alloc] init];
    page->_string = [string copy];
    page->_boxes = [boxes copy];
    page->_hasBoxes = boxes.length >= string.length * 4 * sizeof(double);
    return page;
}

- (NSUInteger)length {
    return _string.length;
}

/// The box of character `i`, or NO if it has none (a line break, or no box data).
- (BOOL)getBox:(double *)box ofIndex:(NSUInteger)i {
    if (!_hasBoxes || i >= _string.length)
        return NO;
    memcpy(box, (const double *)_boxes.bytes + i * 4, 4 * sizeof(double));
    return box[2] > box[0] && box[3] > box[1];
}

/// How far the point is from the box (0 inside it).
static double Distance(const double *box, double x, double y) {
    double dx = x < box[0] ? box[0] - x : (x > box[2] ? x - box[2] : 0);
    double dy = y < box[1] ? box[1] - y : (y > box[3] ? y - box[3] : 0);
    return sqrt(dx * dx + dy * dy);
}

- (NSUInteger)indexAtX:(double)x y:(double)y slop:(double)slop {
    NSUInteger best = NSNotFound;
    double bestDistance = slop;
    for (NSUInteger i = 0; i < _string.length; i++) {
        double box[4];
        if (![self getBox:box ofIndex:i])
            continue;
        double distance = Distance(box, x, y);
        if (distance <= bestDistance && (best == NSNotFound || distance < bestDistance)) {
            best = i;
            bestDistance = distance;
        }
    }
    return best;
}

- (NSUInteger)nearestIndexAtX:(double)x y:(double)y {
    NSUInteger best = NSNotFound;
    double bestDistance = 0;
    for (NSUInteger i = 0; i < _string.length; i++) {
        double box[4];
        if (![self getBox:box ofIndex:i])
            continue;
        double distance = Distance(box, x, y);
        if (best == NSNotFound || distance < bestDistance) {
            best = i;
            bestDistance = distance;
        }
    }
    return best;
}

- (NSRange)wordRangeAtIndex:(NSUInteger)index {
    return [RDWords wordRangeInString:_string atIndex:index];
}

- (NSArray *)boxesForRange:(NSRange)range {
    NSMutableArray *boxes = [NSMutableArray array];
    // Stopping at the end only saves looping: getBox refuses anything past it (no test can see it).
    NSUInteger end = MIN(NSMaxRange(range), _string.length);
    BOOL open = NO;
    double line[4] = {0, 0, 0, 0};
    for (NSUInteger i = range.location; i < end; i++) {
        double box[4];
        if (![self getBox:box ofIndex:i])
            continue;
        double centre = (box[1] + box[3]) / 2;
        if (open && (centre < line[1] || centre > line[3])) { // on another line
            [boxes addObject:[RDBox boxWithX0:line[0] y0:line[1] x1:line[2] y1:line[3]]];
            open = NO;
        }
        if (!open) {
            memcpy(line, box, sizeof line);
            open = YES;
        } else {
            line[0] = MIN(line[0], box[0]);
            line[1] = MIN(line[1], box[1]);
            line[2] = MAX(line[2], box[2]);
            line[3] = MAX(line[3], box[3]);
        }
    }
    if (open)
        [boxes addObject:[RDBox boxWithX0:line[0] y0:line[1] x1:line[2] y1:line[3]]];
    return boxes;
}

- (NSString *)stringWithRange:(NSRange)range {
    if (range.location >= _string.length)
        return @"";
    return [_string
        substringWithRange:NSMakeRange(range.location,
                                       MIN(range.length, _string.length - range.location))];
}

@end

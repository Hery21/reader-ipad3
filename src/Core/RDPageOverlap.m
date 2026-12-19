#import "RDPageOverlap.h"

@implementation RDPageOverlap

+ (NSUInteger)pageForRange:(NSRange)range pageStarts:(NSArray *)pageStarts total:(NSUInteger)total {
    NSUInteger count = pageStarts.count, best = 0, bestShared = 0;
    for (NSUInteger page = 0; page < count; page++) {
        NSUInteger start = [[pageStarts objectAtIndex:page] unsignedIntegerValue];
        NSUInteger end =
            page + 1 < count ? [[pageStarts objectAtIndex:page + 1] unsignedIntegerValue] : total;
        if (range.location >= start && range.location < end && bestShared == 0)
            best = page; // the page holding the start, if nothing overlaps more
        NSRange shared = NSIntersectionRange(range, NSMakeRange(start, end - start));
        if (shared.length > bestShared) {
            best = page;
            bestShared = shared.length;
        }
    }
    if (bestShared == 0 && range.location >= total && count)
        return count - 1;
    return best;
}

@end

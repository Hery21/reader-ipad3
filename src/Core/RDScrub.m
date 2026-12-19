#import "RDScrub.h"

@implementation RDScrub

+ (NSUInteger)pageAtFraction:(double)fraction pageCount:(NSUInteger)pageCount {
    if (pageCount <= 1 || fraction != fraction || fraction <= 0)
        return 0;
    if (fraction >= 1)
        return pageCount - 1;
    return (NSUInteger)(fraction * (pageCount - 1) + 0.5);
}

+ (double)fractionOfPage:(NSUInteger)page pageCount:(NSUInteger)pageCount {
    if (pageCount <= 1)
        return 0;
    return (double)MIN(page, pageCount - 1) / (double)(pageCount - 1);
}

@end

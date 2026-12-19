#import "RDPDFDrawPlan.h"

const double RDPDFCheapPageSeconds = 0.15;

@implementation RDPDFDrawPlan

+ (BOOL)nextPageFromWanted:(NSArray *)wanted
              visibleCount:(NSUInteger)visibleCount
               drawnScales:(NSDictionary *)drawnScales
               fastSeconds:(NSDictionary *)fastSeconds
                sharpScale:(double)sharpScale
                      page:(NSUInteger *)page
                     scale:(double *)scale {
    for (NSNumber *candidate in wanted) {
        if (![drawnScales objectForKey:candidate]) {
            *page = candidate.unsignedIntegerValue;
            *scale = 1;
            return YES;
        }
    }
    NSUInteger onScreen = MIN(visibleCount, wanted.count);
    for (NSUInteger i = 0; i < onScreen; i++) {
        NSNumber *candidate = [wanted objectAtIndex:i];
        NSNumber *seconds = [fastSeconds objectForKey:candidate];
        if ([[drawnScales objectForKey:candidate] doubleValue] < sharpScale && seconds &&
            seconds.doubleValue < RDPDFCheapPageSeconds) {
            *page = candidate.unsignedIntegerValue;
            *scale = sharpScale;
            return YES;
        }
    }
    return NO;
}

@end

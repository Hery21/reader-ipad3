#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Pages drawn at 1x faster than this are cheap enough to draw again sharp.
extern const double RDPDFCheapPageSeconds;

/// Decides which PDF page to draw next and how sharp. Every wanted page is first drawn fast (1x),
/// most wanted first; once none is missing, the pages on screen that drew cheaply are drawn again
/// at `sharpScale`. Image-heavy pages stay at 1x, so one slow page never slows the rest.
@interface RDPDFDrawPlan : NSObject

/// `wanted`: pages to draw, most wanted first; the first `visibleCount` are on screen.
/// `drawnScales`: page -> the scale its picture was drawn at (no entry: not drawn).
/// `fastSeconds`: page -> how long its 1x drawing took.
/// Returns NO when there is nothing to draw; otherwise sets `page` and `scale`.
+ (BOOL)nextPageFromWanted:(NSArray<NSNumber *> *)wanted
              visibleCount:(NSUInteger)visibleCount
               drawnScales:(NSDictionary<NSNumber *, NSNumber *> *)drawnScales
               fastSeconds:(NSDictionary<NSNumber *, NSNumber *> *)fastSeconds
                sharpScale:(double)sharpScale
                      page:(NSUInteger *)page
                     scale:(double *)scale;

@end

NS_ASSUME_NONNULL_END

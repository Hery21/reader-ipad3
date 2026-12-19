#import "RDPageText.h"
#import <Foundation/Foundation.h>

/// Finding the empty margins of book pages, so each page can be shown without them. Boxes are in
/// fractions of the page (0...1 across and down).
@interface RDMargins : NSObject
/// Where the dark pixels of a greyscale picture (`width` x `height` bytes, one per pixel, 255
/// white) are: the smallest box holding every row and column that has at least `minInk` pixels
/// darker than `threshold`. Nil if there are none, or the data is too short.
+ (RDBox *)contentBoxOfPixels:(NSData *)gray
                        width:(NSUInteger)width
                       height:(NSUInteger)height
                    threshold:(unsigned)threshold
                       minInk:(NSUInteger)minInk;

/// One crop for a whole book from the content boxes of sample pages: their union, grown by `pad` on
/// each side and kept within the page. A box covering more than 90% of the page (a picture page)
/// is left out. Nil (no crop) if fewer than `minimumSamples` are left, or the crop would trim
/// almost nothing (it covers 95% or more of the page's width and of its height).
+ (RDBox *)cropFromSampleBoxes:(NSArray<RDBox *> *)boxes
                           pad:(double)pad
                minimumSamples:(NSUInteger)n;

+ (double)areaOfBox:(RDBox *)box;
@end

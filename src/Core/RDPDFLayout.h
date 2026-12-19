#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Where the pages of a PDF sit in one vertical column: each page scaled to the column's width,
/// with a gap between pages. Plain numbers (points), so it can be tested on the host.
@interface RDPDFLayout : NSObject {
  @private
    NSArray *_tops;    // NSNumber, the y of each page's top
    NSArray *_heights; // NSNumber
    double _width;
    double _spacing;
    double _totalHeight;
}

/// `pageSizes` holds one entry per page: an NSArray of two NSNumbers, width and height
/// (the PDF's own units). A page with no size counts as square.
- (instancetype)initWithPageSizes:(NSArray<NSArray<NSNumber *> *> *)pageSizes
                            width:(double)width
                          spacing:(double)spacing;

@property (nonatomic, readonly) NSUInteger pageCount;
/// Top of the first page to bottom of the last.
@property (nonatomic, readonly) double totalHeight;

- (double)topOfPage:(NSUInteger)page;
- (double)heightOfPage:(NSUInteger)page;

/// The page at height `y`: the page whose top is at or above it (a gap belongs to the page above).
/// Above the first page is page 0; below the last, the last page.
- (NSUInteger)pageAtY:(double)y;

/// The pages showing in the band from `top` to `bottom`, as a range. Empty for an empty layout.
- (NSRange)pagesFrom:(double)top to:(double)bottom;

/// How far down its page `y` is, 0...1 (in the gap below a page: 1).
- (double)fractionDownPageAtY:(double)y;

@end

NS_ASSUME_NONNULL_END

#import <Foundation/Foundation.h>

/// A rectangle on a PDF page, in the page's points (origin at the top left, y down).
@interface RDBox : NSObject {
  @private
    double _x0, _y0, _x1, _y1;
}
+ (RDBox *)boxWithX0:(double)x0 y0:(double)y0 x1:(double)x1 y1:(double)y1;
@property (nonatomic, readonly) double x0, y0, x1, y1;
@end

/// The text of one PDF page with where each character is, so words can be touched, selected and
/// highlighted. Indexes are UTF-16 positions in `string`.
@interface RDPageText : NSObject {
  @private
    NSString *_string;
    NSData *_boxes;
    BOOL _hasBoxes;
}
/// `boxes` holds four doubles (x0, y0, x1, y1) for each UTF-16 unit of `string`. A box with no
/// width or height (a line break, say) is not on the page. Too little data: no character has a box.
+ (RDPageText *)pageTextWithString:(NSString *)string boxes:(NSData *)boxes;

@property (nonatomic, readonly) NSString *string;
@property (nonatomic, readonly) NSUInteger length;

/// The character whose box is within `slop` points of the point, the nearest of them; NSNotFound if
/// there is none.
- (NSUInteger)indexAtX:(double)x y:(double)y slop:(double)slop;
/// The nearest character with a box, however far (for dragging a selection); NSNotFound if the page
/// has none.
- (NSUInteger)nearestIndexAtX:(double)x y:(double)y;
- (NSRange)wordRangeAtIndex:(NSUInteger)index;
/// One box per line the range covers (line breaks and characters with no box are skipped).
- (NSArray<RDBox *> *)boxesForRange:(NSRange)range;
/// The text of the range, kept within the string.
- (NSString *)stringWithRange:(NSRange)range;
@end

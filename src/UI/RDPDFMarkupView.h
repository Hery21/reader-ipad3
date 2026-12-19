#import "RDAnnotationStore.h"
#import "RDPageText.h"
#import <UIKit/UIKit.h>

/// Laid over one PDF page: the highlights, the note icons and the current selection, drawn from the
/// page's text boxes. It does not take touches; the reader asks it what is where.
@interface RDPDFMarkupView : UIView
/// The page's size in PDF points, which its bounds are scaled from.
@property (nonatomic) CGSize pageSize;
@property (nonatomic, strong) RDPageText *pageText;
@property (nonatomic, copy) NSArray<RDHighlight *> *highlights;
/// Characters shown as selected (length 0 for none), in `selectionColor` (nil: the usual blue).
@property (nonatomic) NSRange selection;
@property (nonatomic, strong) UIColor *selectionColor;

/// A point in this view as a point on the page, in PDF points.
- (CGPoint)pagePointFromViewPoint:(CGPoint)point;
/// The rectangle covering `range`, in this view's coordinates (CGRectNull if it shows nothing).
- (CGRect)rectForRange:(NSRange)range;
/// One rectangle per line the range covers, top to bottom, in this view's coordinates.
- (NSArray<NSValue *> *)lineRectsForRange:(NSRange)range;
/// The highlight whose text is under the point, the last drawn one if they overlap.
- (RDHighlight *)highlightAtPoint:(CGPoint)point;
/// Where a highlight's note icon is, in this view's coordinates (CGRectNull if it has none).
- (CGRect)noteIconRectForHighlight:(RDHighlight *)highlight;
/// The highlight whose note icon is under the point.
- (RDHighlight *)noteIconAtPoint:(CGPoint)point;
@end

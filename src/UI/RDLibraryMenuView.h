#import "RDLibraryTheme.h"
#import <UIKit/UIKit.h>

/// The library's own drop-down panel (for sort and filter): a rounded card with headings and rows,
/// a tick on the chosen ones, shown over the page under a button. A tap outside closes it.
@interface RDLibraryMenuView : UIView
- (instancetype)initWithTheme:(RDLibraryTheme *)theme;
- (void)addHeading:(NSString *)text;
- (void)addItem:(NSString *)title selected:(BOOL)selected handler:(void (^)(void))handler;
/// Covers `container` and puts the panel under `anchor` (in the container's coordinates), its
/// right edge lined up with the anchor's.
- (void)showInView:(UIView *)container below:(CGRect)anchor;
- (void)dismiss;
@end

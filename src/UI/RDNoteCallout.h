#import <UIKit/UIKit.h>

/// A small speech bubble that shows a note's text beside the thing it belongs to (a pin, or the ✎
/// icon of a highlight), with an Edit button. A tap anywhere else closes it.
@interface RDNoteCallout : UIView
/// Shows the bubble in `container`, pointing at `anchor` (in the container's coordinates), in the
/// given colours. `onEdit` runs after the bubble has closed, when Edit is tapped.
+ (RDNoteCallout *)showInView:(UIView *)container
                       anchor:(CGRect)anchor
                        title:(NSString *)title
                         text:(NSString *)text
                        paper:(UIColor *)paper
                          ink:(UIColor *)ink
                       accent:(UIColor *)accent
                       onEdit:(void (^)(void))onEdit;
- (void)dismiss;
@end

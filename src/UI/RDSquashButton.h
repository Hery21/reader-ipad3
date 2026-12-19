#import <UIKit/UIKit.h>

/// A button that squashes when pressed (wider and flatter) and springs back stretched when let go.
@interface RDSquashButton : UIButton
/// How hard it squashes: 0.12 by default; use less on big or crowded buttons.
@property (nonatomic) CGFloat squash;
@end

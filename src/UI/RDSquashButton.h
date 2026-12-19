#import <UIKit/UIKit.h>

/// A button that shrinks when pressed, as if pushed in, and springs back past its size when let go.
@interface RDSquashButton : UIButton
/// How much it shrinks (0.1 = to 90%); use less on big buttons.
@property (nonatomic) CGFloat squash;
@end

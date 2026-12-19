#import "RDSquashButton.h"
#import <QuartzCore/QuartzCore.h>

/// A press is shown at least this long, so even a quick tap is seen to squash.
static const CFTimeInterval kLeastPress = 0.14;

@interface RDSquashButton ()
@property (nonatomic) CFTimeInterval pressedAt;
@end

@implementation RDSquashButton

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame]))
        _squash = 0.15;
    return self;
}

- (void)setHighlighted:(BOOL)highlighted {
    BOOL changed = highlighted != self.highlighted;
    [super setHighlighted:highlighted];
    if (!changed)
        return;
    UIViewAnimationOptions options =
        UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState;
    if (highlighted) {
        self.pressedAt = CACurrentMediaTime();
        [UIView animateWithDuration:0.08
                              delay:0
                            options:options | UIViewAnimationOptionCurveEaseOut
                         animations:^{
                             self.transform =
                                 CGAffineTransformMakeScale(1 + self.squash, 1 - self.squash * 1.3);
                         }
                         completion:nil];
        return;
    }
    // Let go: springs through a stretch (taller, narrower) and settles.
    CFTimeInterval wait = MAX(0, kLeastPress - (CACurrentMediaTime() - self.pressedAt));
    [UIView animateWithDuration:0.5
                          delay:wait
         usingSpringWithDamping:0.35
          initialSpringVelocity:0
                        options:options
                     animations:^{
                         self.transform = CGAffineTransformIdentity;
                     }
                     completion:nil];
}

@end

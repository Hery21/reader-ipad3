#import "RDSquashButton.h"

@implementation RDSquashButton

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame]))
        _squash = 0.12;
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
        [UIView animateWithDuration:0.1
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
    [UIView animateWithDuration:0.5
                          delay:0
         usingSpringWithDamping:0.35
          initialSpringVelocity:0
                        options:options
                     animations:^{
                         self.transform = CGAffineTransformIdentity;
                     }
                     completion:nil];
}

@end

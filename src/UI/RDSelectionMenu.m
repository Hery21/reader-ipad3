#import "RDSelectionMenu.h"
#import "RDTextPageView.h"

static const CGFloat kHeight = 48, kPointer = 12, kMargin = 12, kDot = 28;

@interface RDSelectionMenu ()
@property (nonatomic, copy) void (^onItem)(NSString *);
@property (nonatomic, copy) void (^onColour)(NSUInteger);
@end

@implementation RDSelectionMenu

+ (RDSelectionMenu *)showInView:(UIView *)container
                         anchor:(CGRect)anchor
                          items:(NSArray *)items
                   activeColour:(NSUInteger)activeColour
                         onItem:(void (^)(NSString *))onItem
                       onColour:(void (^)(NSUInteger))onColour {
    RDSelectionMenu *menu = [[RDSelectionMenu alloc] init];
    menu.onItem = onItem;
    menu.onColour = onColour;
    [menu buildWithItems:items activeColour:activeColour];
    // Above the anchor, centred on it and kept on the screen; below if there is no room above.
    CGSize size = menu.bounds.size, bounds = container.bounds.size;
    CGFloat x = MAX(
        kMargin, MIN(bounds.width - size.width - kMargin, CGRectGetMidX(anchor) - size.width / 2));
    BOOL above = CGRectGetMinY(anchor) - kPointer - size.height > kMargin;
    CGFloat y =
        above ? CGRectGetMinY(anchor) - kPointer - size.height : CGRectGetMaxY(anchor) + kPointer;
    menu.frame = CGRectMake(x, y, size.width, size.height);
    // The pointer: a small diamond, half hidden behind the bar.
    UIView *pointer = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 14, 14)];
    pointer.backgroundColor = menu.backgroundColor;
    pointer.transform = CGAffineTransformMakeRotation(M_PI_4);
    CGFloat pointerX = MAX(x + 24, MIN(x + size.width - 24, CGRectGetMidX(anchor)));
    pointer.center = CGPointMake(pointerX - x, above ? size.height : 0);
    pointer.userInteractionEnabled = NO;
    [menu insertSubview:pointer atIndex:0];
    menu.clipsToBounds = NO;
    [container addSubview:menu];
    menu.alpha = 0;
    menu.transform = CGAffineTransformMakeScale(0.94, 0.94);
    [UIView animateWithDuration:0.2
                          delay:0
         usingSpringWithDamping:0.8
          initialSpringVelocity:0
                        options:0
                     animations:^{
                         menu.alpha = 1;
                         menu.transform = CGAffineTransformIdentity;
                     }
                     completion:nil];
    return menu;
}

- (void)buildWithItems:(NSArray<NSString *> *)items activeColour:(NSUInteger)activeColour {
    self.backgroundColor = [UIColor colorWithRed:0.17 green:0.16 blue:0.15 alpha:0.97];
    self.layer.cornerRadius = kHeight / 2;
    self.layer.shadowColor = [UIColor blackColor].CGColor;
    self.layer.shadowOpacity = 0.3;
    self.layer.shadowRadius = 8;
    self.layer.shadowOffset = CGSizeMake(0, 3);
    UIFont *font = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
    CGFloat x = 6;
    for (NSString *item in items) {
        CGFloat width = ceil([item sizeWithAttributes:@{NSFontAttributeName : font}].width) + 28;
        UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
        button.frame = CGRectMake(x, 0, width, kHeight);
        [button setTitle:item forState:UIControlStateNormal];
        [button setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
        [button setTitleColor:[UIColor colorWithWhite:1 alpha:0.5]
                     forState:UIControlStateHighlighted];
        button.titleLabel.font = font;
        [button addTarget:self
                      action:@selector(itemTapped:)
            forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:button];
        x += width;
        UIView *divider = [[UIView alloc] initWithFrame:CGRectMake(x, 12, 1, kHeight - 24)];
        divider.backgroundColor = [UIColor colorWithWhite:1 alpha:0.18];
        [self addSubview:divider];
        x += 1;
    }
    x += 8;
    for (NSUInteger colour = 0; colour < 5; colour++) {
        UIButton *dot = [UIButton buttonWithType:UIButtonTypeCustom];
        dot.frame = CGRectMake(x, (kHeight - kDot) / 2, kDot, kDot);
        dot.layer.cornerRadius = kDot / 2;
        dot.backgroundColor = [[RDTextPageView highlightColor:colour] colorWithAlphaComponent:1];
        dot.layer.borderWidth = colour == activeColour ? 3 : 0;
        dot.layer.borderColor = [UIColor whiteColor].CGColor;
        dot.tag = (NSInteger)colour;
        dot.accessibilityLabel = @[ @"Yellow", @"Green", @"Blue", @"Pink", @"Orange" ][colour];
        [dot addTarget:self
                      action:@selector(dotTapped:)
            forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:dot];
        x += kDot + 8;
    }
    self.bounds = CGRectMake(0, 0, x + 6, kHeight);
}

- (void)itemTapped:(UIButton *)button {
    NSString *item = [button titleForState:UIControlStateNormal];
    [self dismiss];
    if (self.onItem)
        self.onItem(item);
}

- (void)dotTapped:(UIButton *)dot {
    [self dismiss];
    if (self.onColour)
        self.onColour((NSUInteger)dot.tag);
}

- (void)dismiss {
    self.userInteractionEnabled = NO;
    [UIView animateWithDuration:0.12
        animations:^{
            self.alpha = 0;
        }
        completion:^(BOOL finished) {
            [self removeFromSuperview];
        }];
}

@end

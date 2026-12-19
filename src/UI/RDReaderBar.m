#import "RDReaderBar.h"
#import "RDLibraryIcons.h"
#import "RDSquashButton.h"

static const CGFloat kButton = 44, kGap = 8, kEdge = 10;

@interface RDReaderBar ()
@property (nonatomic, strong) UILabel *titleLabel, *subtitleLabel;
@property (nonatomic, strong) NSMutableArray<UIButton *> *tools;
@property (nonatomic, strong) UIColor *ink;
@property (nonatomic, strong) UIColor *paper;
@property (nonatomic) BOOL shown;
@end

@implementation RDReaderBar

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        _tools = [NSMutableArray array];
        self.layer.cornerRadius = 28;
        self.layer.borderWidth = 1;
        self.alpha = 0;
        self.hidden = YES;
        self.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        _backButton = [[RDSquashButton alloc] initWithFrame:CGRectZero];
        [_backButton setImage:[RDLibraryIcons back] forState:UIControlStateNormal];
        [_backButton setTitle:@"Library" forState:UIControlStateNormal];
        _backButton.titleLabel.font = [UIFont systemFontOfSize:16];
        _backButton.imageEdgeInsets = UIEdgeInsetsMake(0, -4, 0, 4);
        _backButton.contentEdgeInsets = UIEdgeInsetsMake(0, 12, 0, 18);
        _backButton.layer.cornerRadius = kButton / 2;
        _backButton.layer.borderWidth = 1;
        [self addSubview:_backButton];
        _titleLabel = [[UILabel alloc] init];
        _titleLabel.font = [UIFont fontWithName:@"Georgia-Bold" size:18];
        _titleLabel.textAlignment = NSTextAlignmentCenter;
        [self addSubview:_titleLabel];
        _subtitleLabel = [[UILabel alloc] init];
        _subtitleLabel.font = [UIFont systemFontOfSize:13];
        _subtitleLabel.textAlignment = NSTextAlignmentCenter;
        [self addSubview:_subtitleLabel];
    }
    return self;
}

- (NSString *)title {
    return self.titleLabel.text;
}

- (void)setTitle:(NSString *)title {
    self.titleLabel.text = title;
}

- (NSString *)subtitle {
    return self.subtitleLabel.text;
}

- (void)setSubtitle:(NSString *)subtitle {
    self.subtitleLabel.text = subtitle;
}

- (UIButton *)addToolWithIcon:(UIImage *)icon
                        label:(NSString *)label
                       target:(id)target
                       action:(SEL)action {
    UIButton *button = [[RDSquashButton alloc] initWithFrame:CGRectZero];
    [button setImage:icon forState:UIControlStateNormal];
    button.accessibilityLabel = label;
    button.layer.cornerRadius = kButton / 2;
    button.layer.borderWidth = 1;
    button.tintColor = self.ink;
    button.layer.borderColor = [self.ink colorWithAlphaComponent:0.2].CGColor;
    [button addTarget:target action:action forControlEvents:UIControlEventTouchUpInside];
    [self addSubview:button];
    [self.tools addObject:button];
    [self setNeedsLayout];
    return button;
}

/// A pale fill (a highlight colour) takes a dark icon; a strong one (a theme's accent) takes the
/// paper.
- (void)setTool:(UIButton *)tool activeColor:(UIColor *)color {
    tool.backgroundColor = color ?: [UIColor clearColor];
    if (!color) {
        tool.tintColor = self.ink;
        return;
    }
    CGFloat r, g, b, a;
    [color getRed:&r green:&g blue:&b alpha:&a];
    BOOL pale = 0.299 * r + 0.587 * g + 0.114 * b > 0.6;
    tool.tintColor = pale ? [UIColor colorWithWhite:0.15 alpha:1] : self.paper;
}

- (void)useInk:(UIColor *)ink paper:(UIColor *)paper {
    self.ink = ink;
    self.paper = paper;
    self.backgroundColor = [paper colorWithAlphaComponent:0.95];
    self.layer.borderColor = [ink colorWithAlphaComponent:0.14].CGColor;
    self.titleLabel.textColor = ink;
    self.subtitleLabel.textColor = [ink colorWithAlphaComponent:0.6];
    self.backButton.tintColor = ink;
    [self.backButton setTitleColor:ink forState:UIControlStateNormal];
    self.backButton.layer.borderColor = [ink colorWithAlphaComponent:0.2].CGColor;
    for (UIButton *tool in self.tools) {
        BOOL active = tool.backgroundColor && tool.backgroundColor != [UIColor clearColor] &&
                      CGColorGetAlpha(tool.backgroundColor.CGColor) > 0;
        if (!active)
            tool.tintColor = ink;
        tool.layer.borderColor = [ink colorWithAlphaComponent:0.2].CGColor;
    }
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = self.bounds.size.width, middle = self.bounds.size.height / 2;
    CGFloat right = width - kEdge;
    for (UIButton *tool in [self.tools reverseObjectEnumerator]) {
        tool.frame = CGRectMake(right - kButton, middle - kButton / 2, kButton, kButton);
        right -= kButton + kGap;
    }
    [self.backButton sizeToFit];
    CGFloat backWidth = MAX(96, self.backButton.bounds.size.width);
    self.backButton.frame = CGRectMake(kEdge, middle - kButton / 2, backWidth, kButton);
    CGFloat left = CGRectGetMaxX(self.backButton.frame) + 16, span = right + kGap - 16 - left;
    // Centred on the bar when there is room, else in the space between the buttons.
    CGFloat titleWidth =
        MAX(0, MIN(span, 2 * MIN(width / 2 - left, right + kGap - 16 - width / 2)));
    CGFloat titleX = titleWidth > 0 ? (width - titleWidth) / 2 : left;
    if (titleWidth == 0)
        titleWidth = span;
    self.titleLabel.frame = CGRectMake(titleX, middle - 21, titleWidth, 24);
    self.subtitleLabel.frame = CGRectMake(titleX, middle + 2, titleWidth, 18);
}

- (void)setShown:(BOOL)shown animated:(BOOL)animated {
    if (shown == self.shown)
        return;
    self.shown = shown;
    if (shown)
        self.hidden = NO;
    CGAffineTransform away = CGAffineTransformMakeTranslation(0, -14);
    self.transform = shown ? away : CGAffineTransformIdentity;
    [UIView animateWithDuration:animated ? 0.25 : 0
        delay:0
        options:UIViewAnimationOptionBeginFromCurrentState |
                UIViewAnimationOptionAllowUserInteraction
        animations:^{
            self.alpha = shown ? 1 : 0;
            self.transform = shown ? CGAffineTransformIdentity : away;
        }
        completion:^(BOOL finished) {
            if (!self.shown)
                self.hidden = YES;
        }];
}

@end

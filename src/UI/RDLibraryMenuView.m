#import "RDLibraryMenuView.h"
#import "RDLibraryIcons.h"
#import "RDSquashButton.h"

static const CGFloat kWidth = 290, kRow = 44, kHeading = 34, kPad = 8;

@interface RDLibraryMenuView () <UIGestureRecognizerDelegate>
@property (nonatomic, strong) RDLibraryTheme *theme;
@property (nonatomic, strong) UIView *panel;
@property (nonatomic, strong)
    NSMutableArray *items; // @[title, selected, handler]; heading: @[title]
@property (nonatomic, strong) NSMutableArray *handlers;
@end

@implementation RDLibraryMenuView

- (instancetype)initWithTheme:(RDLibraryTheme *)theme {
    if ((self = [super initWithFrame:CGRectZero])) {
        _theme = theme;
        _items = [NSMutableArray array];
        _handlers = [NSMutableArray array];
        self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        UITapGestureRecognizer *outside =
            [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(dismiss)];
        outside.delegate = self;
        [self addGestureRecognizer:outside];
    }
    return self;
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)recognizer shouldReceiveTouch:(UITouch *)touch {
    return touch.view == self; // only a tap outside the panel closes it
}

- (void)addHeading:(NSString *)text {
    [self.items addObject:@[ text ]];
}

- (void)addItem:(NSString *)title selected:(BOOL)selected handler:(void (^)(void))handler {
    [self.items addObject:@[ title, @(selected), @(self.handlers.count) ]];
    [self.handlers addObject:[handler copy]];
}

- (void)showInView:(UIView *)container below:(CGRect)anchor {
    self.frame = container.bounds;
    [container addSubview:self];

    CGFloat height = 2 * kPad;
    for (NSArray *item in self.items)
        height += item.count == 1 ? kHeading : kRow;
    CGFloat x =
        MIN(MAX(16, CGRectGetMaxX(anchor) - kWidth), container.bounds.size.width - kWidth - 16);
    CGFloat y = MIN(CGRectGetMaxY(anchor) + 8, container.bounds.size.height - height - 16);
    self.panel = [[UIView alloc] initWithFrame:CGRectMake(x, MAX(16, y), kWidth, height)];
    self.panel.backgroundColor = self.theme.card;
    self.panel.layer.cornerRadius = 16;
    self.panel.layer.borderWidth = 1;
    self.panel.layer.borderColor = self.theme.border.CGColor;
    self.panel.layer.shadowColor = [UIColor blackColor].CGColor;
    self.panel.layer.shadowOpacity = self.theme.dark ? 0.5 : 0.18;
    self.panel.layer.shadowRadius = 14;
    self.panel.layer.shadowOffset = CGSizeMake(0, 6);
    [self addSubview:self.panel];

    CGFloat top = kPad;
    for (NSArray *item in self.items) {
        if (item.count == 1) {
            UILabel *label =
                [[UILabel alloc] initWithFrame:CGRectMake(16, top + 8, kWidth - 32, kHeading - 8)];
            label.text = [item[0] uppercaseString];
            label.font = [UIFont boldSystemFontOfSize:12];
            label.textColor = self.theme.secondary;
            [self.panel addSubview:label];
            top += kHeading;
            continue;
        }
        BOOL selected = [item[1] boolValue];
        RDSquashButton *row = [[RDSquashButton alloc] initWithFrame:CGRectZero];
        row.squash = 0.025;
        row.frame = CGRectMake(kPad, top, kWidth - 2 * kPad, kRow);
        row.layer.cornerRadius = 10;
        row.tag = [item[2] integerValue];
        row.backgroundColor =
            selected ? [self.theme.border colorWithAlphaComponent:0.6] : [UIColor clearColor];
        [row addTarget:self
                      action:@selector(rowTapped:)
            forControlEvents:UIControlEventTouchUpInside];
        [row addTarget:self action:@selector(rowDown:) forControlEvents:UIControlEventTouchDown];
        [row addTarget:self
                      action:@selector(rowUp:)
            forControlEvents:UIControlEventTouchUpOutside | UIControlEventTouchCancel |
                             UIControlEventTouchDragExit];
        UILabel *title = [[UILabel alloc] initWithFrame:CGRectMake(12, 0, kWidth - 80, kRow)];
        title.text = item[0];
        title.font = selected ? [UIFont boldSystemFontOfSize:16] : [UIFont systemFontOfSize:16];
        title.textColor = self.theme.text;
        title.userInteractionEnabled = NO;
        [row addSubview:title];
        if (selected) {
            UIImageView *tick = [[UIImageView alloc] initWithImage:[RDLibraryIcons check]];
            tick.tintColor = self.theme.accent;
            tick.frame = CGRectMake(kWidth - 2 * kPad - 36, (kRow - 24) / 2, 24, 24);
            [row addSubview:tick];
        }
        [self.panel addSubview:row];
        top += kRow;
    }

    self.panel.alpha = 0;
    self.panel.transform = CGAffineTransformMakeScale(0.94, 0.94);
    [UIView animateWithDuration:0.28
                          delay:0
         usingSpringWithDamping:0.75
          initialSpringVelocity:0
                        options:0
                     animations:^{
                         self.panel.alpha = 1;
                         self.panel.transform = CGAffineTransformIdentity;
                     }
                     completion:nil];
}

- (void)rowDown:(UIButton *)row {
    row.backgroundColor = [self.theme.border colorWithAlphaComponent:0.9];
}

- (void)rowUp:(UIButton *)row {
    [UIView animateWithDuration:0.15
                     animations:^{
                         row.backgroundColor = [UIColor clearColor];
                     }];
}

- (void)rowTapped:(UIButton *)row {
    void (^handler)(void) = self.handlers[row.tag];
    [self dismiss];
    handler();
}

- (void)dismiss {
    [UIView animateWithDuration:0.15
        animations:^{
            self.alpha = 0;
        }
        completion:^(BOOL finished) {
            [self removeFromSuperview];
        }];
}

@end

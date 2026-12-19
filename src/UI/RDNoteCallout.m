#import "RDNoteCallout.h"
#import "RDSquashButton.h"

static const CGFloat kWidth = 270, kMargin = 12, kArrow = 14;

@interface RDNoteCallout ()
@property (nonatomic, strong) UIView *card;
@property (nonatomic, copy) void (^onEdit)(void);
@end

@implementation RDNoteCallout

+ (RDNoteCallout *)showInView:(UIView *)container
                       anchor:(CGRect)anchor
                        title:(NSString *)title
                         text:(NSString *)text
                        paper:(UIColor *)paper
                          ink:(UIColor *)ink
                       accent:(UIColor *)accent
                       onEdit:(void (^)(void))onEdit {
    RDNoteCallout *callout = [[RDNoteCallout alloc] initWithFrame:container.bounds];
    callout.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    callout.onEdit = onEdit;
    [container addSubview:callout];
    [callout buildWithAnchor:anchor title:title text:text paper:paper ink:ink accent:accent];
    return callout;
}

- (void)buildWithAnchor:(CGRect)anchor
                  title:(NSString *)title
                   text:(NSString *)text
                  paper:(UIColor *)paper
                    ink:(UIColor *)ink
                 accent:(UIColor *)accent {
    [self addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self
                                                                       action:@selector(dismiss)]];
    CGFloat inner = kWidth - 2 * 14;
    UILabel *heading = [[UILabel alloc] initWithFrame:CGRectMake(14, 12, inner, 16)];
    heading.text = title;
    heading.font = [UIFont systemFontOfSize:12];
    heading.textColor = [ink colorWithAlphaComponent:0.6];
    UILabel *body = [[UILabel alloc] init];
    body.numberOfLines = 8;
    body.font = [UIFont fontWithName:@"Georgia" size:15];
    body.textColor = ink;
    body.text = text;
    CGSize fitted = [body sizeThatFits:CGSizeMake(inner, CGFLOAT_MAX)];
    body.frame = CGRectMake(14, 32, inner, MIN(fitted.height, 8 * 20));
    RDSquashButton *edit = [[RDSquashButton alloc] initWithFrame:CGRectZero];
    edit.squash = 0.06;
    [edit setTitle:@"Edit" forState:UIControlStateNormal];
    edit.titleLabel.font = [UIFont boldSystemFontOfSize:15];
    [edit setTitleColor:paper forState:UIControlStateNormal];
    edit.backgroundColor = accent;
    edit.layer.cornerRadius = 16;
    edit.frame = CGRectMake(kWidth - 14 - 72, CGRectGetMaxY(body.frame) + 12, 72, 32);
    [edit addTarget:self action:@selector(editTapped) forControlEvents:UIControlEventTouchUpInside];
    CGFloat height = CGRectGetMaxY(edit.frame) + 12;

    CGSize bounds = self.bounds.size;
    CGFloat x =
        MAX(kMargin, MIN(bounds.width - kWidth - kMargin, CGRectGetMidX(anchor) - kWidth / 2));
    BOOL below = CGRectGetMaxY(anchor) + kArrow + height + kMargin < bounds.height;
    CGFloat y = below ? CGRectGetMaxY(anchor) + kArrow : CGRectGetMinY(anchor) - kArrow - height;
    y = MAX(kMargin, y);
    self.card = [[UIView alloc] initWithFrame:CGRectMake(x, y, kWidth, height)];
    self.card.backgroundColor = paper;
    self.card.layer.cornerRadius = 14;
    self.card.layer.borderWidth = 1;
    self.card.layer.borderColor = [ink colorWithAlphaComponent:0.25].CGColor;
    self.card.layer.shadowColor = [UIColor blackColor].CGColor;
    self.card.layer.shadowOpacity = 0.25;
    self.card.layer.shadowRadius = 10;
    self.card.layer.shadowOffset = CGSizeMake(0, 4);
    // The pointer: a small square turned to a diamond, half hidden behind the card.
    UIView *arrow = [[UIView alloc] initWithFrame:CGRectMake(0, 0, kArrow, kArrow)];
    arrow.backgroundColor = paper;
    arrow.layer.borderWidth = 1;
    arrow.layer.borderColor = self.card.layer.borderColor;
    CGFloat arrowX = MAX(x + 24, MIN(x + kWidth - 24, CGRectGetMidX(anchor)));
    arrow.center = CGPointMake(arrowX, below ? y : y + height);
    arrow.transform = CGAffineTransformMakeRotation(M_PI_4);
    [self addSubview:arrow];
    [self addSubview:self.card];
    for (UIView *view in @[ heading, body, edit ])
        [self.card addSubview:view];

    self.card.alpha = 0;
    arrow.alpha = 0;
    self.card.transform = CGAffineTransformMakeScale(0.92, 0.92);
    [UIView animateWithDuration:0.25
                          delay:0
         usingSpringWithDamping:0.7
          initialSpringVelocity:0
                        options:0
                     animations:^{
                         self.card.alpha = 1;
                         arrow.alpha = 1;
                         self.card.transform = CGAffineTransformIdentity;
                     }
                     completion:nil];
}

- (void)editTapped {
    void (^edit)(void) = self.onEdit;
    [self dismiss];
    if (edit)
        edit();
}

- (void)dismiss {
    self.userInteractionEnabled = NO;
    [UIView animateWithDuration:0.15
        animations:^{
            self.alpha = 0;
        }
        completion:^(BOOL finished) {
            [self removeFromSuperview];
        }];
}

@end

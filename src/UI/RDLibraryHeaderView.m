#import "RDLibraryHeaderView.h"
#import "RDLibraryIcons.h"
#import "RDProgressRingView.h"
#import "RDSquashButton.h"

static const CGFloat kMargin = 40, kButton = 44, kCardHeight = 220;

@interface RDLibraryHeaderView ()
@property (nonatomic, strong) RDLibraryTheme *theme;
@property (nonatomic, strong) UILabel *greetingLabel;
@property (nonatomic, strong) UIView *filterDot;
@property (nonatomic, strong) UILabel *titleLabel, *authorLabel, *placeLabel;
@property (nonatomic, strong) RDProgressRingView *ring;
@property (nonatomic, strong) UILabel *headingLabel, *countLabel;
@end

@implementation RDLibraryHeaderView

static UIButton *IconButton(UIView *parent, UIImage *icon) {
    UIButton *button = [[RDSquashButton alloc] initWithFrame:CGRectZero];
    [button setImage:icon forState:UIControlStateNormal];
    button.layer.cornerRadius = 12;
    [parent addSubview:button];
    return button;
}

static UILabel *Label(UIView *parent, UIFont *font) {
    UILabel *label = [[UILabel alloc] init];
    label.font = font;
    label.userInteractionEnabled = NO;
    [parent addSubview:label];
    return label;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        _greetingLabel = Label(self, [UIFont fontWithName:@"Georgia-Bold" size:32]);
        _searchField = [[UITextField alloc] init];
        _searchField.font = [UIFont systemFontOfSize:16];
        _searchField.layer.cornerRadius = 22;
        _searchField.clearButtonMode = UITextFieldViewModeWhileEditing;
        _searchField.returnKeyType = UIReturnKeySearch;
        _searchField.autocorrectionType = UITextAutocorrectionTypeNo;
        _searchField.autocapitalizationType = UITextAutocapitalizationTypeNone;
        UIImageView *magnifier = [[UIImageView alloc] initWithImage:[RDLibraryIcons search]];
        magnifier.contentMode = UIViewContentModeCenter;
        magnifier.frame = CGRectMake(0, 0, 44, 44);
        _searchField.leftView = magnifier;
        _searchField.leftViewMode = UITextFieldViewModeAlways;
        [self addSubview:_searchField];

        _viewModeButton = IconButton(self, [RDLibraryIcons list]);
        _filterButton = IconButton(self, [RDLibraryIcons filter]);
        _themeButton = IconButton(self, nil);
        for (UIButton *round in @[ _viewModeButton, _filterButton, _themeButton ]) {
            round.layer.cornerRadius = kButton / 2;
            round.layer.borderWidth = 1;
        }
        _filterDot = [[UIView alloc] initWithFrame:CGRectMake(kButton - 14, 4, 9, 9)];
        _filterDot.layer.cornerRadius = 4.5;
        _filterDot.userInteractionEnabled = NO;
        [_filterButton addSubview:_filterDot];

        _featuredCard = [[UIControl alloc] init];
        _featuredCard.layer.cornerRadius = 16;
        _featuredCard.hidden = YES;
        [self addSubview:_featuredCard];
        _featuredCoverView = [[UIImageView alloc] init];
        _featuredCoverView.userInteractionEnabled = NO;
        [_featuredCard addSubview:_featuredCoverView];
        _titleLabel = Label(_featuredCard, [UIFont fontWithName:@"Georgia-Bold" size:28]);
        _titleLabel.numberOfLines = 2;
        _authorLabel = Label(_featuredCard, [UIFont systemFontOfSize:16]);
        _placeLabel = Label(_featuredCard, [UIFont systemFontOfSize:15]);
        _continueButton = [[RDSquashButton alloc] initWithFrame:CGRectZero];
        ((RDSquashButton *)_continueButton).squash = 0.06;
        _continueButton.titleLabel.font = [UIFont boldSystemFontOfSize:16];
        [_continueButton setTitle:@"Continue reading" forState:UIControlStateNormal];
        _continueButton.layer.cornerRadius = kButton / 2;
        [_featuredCard addSubview:_continueButton];
        _ring = [[RDProgressRingView alloc] init];
        _ring.userInteractionEnabled = NO;
        [_featuredCard addSubview:_ring];

        _headingLabel = Label(self, [UIFont fontWithName:@"Georgia-Bold" size:26]);
        _headingLabel.text = @"Your books";
        _countLabel = Label(self, [UIFont systemFontOfSize:15]);
    }
    return self;
}

- (void)setGreeting:(NSString *)greeting {
    _greeting = [greeting copy];
    self.greetingLabel.text = greeting;
}

- (void)setCountText:(NSString *)text {
    _countText = [text copy];
    self.countLabel.text = text;
}

- (void)setListMode:(BOOL)listMode {
    _listMode = listMode;
    [self.viewModeButton setImage:listMode ? [RDLibraryIcons grid] : [RDLibraryIcons list]
                         forState:UIControlStateNormal];
}

- (void)setCustomised:(BOOL)customised {
    _customised = customised;
    self.filterDot.hidden = !customised;
}

- (void)setFeaturedBook:(RDBook *)book {
    _featuredBook = book;
    self.featuredCard.hidden = book == nil;
    self.titleLabel.text = book.title;
    self.authorLabel.text = book.author.length ? [@"by " stringByAppendingString:book.author] : nil;
    self.placeLabel.text = book.place;
    self.ring.progress = book.progress;
    [self setNeedsLayout];
}

// ---- colours ----

- (void)applyTheme:(RDLibraryTheme *)theme {
    self.theme = theme;
    self.backgroundColor = theme.background;
    self.greetingLabel.textColor = theme.text;
    self.headingLabel.textColor = theme.text;
    self.countLabel.textColor = theme.secondary;
    self.searchField.backgroundColor = theme.card;
    self.searchField.textColor = theme.text;
    self.searchField.tintColor = theme.accent;
    self.searchField.keyboardAppearance =
        theme.dark ? UIKeyboardAppearanceDark : UIKeyboardAppearanceLight;
    self.searchField.attributedPlaceholder = [[NSAttributedString alloc]
        initWithString:@"Search your library…"
            attributes:@{NSForegroundColorAttributeName : theme.secondary}];
    self.searchField.leftView.tintColor = theme.secondary;
    for (UIButton *round in @[ self.viewModeButton, self.filterButton, self.themeButton ]) {
        round.layer.borderColor = theme.border.CGColor;
        round.tintColor = theme.text;
    }
    self.filterDot.backgroundColor = theme.accent;
    // The icon shows where a tap goes: the sun in the dark theme, the moon in the light one.
    [self.themeButton setImage:theme.dark ? [RDLibraryIcons sun] : [RDLibraryIcons moon]
                      forState:UIControlStateNormal];
    self.featuredCard.backgroundColor = theme.card;
    self.titleLabel.textColor = theme.text;
    self.authorLabel.textColor = theme.secondary;
    self.placeLabel.textColor = theme.secondary;
    self.featuredCoverView.layer.borderColor = theme.border.CGColor;
    self.continueButton.backgroundColor = theme.accent;
    [self.continueButton setTitleColor:theme.onAccent forState:UIControlStateNormal];
    self.ring.trackColor = theme.border;
    self.ring.fillColor = theme.accent;
    self.ring.textColor = theme.text;
}

/// The sun and moon swap places: the old icon turns away and shrinks, the new one turns in from the
/// other side with a spring. Call after the theme (and so the button's image) has changed.
- (void)animateThemeIconFrom:(UIImage *)old {
    UIButton *button = self.themeButton;
    [button layoutIfNeeded];
    UIImageView *now = button.imageView;
    UIImageView *ghost = [[UIImageView alloc] initWithImage:old];
    ghost.frame = now.frame;
    [button addSubview:ghost];
    now.alpha = 0;
    now.transform = CGAffineTransformConcat(CGAffineTransformMakeScale(0.3, 0.3),
                                            CGAffineTransformMakeRotation(-M_PI_2));
    [UIView animateWithDuration:0.3
        delay:0
        options:UIViewAnimationOptionCurveEaseIn
        animations:^{
            ghost.alpha = 0;
            ghost.transform = CGAffineTransformConcat(CGAffineTransformMakeScale(0.3, 0.3),
                                                      CGAffineTransformMakeRotation(M_PI_2));
        }
        completion:^(BOOL finished) {
            [ghost removeFromSuperview];
        }];
    [UIView animateWithDuration:0.55
                          delay:0.15
         usingSpringWithDamping:0.55
          initialSpringVelocity:0
                        options:0
                     animations:^{
                         now.alpha = 1;
                         now.transform = CGAffineTransformIdentity;
                     }
                     completion:nil];
}

// ---- layout ----

- (CGFloat)layoutForWidth:(CGFloat)width {
    CGFloat y = 24, right = width - kMargin;
    self.themeButton.frame = CGRectMake(right - kButton, y + 4, kButton, kButton);
    self.filterButton.frame =
        CGRectMake(CGRectGetMinX(self.themeButton.frame) - 8 - kButton, y + 4, kButton, kButton);
    self.viewModeButton.frame =
        CGRectMake(CGRectGetMinX(self.filterButton.frame) - 8 - kButton, y + 4, kButton, kButton);
    CGSize greeting = [self.greetingLabel sizeThatFits:CGSizeMake(width, 60)];
    self.greetingLabel.frame =
        CGRectMake(kMargin, y + (52 - greeting.height) / 2, greeting.width, greeting.height);
    CGFloat searchX = CGRectGetMaxX(self.greetingLabel.frame) + 24;
    CGFloat searchWidth = CGRectGetMinX(self.viewModeButton.frame) - 16 - searchX;
    if (searchWidth >= 240) {
        self.searchField.frame = CGRectMake(searchX, y + 4, searchWidth, kButton);
        y += 52;
    } else { // not enough room beside the greeting: the search gets a line of its own
        y += 52 + 8;
        self.searchField.frame = CGRectMake(kMargin, y, width - 2 * kMargin, kButton);
        y += kButton;
    }
    y += 20;

    if (self.featuredBook) {
        CGFloat cardWidth = width - 2 * kMargin;
        self.featuredCard.frame = CGRectMake(kMargin, y, cardWidth, kCardHeight);
        self.featuredCoverView.frame = CGRectMake(16, 12, 130, 195);
        CGFloat ringX = cardWidth - 16 - 116, textX = 170, textWidth = ringX - 16 - textX;
        self.ring.frame = CGRectMake(ringX, (kCardHeight - 116) / 2, 116, 116);
        CGFloat titleHeight = [self.titleLabel sizeThatFits:CGSizeMake(textWidth, 80)].height;
        self.titleLabel.frame = CGRectMake(textX, 18, textWidth, MIN(titleHeight, 70));
        CGFloat next = CGRectGetMaxY(self.titleLabel.frame) + 4;
        self.authorLabel.frame = CGRectMake(textX, next, textWidth, 22);
        self.placeLabel.frame = CGRectMake(textX, next + 24, textWidth, 20);
        self.continueButton.frame = CGRectMake(textX, kCardHeight - 12 - kButton, 190, kButton);
        y += kCardHeight + 24;
    }
    CGSize heading = [self.headingLabel sizeThatFits:CGSizeMake(width, 40)];
    self.headingLabel.frame = CGRectMake(kMargin, y, heading.width, 32);
    CGSize count = [self.countLabel sizeThatFits:CGSizeMake(width, 30)];
    self.countLabel.frame =
        CGRectMake(CGRectGetMaxX(self.headingLabel.frame) + 12, y + 8, count.width, count.height);
    y += 48;
    self.frame = CGRectMake(self.frame.origin.x, self.frame.origin.y, width, y);
    return y;
}

@end

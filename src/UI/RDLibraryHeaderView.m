#import "RDLibraryHeaderView.h"
#import "RDLibraryIcons.h"
#import "RDProgressRingView.h"
#import "RDScreen.h"
#import "RDSquashButton.h"

static const CGFloat kMargin = 40, kButton = 44, kCardHeight = 170;

@interface RDLibraryHeaderView ()
@property (nonatomic, strong) RDLibraryTheme *theme;
@property (nonatomic, strong) UILabel *greetingLabel;
@property (nonatomic, strong) UIView *filterDot;
@property (nonatomic, strong) UILabel *titleLabel, *authorLabel, *placeLabel;
@property (nonatomic, strong) NSArray<UILabel *> *statLabels;
@property (nonatomic, strong) UIImageView *coverMask;
@property (nonatomic, strong) UILabel *quoteLabel;
@property (nonatomic, strong) UIView *quoteBar;
@property (nonatomic, strong) RDProgressRingView *ring;
@property (nonatomic, strong) UILabel *headingLabel, *countLabel;
@end

@implementation RDLibraryHeaderView

/// A phone's newer iOS sizes the field's left view to its picture, whatever frame it is given, so
/// the space clear of the round end has to be part of the picture.
static UIImage *SearchIcon(void) {
    UIImage *icon = [RDLibraryIcons search];
    if (!RDCompact())
        return icon;
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(icon.size.width + 22, icon.size.height), NO,
                                           0);
    [icon drawAtPoint:CGPointMake(16, 0)];
    UIImage *padded = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return [padded imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
}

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
        _greetingLabel = Label(self, [UIFont fontWithName:@"Georgia-Bold"
                                                     size:RDCompact() ? 26 : 32]);
        _greetingLabel.adjustsFontSizeToFitWidth = YES; // never into the buttons
        _searchField = [[UITextField alloc] init];
        _searchField.font = [UIFont systemFontOfSize:16];
        _searchField.layer.cornerRadius = 22;
        _searchField.clearButtonMode = UITextFieldViewModeWhileEditing;
        _searchField.returnKeyType = UIReturnKeySearch;
        _searchField.autocorrectionType = UITextAutocorrectionTypeNo;
        _searchField.autocapitalizationType = UITextAutocapitalizationTypeNone;
        UIImageView *magnifier = [[UIImageView alloc] initWithImage:SearchIcon()];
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
        _coverMask = [[UIImageView alloc] initWithImage:[RDLibraryIcons cornerMaskWithRadius:10]];
        _coverMask.autoresizingMask =
            UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [_featuredCoverView addSubview:_coverMask];
        _titleLabel = Label(_featuredCard, [UIFont fontWithName:@"Georgia-Bold" size:24]);
        _titleLabel.numberOfLines = 2;
        _authorLabel = Label(_featuredCard, [UIFont systemFontOfSize:15]);
        _placeLabel = Label(_featuredCard, [UIFont systemFontOfSize:14]);
        NSMutableArray *stats = [NSMutableArray array];
        for (int i = 0; i < 4; i++) {
            UILabel *line = Label(_featuredCard, [UIFont systemFontOfSize:14]);
            line.adjustsFontSizeToFitWidth = YES;
            line.minimumScaleFactor = 0.8;
            [stats addObject:line];
        }
        _statLabels = stats;
        _quoteBar = [[UIView alloc] init];
        _quoteBar.layer.cornerRadius = 1.5;
        [_featuredCard addSubview:_quoteBar];
        _quoteLabel = Label(_featuredCard, [UIFont fontWithName:@"Georgia-Italic" size:14]);
        _quoteLabel.numberOfLines = 3;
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

- (void)setFeaturedLines:(NSArray<NSString *> *)lines quote:(NSString *)quote {
    for (NSUInteger i = 0; i < self.statLabels.count; i++)
        self.statLabels[i].text = i < lines.count ? lines[i] : nil;
    self.quoteLabel.text = quote;
    [self setNeedsLayout];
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
    for (UILabel *line in self.statLabels)
        line.textColor = theme.secondary;
    self.statLabels.firstObject.textColor = theme.text;
    self.quoteLabel.textColor = theme.secondary;
    self.quoteBar.backgroundColor = theme.accent;
    self.featuredCoverView.layer.borderColor = theme.border.CGColor;
    self.coverMask.tintColor = theme.card;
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
    CGFloat margin = RDCompact() ? 24 : kMargin;
    BOOL narrow = width < 600; // the card has no room for the facts, and a small ring
    CGFloat y = RDCompact() ? 12 : 24, right = width - margin;
    self.themeButton.frame = CGRectMake(right - kButton, y + 4, kButton, kButton);
    self.filterButton.frame =
        CGRectMake(CGRectGetMinX(self.themeButton.frame) - 8 - kButton, y + 4, kButton, kButton);
    self.viewModeButton.frame =
        CGRectMake(CGRectGetMinX(self.filterButton.frame) - 8 - kButton, y + 4, kButton, kButton);
    CGSize greeting = [self.greetingLabel sizeThatFits:CGSizeMake(width, 60)];
    self.greetingLabel.frame =
        CGRectMake(margin, y + (52 - greeting.height) / 2,
                   MIN(greeting.width, CGRectGetMinX(self.viewModeButton.frame) - 12 - margin),
                   greeting.height);
    CGFloat searchX = CGRectGetMaxX(self.greetingLabel.frame) + 24;
    CGFloat searchWidth = CGRectGetMinX(self.viewModeButton.frame) - 16 - searchX;
    if (searchWidth >= 240) {
        self.searchField.frame = CGRectMake(searchX, y + 4, searchWidth, kButton);
        y += 52;
    } else { // not enough room beside the greeting: the search gets a line of its own
        y += 52 + 8;
        self.searchField.frame = CGRectMake(margin, y, width - 2 * margin, kButton);
        y += kButton;
    }
    y += 20;

    if (self.featuredBook) {
        CGFloat cardWidth = width - 2 * margin;
        self.featuredCard.frame = CGRectMake(margin, y, cardWidth, kCardHeight);
        self.featuredCoverView.frame = CGRectMake(10, 10, 100, 150);
        self.coverMask.frame = self.featuredCoverView.bounds;
        CGFloat ring = narrow ? 52 : 96, ringX = cardWidth - (narrow ? 10 : 16) - ring, textX = 134;
        CGFloat textWidth = narrow ? cardWidth - textX - 12 : 250;
        self.ring.frame = CGRectMake(
            ringX, narrow ? kCardHeight - 10 - ring : (kCardHeight - ring) / 2, ring, ring);
        CGFloat titleHeight = [self.titleLabel sizeThatFits:CGSizeMake(textWidth, 70)].height;
        self.titleLabel.frame = CGRectMake(textX, 14, textWidth, MIN(titleHeight, 58));
        CGFloat next = CGRectGetMaxY(self.titleLabel.frame) + 2;
        self.authorLabel.frame = CGRectMake(textX, next, textWidth, 20);
        self.placeLabel.frame = CGRectMake(textX, next + 20, textWidth, 18);
        self.continueButton.frame = CGRectMake(textX, kCardHeight - 10 - kButton,
                                               narrow ? MIN(170, ringX - 8 - textX) : 170, kButton);
        // The facts sit between the title and the ring, if there is room for them.
        CGFloat statsX = textX + textWidth + 24, statsWidth = ringX - 20 - statsX;
        BOOL room = !narrow && statsWidth >= 130;
        CGFloat lineY = 16;
        for (UILabel *line in self.statLabels) {
            line.hidden = !room || !line.text.length;
            line.frame = CGRectMake(statsX, lineY, statsWidth, 20);
            lineY += line.hidden ? 0 : 22;
        }
        BOOL quote = !narrow && statsWidth >= 220 && self.quoteLabel.text.length;
        self.quoteLabel.hidden = self.quoteBar.hidden = !quote;
        CGFloat quoteTop = MAX(lineY + 6, 104);
        self.quoteBar.frame = CGRectMake(statsX, quoteTop, 3, kCardHeight - 12 - quoteTop);
        self.quoteLabel.frame =
            CGRectMake(statsX + 12, quoteTop, statsWidth - 12, kCardHeight - 12 - quoteTop);
        y += kCardHeight + 24;
    }
    CGSize heading = [self.headingLabel sizeThatFits:CGSizeMake(width, 40)];
    self.headingLabel.frame = CGRectMake(margin, y, heading.width, 32);
    CGSize count = [self.countLabel sizeThatFits:CGSizeMake(width, 30)];
    self.countLabel.frame =
        CGRectMake(CGRectGetMaxX(self.headingLabel.frame) + 12, y + 8, count.width, count.height);
    y += 48;
    self.frame = CGRectMake(self.frame.origin.x, self.frame.origin.y, width, y);
    return y;
}

@end

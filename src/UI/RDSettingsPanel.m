#import "RDSettingsPanel.h"
#import "RDLibraryTheme.h"
#import "RDSquashButton.h"

static const CGFloat kWidth = 360, kPad = 20;

static NSArray *SpacingValues(void) {
    return @[ @1.2, @1.4, @1.6, @1.8, @2.0 ];
}
static NSArray *MarginValues(void) {
    return @[ @16, @48, @96 ];
}

/// The index of the value in `values` nearest `value`.
static NSInteger NearestIndex(NSArray<NSNumber *> *values, double value) {
    NSInteger best = 0;
    for (NSInteger i = 1; i < (NSInteger)values.count; i++)
        if (fabs(values[i].doubleValue - value) < fabs(values[best].doubleValue - value))
            best = i;
    return best;
}

@interface RDSettingsPanel ()
@property (nonatomic, strong) RDReaderSettings *settings;
@property (nonatomic) BOOL fixedLayout;
@property (nonatomic, copy) void (^onChange)(RDReaderSettings *);
@property (nonatomic, copy) void (^onClose)(void);
@property (nonatomic, strong) UIView *card;
@property (nonatomic, strong) UIScrollView *scroll;
@property (nonatomic) CGRect anchor;
@property (nonatomic) BOOL closed;
@end

@implementation RDSettingsPanel

+ (RDSettingsPanel *)showInView:(UIView *)container
                         anchor:(CGRect)anchor
                       settings:(RDReaderSettings *)settings
                    fixedLayout:(BOOL)fixedLayout
                       onChange:(void (^)(RDReaderSettings *))onChange
                        onClose:(void (^)(void))onClose {
    RDSettingsPanel *panel = [[RDSettingsPanel alloc] initWithFrame:container.bounds];
    panel.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    panel.settings = settings;
    panel.fixedLayout = fixedLayout;
    panel.onChange = onChange;
    panel.onClose = onClose;
    panel.anchor = anchor;
    [container addSubview:panel];
    [panel addGestureRecognizer:[[UITapGestureRecognizer alloc]
                                    initWithTarget:panel
                                            action:@selector(tappedOutside:)]];
    [panel build];
    panel.card.alpha = 0;
    panel.card.transform = CGAffineTransformMakeScale(0.96, 0.96);
    [UIView animateWithDuration:0.25
                          delay:0
         usingSpringWithDamping:0.8
          initialSpringVelocity:0
                        options:0
                     animations:^{
                         panel.card.alpha = 1;
                         panel.card.transform = CGAffineTransformIdentity;
                     }
                     completion:nil];
    return panel;
}

- (void)tappedOutside:(UITapGestureRecognizer *)tap {
    if (!CGRectContainsPoint(self.card.frame, [tap locationInView:self]))
        [self dismiss];
}

- (void)dismiss {
    if (self.closed)
        return;
    self.closed = YES;
    if (self.onClose)
        self.onClose();
    self.userInteractionEnabled = NO;
    [UIView animateWithDuration:0.15
        animations:^{
            self.alpha = 0;
        }
        completion:^(BOOL finished) {
            [self removeFromSuperview];
        }];
}

// ---- colours ----

- (UIColor *)ink {
    return [RDLibraryTheme colorFromHex:self.settings.theme.inkRGB];
}
- (UIColor *)paper {
    return [RDLibraryTheme colorFromHex:self.settings.theme.paperRGB];
}
- (UIColor *)faint {
    return [[self ink] colorWithAlphaComponent:0.55];
}
- (UIColor *)accent {
    return [RDLibraryTheme colorFromHex:self.settings.themeIndex >= 3 ? 0xFFB830 : 0xFF9B2F];
}
- (UIColor *)onAccent {
    return [UIColor colorWithWhite:0.15 alpha:1];
}

// ---- building ----

static UILabel *Label(NSString *text, UIFont *font, UIColor *colour, CGRect frame) {
    UILabel *label = [[UILabel alloc] initWithFrame:frame];
    label.text = text;
    label.font = font;
    label.textColor = colour;
    return label;
}

- (void)heading:(NSString *)text y:(CGFloat *)y in:(UIView *)content {
    [content addSubview:Label([text uppercaseString], [UIFont boldSystemFontOfSize:12],
                              [self faint], CGRectMake(kPad, *y, kWidth - 2 * kPad, 16))];
    *y += 24;
}

/// A row of equal pills, one filled: returns the container, whose buttons call `action` with their
/// tag as the index.
- (UIView *)segments:(NSArray<NSString *> *)titles
            selected:(NSInteger)selected
              action:(SEL)action
                   y:(CGFloat)y {
    UIView *row = [[UIView alloc] initWithFrame:CGRectMake(kPad, y, kWidth - 2 * kPad, 38)];
    row.layer.cornerRadius = 19;
    row.layer.borderWidth = 1;
    row.layer.borderColor = [[self ink] colorWithAlphaComponent:0.2].CGColor;
    CGFloat width = row.bounds.size.width / titles.count;
    for (NSUInteger i = 0; i < titles.count; i++) {
        UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
        button.frame = CGRectMake(i * width + 3, 3, width - 6, 32);
        button.layer.cornerRadius = 16;
        button.tag = (NSInteger)i;
        BOOL on = (NSInteger)i == selected;
        button.backgroundColor = on ? [self accent] : [UIColor clearColor];
        [button setTitle:titles[i] forState:UIControlStateNormal];
        [button setTitleColor:on ? [self onAccent] : [self ink] forState:UIControlStateNormal];
        button.titleLabel.font =
            [UIFont systemFontOfSize:14 weight:on ? UIFontWeightSemibold : UIFontWeightRegular];
        [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
        [row addSubview:button];
    }
    return row;
}

/// (Re)builds everything for the current settings: the card's colours, its rows.
- (void)build {
    CGPoint kept = self.scroll.contentOffset;
    [self.card removeFromSuperview];
    RDReaderSettings *s = self.settings;
    self.card = [[UIView alloc] init];
    self.card.backgroundColor = [self paper];
    self.card.layer.cornerRadius = 20;
    self.card.layer.borderWidth = 1;
    self.card.layer.borderColor = [[self ink] colorWithAlphaComponent:0.18].CGColor;
    self.card.layer.shadowColor = [UIColor blackColor].CGColor;
    self.card.layer.shadowOpacity = 0.25;
    self.card.layer.shadowRadius = 16;
    self.card.layer.shadowOffset = CGSizeMake(0, 6);
    UIView *content = [[UIView alloc] init];
    CGFloat y = 18;

    // Theme: six round swatches, each the theme's paper with an Aa in its ink.
    [self heading:@"Theme" y:&y in:content];
    NSArray *themes = [RDReaderSettings themes];
    CGFloat cell = (kWidth - 2 * kPad) / themes.count;
    for (NSUInteger i = 0; i < themes.count; i++) {
        RDReaderTheme *theme = themes[i];
        UIButton *swatch = [UIButton buttonWithType:UIButtonTypeCustom];
        swatch.frame = CGRectMake(kPad + i * cell + (cell - 40) / 2, y, 40, 40);
        swatch.layer.cornerRadius = 20;
        swatch.backgroundColor = [RDLibraryTheme colorFromHex:theme.paperRGB];
        swatch.layer.borderWidth = i == s.themeIndex ? 3 : 1;
        swatch.layer.borderColor = i == s.themeIndex
                                       ? [self accent].CGColor
                                       : [[self ink] colorWithAlphaComponent:0.25].CGColor;
        [swatch setTitle:@"Aa" forState:UIControlStateNormal];
        [swatch setTitleColor:[RDLibraryTheme colorFromHex:theme.inkRGB]
                     forState:UIControlStateNormal];
        swatch.titleLabel.font = [UIFont fontWithName:@"Georgia-Bold" size:15];
        swatch.tag = (NSInteger)i;
        swatch.accessibilityLabel = theme.name;
        [swatch addTarget:self
                      action:@selector(themePicked:)
            forControlEvents:UIControlEventTouchUpInside];
        [content addSubview:swatch];
        [content addSubview:Label(theme.name, [UIFont systemFontOfSize:11], [self faint],
                                  CGRectMake(kPad + i * cell, y + 44, cell, 14))];
        ((UILabel *)content.subviews.lastObject).textAlignment = NSTextAlignmentCenter;
    }
    y += 70;

    if (!self.fixedLayout) {
        [self heading:@"Text size" y:&y in:content];
        for (NSInteger side = 0; side < 2; side++) {
            RDSquashButton *step = [[RDSquashButton alloc] initWithFrame:CGRectZero];
            step.frame = CGRectMake(side ? kWidth - kPad - 44 : kPad, y, 44, 44);
            step.layer.cornerRadius = 22;
            step.layer.borderWidth = 1;
            step.layer.borderColor = [[self ink] colorWithAlphaComponent:0.25].CGColor;
            [step setTitle:side ? @"+" : @"−" forState:UIControlStateNormal];
            [step setTitleColor:[self ink] forState:UIControlStateNormal];
            step.titleLabel.font = [UIFont systemFontOfSize:24 weight:UIFontWeightLight];
            step.tag = side ? 1 : -1;
            [step addTarget:self
                          action:@selector(sizeStepped:)
                forControlEvents:UIControlEventTouchUpInside];
            [content addSubview:step];
        }
        UILabel *size = Label([NSString stringWithFormat:@"%.0f pt", s.fontSize],
                              [UIFont fontWithName:@"Georgia-Bold" size:20], [self ink],
                              CGRectMake(kPad + 44, y, kWidth - 2 * kPad - 88, 44));
        size.textAlignment = NSTextAlignmentCenter;
        [content addSubview:size];
        y += 58;

        [self heading:@"Line spacing" y:&y in:content];
        [content addSubview:[self segments:@[ @"1.2", @"1.4", @"1.6", @"1.8", @"2.0" ]
                                  selected:NearestIndex(SpacingValues(), s.lineSpacing)
                                    action:@selector(spacingPicked:)
                                         y:y]];
        y += 52;

        [self heading:@"Margins" y:&y in:content];
        [content addSubview:[self segments:@[ @"Narrow", @"Medium", @"Wide" ]
                                  selected:NearestIndex(MarginValues(), s.margin)
                                    action:@selector(marginPicked:)
                                         y:y]];
        y += 52;
    }

    [self heading:@"Brightness" y:&y in:content];
    UISlider *slider =
        [[UISlider alloc] initWithFrame:CGRectMake(kPad + 30, y + 4, kWidth - 2 * kPad - 60, 30)];
    slider.value = s.brightness >= 0 ? s.brightness : [UIScreen mainScreen].brightness;
    slider.minimumTrackTintColor = [self accent];
    slider.maximumTrackTintColor = [[self ink] colorWithAlphaComponent:0.2];
    [slider addTarget:self
                  action:@selector(brightnessChanged:)
        forControlEvents:UIControlEventValueChanged];
    [content addSubview:slider];
    UILabel *dim =
        Label(@"☼", [UIFont systemFontOfSize:15], [self faint], CGRectMake(kPad, y + 6, 24, 26));
    UILabel *bright = Label(@"☀︎", [UIFont systemFontOfSize:24], [self faint],
                            CGRectMake(kWidth - kPad - 28, y + 3, 28, 30));
    [content addSubview:dim];
    [content addSubview:bright];
    y += 52;

    [self heading:@"Page turn" y:&y in:content];
    [content addSubview:[self segments:@[ @"Curl", @"Slide", @"Scroll" ]
                              selected:(NSInteger)s.pageTurn
                                action:@selector(turnPicked:)
                                     y:y]];
    y += 52;

    if (!self.fixedLayout) {
        [self heading:@"Font" y:&y in:content];
        NSArray *fonts = [RDReaderSettings fonts];
        for (NSUInteger i = 0; i < fonts.count; i++) {
            RDReaderFont *font = fonts[i];
            UIButton *row = [UIButton buttonWithType:UIButtonTypeCustom];
            row.frame = CGRectMake(kPad - 8, y, kWidth - 2 * kPad + 16, 38);
            row.layer.cornerRadius = 10;
            row.backgroundColor =
                i == s.fontIndex ? [[self ink] colorWithAlphaComponent:0.08] : [UIColor clearColor];
            row.tag = (NSInteger)i;
            [row addTarget:self
                          action:@selector(fontPicked:)
                forControlEvents:UIControlEventTouchUpInside];
            // Each name in its own typeface ("Original" is shown in Georgia, which is what it
            // uses).
            UIFontDescriptor *descriptor = [UIFontDescriptor fontDescriptorWithFontAttributes:@{
                UIFontDescriptorFamilyAttribute : i ? font.name : @"Georgia"
            }];
            UILabel *name = Label(font.name, [UIFont fontWithDescriptor:descriptor size:17],
                                  [self ink], CGRectMake(8, 0, row.bounds.size.width - 50, 38));
            name.userInteractionEnabled = NO;
            [row addSubview:name];
            if (i == s.fontIndex) {
                UILabel *tick = Label(@"✓", [UIFont boldSystemFontOfSize:18], [self accent],
                                      CGRectMake(row.bounds.size.width - 34, 0, 26, 38));
                tick.userInteractionEnabled = NO;
                [row addSubview:tick];
            }
            [content addSubview:row];
            y += 40;
        }
        y += 6;
    }
    y += 6;

    // The card is as tall as its rows, or as the screen leaves room for, and scrolls if that is
    // less.
    CGSize container = self.bounds.size;
    CGFloat top = MIN(CGRectGetMaxY(self.anchor) + 10, container.height - 200);
    CGFloat height = MIN(y, container.height - top - 16);
    CGFloat x =
        MAX(12, MIN(container.width - kWidth - 12, CGRectGetMidX(self.anchor) - kWidth / 2));
    self.card.frame = CGRectMake(x, top, kWidth, height);
    self.scroll = [[UIScrollView alloc] initWithFrame:self.card.bounds];
    self.scroll.layer.cornerRadius = 20;
    self.scroll.clipsToBounds = YES;
    content.frame = CGRectMake(0, 0, kWidth, y);
    [self.scroll addSubview:content];
    self.scroll.contentSize = content.frame.size;
    self.scroll.contentOffset = kept;
    self.scroll.showsVerticalScrollIndicator = NO;
    self.scroll.delaysContentTouches = NO;
    [self.card addSubview:self.scroll];
    [self addSubview:self.card];
}

// ---- changes ----

/// A copy of the settings with one thing changed, reported at once; then the card is built again.
- (void)change:(void (^)(RDReaderSettings *next))change rebuild:(BOOL)rebuild {
    RDReaderSettings *next =
        [RDReaderSettings settingsFromDictionary:self.settings.dictionaryRepresentation];
    change(next);
    self.settings = next;
    self.onChange(next);
    if (rebuild)
        [self build];
}

- (void)themePicked:(UIButton *)swatch {
    [self
         change:^(RDReaderSettings *next) {
             [next setThemeIndex:(NSUInteger)swatch.tag
                       fontIndex:next.fontIndex
                        fontSize:next.fontSize
                     lineSpacing:next.lineSpacing
                          margin:next.margin
                           paged:next.paged
                      brightness:next.brightness];
         }
        rebuild:YES];
}

- (void)sizeStepped:(UIButton *)step {
    [self
         change:^(RDReaderSettings *next) {
             [next setThemeIndex:next.themeIndex
                       fontIndex:next.fontIndex
                        fontSize:[RDReaderSettings fontSizeAfter:next.fontSize step:step.tag]
                     lineSpacing:next.lineSpacing
                          margin:next.margin
                           paged:next.paged
                      brightness:next.brightness];
         }
        rebuild:YES];
}

- (void)spacingPicked:(UIButton *)button {
    [self
         change:^(RDReaderSettings *next) {
             [next setThemeIndex:next.themeIndex
                       fontIndex:next.fontIndex
                        fontSize:next.fontSize
                     lineSpacing:[SpacingValues()[button.tag] doubleValue]
                          margin:next.margin
                           paged:next.paged
                      brightness:next.brightness];
         }
        rebuild:YES];
}

- (void)marginPicked:(UIButton *)button {
    [self
         change:^(RDReaderSettings *next) {
             [next setThemeIndex:next.themeIndex
                       fontIndex:next.fontIndex
                        fontSize:next.fontSize
                     lineSpacing:next.lineSpacing
                          margin:[MarginValues()[button.tag] doubleValue]
                           paged:next.paged
                      brightness:next.brightness];
         }
        rebuild:YES];
}

- (void)fontPicked:(UIButton *)row {
    [self
         change:^(RDReaderSettings *next) {
             [next setThemeIndex:next.themeIndex
                       fontIndex:(NSUInteger)row.tag
                        fontSize:next.fontSize
                     lineSpacing:next.lineSpacing
                          margin:next.margin
                           paged:next.paged
                      brightness:next.brightness];
         }
        rebuild:YES];
}

- (void)turnPicked:(UIButton *)button {
    [self
         change:^(RDReaderSettings *next) {
             next.pageTurn = (RDPageTurn)button.tag;
         }
        rebuild:YES];
}

/// The slider is not rebuilt under the finger.
- (void)brightnessChanged:(UISlider *)slider {
    [UIScreen mainScreen].brightness = slider.value;
    [self
         change:^(RDReaderSettings *next) {
             [next setThemeIndex:next.themeIndex
                       fontIndex:next.fontIndex
                        fontSize:next.fontSize
                     lineSpacing:next.lineSpacing
                          margin:next.margin
                           paged:next.paged
                      brightness:slider.value];
         }
        rebuild:NO];
}

@end

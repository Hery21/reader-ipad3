#import "RDSettingsViewController.h"

typedef NS_ENUM(NSInteger, RDSettingsSection) {
    RDSettingsTheme,
    RDSettingsSize,
    RDSettingsSpacing,
    RDSettingsMargins,
    RDSettingsBrightness,
    RDSettingsPageTurn,
    RDSettingsFont,
    RDSettingsTrim, // PDF only
    RDSettingsSectionCount
};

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

@interface RDSettingsViewController ()
@property (nonatomic, strong) RDReaderSettings *settings;
@property (nonatomic, copy) void (^onChange)(RDReaderSettings *);
@end

@implementation RDSettingsViewController

- (instancetype)initWithSettings:(RDReaderSettings *)settings
                        onChange:(void (^)(RDReaderSettings *))onChange {
    if ((self = [super initWithStyle:UITableViewStyleGrouped])) {
        _settings = settings;
        _onChange = [onChange copy];
        self.title = @"Settings";
        self.preferredContentSize = CGSizeMake(360, 700);
    }
    return self;
}

/// Applies a change: a copy of the settings with the given values, reported at once.
- (void)changeTheme:(NSUInteger)theme
               font:(NSUInteger)font
               size:(double)size
            spacing:(double)spacing
             margin:(double)margin
         brightness:(double)brightness {
    RDReaderSettings *next = [RDReaderSettings defaultSettings];
    [next setThemeIndex:theme
              fontIndex:font
               fontSize:size
            lineSpacing:spacing
                 margin:margin
                  paged:self.settings.paged
             brightness:brightness];
    next.pageTurn = self.settings.pageTurn;
    next.trimMargins = self.settings.trimMargins;
    self.settings = next;
    self.onChange(next);
}

- (void)changeThemeTo:(NSUInteger)theme fontTo:(NSUInteger)font sizeTo:(double)size {
    RDReaderSettings *s = self.settings;
    [self changeTheme:theme
                 font:font
                 size:size
              spacing:s.lineSpacing
               margin:s.margin
           brightness:s.brightness];
}

// ---- controls ----

- (UISegmentedControl *)segmentsWithTitles:(NSArray *)titles
                                  selected:(NSInteger)selected
                                    action:(SEL)action {
    UISegmentedControl *control = [[UISegmentedControl alloc] initWithItems:titles];
    control.selectedSegmentIndex = selected;
    [control addTarget:self action:action forControlEvents:UIControlEventValueChanged];
    return control;
}

- (void)themeChanged:(UISegmentedControl *)control {
    [self changeThemeTo:control.selectedSegmentIndex
                 fontTo:self.settings.fontIndex
                 sizeTo:self.settings.fontSize];
}

- (void)sizeTapped:(UISegmentedControl *)control {
    double size = [RDReaderSettings fontSizeAfter:self.settings.fontSize
                                             step:control.selectedSegmentIndex == 0 ? -1 : 1];
    [self changeThemeTo:self.settings.themeIndex fontTo:self.settings.fontIndex sizeTo:size];
    [self.tableView reloadSections:[NSIndexSet indexSetWithIndex:RDSettingsSize]
                  withRowAnimation:UITableViewRowAnimationNone];
}

- (void)spacingChanged:(UISegmentedControl *)control {
    RDReaderSettings *s = self.settings;
    [self changeTheme:s.themeIndex
                 font:s.fontIndex
                 size:s.fontSize
              spacing:[SpacingValues()[control.selectedSegmentIndex] doubleValue]
               margin:s.margin
           brightness:s.brightness];
}

- (void)marginChanged:(UISegmentedControl *)control {
    RDReaderSettings *s = self.settings;
    [self changeTheme:s.themeIndex
                 font:s.fontIndex
                 size:s.fontSize
              spacing:s.lineSpacing
               margin:[MarginValues()[control.selectedSegmentIndex] doubleValue]
           brightness:s.brightness];
}

- (void)brightnessChanged:(UISlider *)slider {
    [UIScreen mainScreen].brightness = slider.value;
    RDReaderSettings *s = self.settings;
    [self changeTheme:s.themeIndex
                 font:s.fontIndex
                 size:s.fontSize
              spacing:s.lineSpacing
               margin:s.margin
           brightness:slider.value];
}

- (void)trimChanged:(UISwitch *)toggle {
    RDReaderSettings *next =
        [RDReaderSettings settingsFromDictionary:self.settings.dictionaryRepresentation];
    next.trimMargins = toggle.on;
    self.settings = next;
    self.onChange(next);
}

- (void)pageTurnChanged:(UISegmentedControl *)control {
    RDReaderSettings *next =
        [RDReaderSettings settingsFromDictionary:self.settings.dictionaryRepresentation];
    next.pageTurn = control.selectedSegmentIndex;
    self.settings = next;
    self.onChange(next);
}

// ---- table ----

- (void)setFixedLayout:(BOOL)fixedLayout {
    _fixedLayout = fixedLayout;
    self.preferredContentSize = CGSizeMake(360, fixedLayout ? 410 : 700);
    [self.tableView reloadData];
}

/// Which section (an RDSettingsSection) the table's `section` shows.
- (NSInteger)kindOfSection:(NSInteger)section {
    static const NSInteger fixedKinds[4] = {RDSettingsTheme, RDSettingsBrightness,
                                            RDSettingsPageTurn, RDSettingsTrim};
    return self.fixedLayout ? fixedKinds[section] : section;
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return self.fixedLayout ? 4 : RDSettingsSectionCount - 1;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return [self kindOfSection:section] == RDSettingsFont
               ? (NSInteger)[RDReaderSettings fonts].count
               : 1;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return @[
        @"Theme", @"Text size", @"Line spacing", @"Margins", @"Brightness", @"Page turn", @"Font",
        @"Pages"
    ][[self kindOfSection:section]];
}

/// A cell holding `control`, stretched across it.
- (UITableViewCell *)cellWithControl:(UIView *)control {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault
                                                   reuseIdentifier:nil];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    control.frame = CGRectInset(cell.contentView.bounds, 15, 7);
    control.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [cell.contentView addSubview:control];
    return cell;
}

- (UITableViewCell *)tableView:(UITableView *)tableView
         cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    RDReaderSettings *s = self.settings;
    switch ([self kindOfSection:indexPath.section]) {
    case RDSettingsTheme: {
        NSMutableArray *names = [NSMutableArray array];
        for (RDReaderTheme *theme in [RDReaderSettings themes])
            [names addObject:theme.name];
        return [self cellWithControl:[self segmentsWithTitles:names
                                                     selected:s.themeIndex
                                                       action:@selector(themeChanged:)]];
    }
    case RDSettingsSize: {
        UISegmentedControl *control = [self segmentsWithTitles:@[ @"A−", @"A+" ]
                                                      selected:UISegmentedControlNoSegment
                                                        action:@selector(sizeTapped:)];
        control.momentary = YES;
        UITableViewCell *cell = [self cellWithControl:control];
        control.frame = CGRectMake(cell.contentView.bounds.size.width - 135, 7, 120,
                                   cell.contentView.bounds.size.height - 14);
        control.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
        cell.textLabel.text = [NSString stringWithFormat:@"%.0f pt", s.fontSize];
        return cell;
    }
    case RDSettingsSpacing:
        return [self
            cellWithControl:[self segmentsWithTitles:@[ @"1.2", @"1.4", @"1.6", @"1.8", @"2.0" ]
                                            selected:NearestIndex(SpacingValues(), s.lineSpacing)
                                              action:@selector(spacingChanged:)]];
    case RDSettingsMargins:
        return [self cellWithControl:[self segmentsWithTitles:@[ @"Narrow", @"Medium", @"Wide" ]
                                                     selected:NearestIndex(MarginValues(), s.margin)
                                                       action:@selector(marginChanged:)]];
    case RDSettingsBrightness: {
        UISlider *slider = [[UISlider alloc] init];
        slider.value = s.brightness >= 0 ? s.brightness : [UIScreen mainScreen].brightness;
        [slider addTarget:self
                      action:@selector(brightnessChanged:)
            forControlEvents:UIControlEventValueChanged];
        return [self cellWithControl:slider];
    }
    case RDSettingsTrim: {
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault
                                                       reuseIdentifier:nil];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        cell.textLabel.text = @"Trim margins";
        UISwitch *toggle = [[UISwitch alloc] init];
        toggle.on = s.trimMargins;
        [toggle addTarget:self
                      action:@selector(trimChanged:)
            forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = toggle;
        return cell;
    }
    case RDSettingsPageTurn:
        return [self cellWithControl:[self segmentsWithTitles:@[ @"Curl", @"Slide", @"Scroll" ]
                                                     selected:s.pageTurn
                                                       action:@selector(pageTurnChanged:)]];
    default: {
        RDReaderFont *font = [RDReaderSettings fonts][indexPath.row];
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault
                                                       reuseIdentifier:nil];
        cell.textLabel.text = font.name;
        // "Original" is shown in Georgia, which is what the reader uses for it.
        UIFontDescriptor *descriptor = [UIFontDescriptor fontDescriptorWithFontAttributes:@{
            UIFontDescriptorFamilyAttribute : indexPath.row ? font.name : @"Georgia"
        }];
        cell.textLabel.font = [UIFont fontWithDescriptor:descriptor size:17];
        cell.accessoryType = (NSUInteger)indexPath.row == s.fontIndex
                                 ? UITableViewCellAccessoryCheckmark
                                 : UITableViewCellAccessoryNone;
        return cell;
    }
    }
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if ([self kindOfSection:indexPath.section] != RDSettingsFont)
        return;
    [self changeThemeTo:self.settings.themeIndex
                 fontTo:indexPath.row
                 sizeTo:self.settings.fontSize];
    [tableView reloadSections:[NSIndexSet indexSetWithIndex:RDSettingsFont]
             withRowAnimation:UITableViewRowAnimationNone];
}

@end

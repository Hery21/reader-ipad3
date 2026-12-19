#import "RDContentsViewController.h"
#import "RDLibraryTheme.h"

@interface RDContentsViewController ()
@property (nonatomic, copy) NSArray *entries;
@property (nonatomic) NSUInteger currentSpineIndex;
@property (nonatomic, copy) void (^onSelect)(RDEPUBTOCEntry *);
@property (nonatomic, strong) RDReaderTheme *theme;
@end

@implementation RDContentsViewController

- (instancetype)initWithEntries:(NSArray *)entries
              currentSpineIndex:(NSUInteger)spineIndex
                       onSelect:(void (^)(RDEPUBTOCEntry *))onSelect {
    if ((self = [super initWithStyle:UITableViewStylePlain])) {
        _entries = [entries copy];
        _currentSpineIndex = spineIndex;
        _onSelect = [onSelect copy];
        self.title = @"Contents";
    }
    return self;
}

- (void)useTheme:(RDReaderTheme *)theme {
    self.theme = theme;
}

- (UIColor *)ink {
    return self.theme ? [RDLibraryTheme colorFromHex:self.theme.inkRGB] : [UIColor blackColor];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    UIBarButtonItem *done = [[UIBarButtonItem alloc] initWithTitle:@"Done"
                                                             style:UIBarButtonItemStyleDone
                                                            target:self
                                                            action:@selector(done)];
    [done setTitleTextAttributes:@{NSFontAttributeName : [UIFont boldSystemFontOfSize:17]}
                        forState:UIControlStateNormal];
    self.navigationItem.rightBarButtonItem = done;
    if (self.theme) {
        self.tableView.backgroundColor = [RDLibraryTheme colorFromHex:self.theme.paperRGB];
        self.tableView.separatorColor = [[self ink] colorWithAlphaComponent:0.12];
    }
    self.tableView.rowHeight = 52;
    self.tableView.tableFooterView = [[UIView alloc] init]; // no empty rows below
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    // Bring the entry for the chapter being read into view.
    for (NSUInteger i = 0; i < self.entries.count; i++) {
        if ([self.entries[i] spineIndex] == self.currentSpineIndex) {
            [self.tableView scrollToRowAtIndexPath:[NSIndexPath indexPathForRow:i inSection:0]
                                  atScrollPosition:UITableViewScrollPositionMiddle
                                          animated:NO];
            break;
        }
    }
}

- (void)done {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return MAX((NSInteger)self.entries.count, 1);
}

- (UITableViewCell *)tableView:(UITableView *)tableView
         cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell =
        [tableView dequeueReusableCellWithIdentifier:@"entry"]
            ?: [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault
                                      reuseIdentifier:@"entry"];
    UIColor *ink = [self ink];
    UIColor *paper =
        self.theme ? [RDLibraryTheme colorFromHex:self.theme.paperRGB] : [UIColor whiteColor];
    cell.backgroundColor = paper;
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    if (!self.entries.count) {
        cell.textLabel.text = @"This book has no table of contents.";
        cell.textLabel.textColor = [ink colorWithAlphaComponent:0.55];
        cell.indentationLevel = 0;
        return cell;
    }
    RDEPUBTOCEntry *entry = self.entries[indexPath.row];
    cell.textLabel.text = entry.title.length ? entry.title : @"(untitled)";
    cell.indentationLevel = (NSInteger)entry.level;
    cell.indentationWidth = 20;
    BOOL reachable = entry.spineIndex != NSNotFound;
    BOOL current = entry.spineIndex == self.currentSpineIndex;
    cell.textLabel.textColor = reachable ? ink : [ink colorWithAlphaComponent:0.5];
    cell.textLabel.font = entry.level == 0
                              ? [UIFont fontWithName:current ? @"Georgia-Bold" : @"Georgia" size:18]
                              : [UIFont systemFontOfSize:15];
    // The chapter being read is tinted in the theme's accent.
    UIColor *accent = self.theme ? [RDLibraryTheme colorFromHex:self.theme.accentRGB] : nil;
    cell.backgroundColor = current && accent ? [accent colorWithAlphaComponent:0.16] : paper;
    cell.accessoryType =
        reachable ? UITableViewCellAccessoryDisclosureIndicator : UITableViewCellAccessoryNone;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (!self.entries.count)
        return;
    RDEPUBTOCEntry *entry = self.entries[indexPath.row];
    if (entry.spineIndex == NSNotFound)
        return;
    void (^onSelect)(RDEPUBTOCEntry *) = self.onSelect;
    [self dismissViewControllerAnimated:YES
                             completion:^{
                                 onSelect(entry);
                             }];
}

@end

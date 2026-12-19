#import "RDAnnotationsViewController.h"
#import "RDLibraryIcons.h"
#import "RDLibraryTheme.h"
#import "RDTextPageView.h"

@interface RDAnnotationsViewController ()
@property (nonatomic, strong) NSMutableArray *annotations;
@property (nonatomic, copy) NSArray<RDEPUBTOCEntry *> *contents;
@property (nonatomic, copy) void (^onSelect)(RDLocation *);
@property (nonatomic, copy) void (^onDelete)(id);
@property (nonatomic, strong) RDReaderTheme *theme;
@end

@implementation RDAnnotationsViewController

- (instancetype)initWithAnnotations:(NSArray *)annotations
                           contents:(NSArray<RDEPUBTOCEntry *> *)contents
                           onSelect:(void (^)(RDLocation *))onSelect
                           onDelete:(void (^)(id))onDelete {
    if ((self = [super initWithStyle:UITableViewStylePlain])) {
        _annotations = [annotations mutableCopy];
        _contents = [contents copy];
        _onSelect = [onSelect copy];
        _onDelete = [onDelete copy];
        self.title = @"Notes & Bookmarks";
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
    self.title = @"Notes";
    if (self.theme) {
        self.tableView.backgroundColor = [RDLibraryTheme colorFromHex:self.theme.paperRGB];
        self.tableView.separatorColor = [[self ink] colorWithAlphaComponent:0.12];
    }
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight = 72;
    self.tableView.tableFooterView = [[UIView alloc] init];
}

- (void)done {
    [self dismissViewControllerAnimated:YES completion:nil];
}

/// The contents title of a chapter, for showing where an entry is.
- (NSString *)titleOfChapter:(NSUInteger)spineIndex {
    if (!self.contents)
        return [NSString stringWithFormat:@"Page %lu", (unsigned long)spineIndex + 1];
    for (RDEPUBTOCEntry *entry in self.contents)
        if (entry.spineIndex == spineIndex)
            return entry.title;
    return [NSString stringWithFormat:@"Chapter %lu", (unsigned long)spineIndex + 1];
}

- (RDLocation *)locationOf:(id)annotation {
    if ([annotation isKindOfClass:[RDBookmark class]])
        return [(RDBookmark *)annotation location];
    if ([annotation isKindOfClass:[RDPin class]]) {
        RDPin *pin = annotation;
        return [RDLocation locationWithSpineIndex:pin.page offset:(NSUInteger)(pin.y * 1000)];
    }
    RDHighlight *highlight = annotation;
    return [RDLocation locationWithSpineIndex:highlight.spineIndex offset:highlight.start];
}

/// A round colour dot, as in the list of the reference design.
static UIImage *Swatch(UIColor *color) {
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(14, 14), NO, 0);
    [color setFill];
    [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(0, 0, 14, 14)] fill];
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return MAX((NSInteger)self.annotations.count, 1);
}

- (UITableViewCell *)tableView:(UITableView *)tableView
         cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle
                                                   reuseIdentifier:nil];
    UIColor *ink = [self ink];
    cell.backgroundColor =
        self.theme ? [RDLibraryTheme colorFromHex:self.theme.paperRGB] : [UIColor whiteColor];
    cell.textLabel.textColor = ink;
    cell.detailTextLabel.textColor = [ink colorWithAlphaComponent:0.6];
    cell.detailTextLabel.font = [UIFont systemFontOfSize:13];
    if (!self.annotations.count) {
        cell.textLabel.text = @"No highlights, notes or bookmarks yet.";
        cell.textLabel.textColor = [ink colorWithAlphaComponent:0.55];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        return cell;
    }
    id annotation = self.annotations[indexPath.row];
    NSString *chapter = [self titleOfChapter:[self locationOf:annotation].spineIndex];
    cell.textLabel.numberOfLines = 3;
    cell.detailTextLabel.numberOfLines = 3;
    if ([annotation isKindOfClass:[RDBookmark class]]) {
        RDBookmark *bookmark = annotation;
        cell.textLabel.text = bookmark.label.length ? bookmark.label : @"Bookmark";
        cell.detailTextLabel.text = chapter;
        cell.imageView.image = [[RDLibraryIcons bookmarkFilled]
            imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal];
    } else if ([annotation isKindOfClass:[RDPin class]]) {
        cell.textLabel.text = [(RDPin *)annotation text];
        cell.detailTextLabel.text = chapter;
        cell.imageView.image = Swatch([UIColor colorWithRed:1 green:0.82 blue:0.2 alpha:1]);
    } else {
        RDHighlight *highlight = annotation;
        cell.textLabel.text = [NSString stringWithFormat:@"“%@”", highlight.quote];
        cell.textLabel.font = [UIFont fontWithName:@"Georgia-Italic" size:16];
        cell.detailTextLabel.text =
            highlight.note.length ? [NSString stringWithFormat:@"%@ — %@", highlight.note, chapter]
                                  : chapter;
        cell.imageView.image = Swatch(
            [[RDTextPageView highlightColor:highlight.colorIndex] colorWithAlphaComponent:1]);
    }
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (!self.annotations.count)
        return;
    RDLocation *location = [self locationOf:self.annotations[indexPath.row]];
    void (^onSelect)(RDLocation *) = self.onSelect;
    [self dismissViewControllerAnimated:YES
                             completion:^{
                                 onSelect(location);
                             }];
}

- (BOOL)tableView:(UITableView *)tableView canEditRowAtIndexPath:(NSIndexPath *)indexPath {
    return self.annotations.count > 0;
}

- (void)tableView:(UITableView *)tableView
    commitEditingStyle:(UITableViewCellEditingStyle)style
     forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (style != UITableViewCellEditingStyleDelete)
        return;
    self.onDelete(self.annotations[indexPath.row]);
    [self.annotations removeObjectAtIndex:indexPath.row];
    if (self.annotations.count)
        [tableView deleteRowsAtIndexPaths:@[ indexPath ]
                         withRowAnimation:UITableViewRowAnimationAutomatic];
    else
        [tableView reloadData];
}

@end

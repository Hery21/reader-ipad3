#import "RDContentsViewController.h"

@interface RDContentsViewController ()
@property (nonatomic, copy) NSArray *entries;
@property (nonatomic) NSUInteger currentSpineIndex;
@property (nonatomic, copy) void (^onSelect)(RDEPUBTOCEntry *);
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

- (void)viewDidLoad {
    [super viewDidLoad];
    self.navigationItem.rightBarButtonItem =
        [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone
                                                      target:self
                                                      action:@selector(done)];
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
    if (!self.entries.count) {
        cell.textLabel.text = @"This book has no table of contents.";
        cell.textLabel.textColor = [UIColor grayColor];
        cell.indentationLevel = 0;
        return cell;
    }
    RDEPUBTOCEntry *entry = self.entries[indexPath.row];
    cell.textLabel.text = entry.title.length ? entry.title : @"(untitled)";
    cell.indentationLevel = (NSInteger)entry.level;
    cell.indentationWidth = 20;
    BOOL reachable = entry.spineIndex != NSNotFound;
    cell.textLabel.textColor = reachable ? [UIColor blackColor] : [UIColor grayColor];
    cell.textLabel.font = [UIFont systemFontOfSize:entry.level == 0 ? 17 : 15];
    cell.accessoryType = entry.spineIndex == self.currentSpineIndex
                             ? UITableViewCellAccessoryCheckmark
                             : UITableViewCellAccessoryNone;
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

#import "RDBookListViewController.h"
#import "RDNativeReaderViewController.h"

@interface RDBookListViewController ()
@property (nonatomic, strong) RDLibrary *library;
@property (nonatomic, strong) RDBookCache *cache;
@property (nonatomic, copy) NSArray *books;
@end

@implementation RDBookListViewController

- (instancetype)initWithLibrary:(RDLibrary *)library cache:(RDBookCache *)cache {
    if ((self = [super initWithStyle:UITableViewStylePlain])) {
        _library = library;
        _cache = cache;
        self.title = @"451";
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(reload)
                                                 name:@"RDLibraryChanged"
                                               object:nil];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.navigationController setNavigationBarHidden:NO animated:animated];
    [self reload];
}

- (void)reload {
    self.books = [self.library booksSortedBy:RDLibrarySortLastRead];
    [self.tableView reloadData];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return MAX((NSInteger)self.books.count, 1);
}

- (UITableViewCell *)tableView:(UITableView *)tableView
         cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell =
        [tableView dequeueReusableCellWithIdentifier:@"book"]
            ?: [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle
                                      reuseIdentifier:@"book"];
    if (!self.books.count) {
        cell.textLabel.text = @"No books yet";
        cell.detailTextLabel.text =
            @"Copy .epub or .pdf files to /451/Inbox on the iPad, then open this app again.";
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        return cell;
    }
    RDBook *book = self.books[indexPath.row];
    cell.textLabel.text = book.title;
    NSString *progress = book.progress > 0
                             ? [NSString stringWithFormat:@"%.0f%%", book.progress * 100]
                             : @"not started";
    cell.detailTextLabel.text =
        book.author.length
            ? [NSString stringWithFormat:@"%@  ·  %@%@", book.author, progress,
                                         book.format == RDBookFormatPDF ? @"  ·  PDF" : @""]
            : progress;
    cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (!self.books.count)
        return;
    RDBook *book = self.books[indexPath.row];
    if (book.format == RDBookFormatPDF) {
        UIAlertController *alert =
            [UIAlertController alertControllerWithTitle:@"PDF"
                                                message:@"Reading PDFs is not built yet."
                                         preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"OK"
                                                  style:UIAlertActionStyleDefault
                                                handler:nil]];
        [self presentViewController:alert animated:YES completion:nil];
        return;
    }
    [self.navigationController
        pushViewController:[[RDNativeReaderViewController alloc] initWithLibrary:self.library
                                                                            book:book
                                                                           cache:self.cache]
                  animated:YES];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

@end

#import "RDLibraryViewController.h"
#import "RDBookCell.h"
#import "RDBookRowCell.h"
#import "RDCoverLoader.h"
#import "RDLibraryHeaderView.h"
#import "RDLibraryQuery.h"
#import "RDLibraryTheme.h"
#import "RDNativeReaderViewController.h"
#import "RDPDFReaderViewController.h"

static NSString *const kSortKey = @"RDLibrarySort";
static NSString *const kFilterKey = @"RDLibraryFilter";
static NSString *const kListKey = @"RDLibraryList";
static const CGFloat kMargin = 40, kGap = 24, kMinCover = 140;

@interface RDLibraryViewController () <UIGestureRecognizerDelegate,
                                       UICollectionViewDelegateFlowLayout, UITextFieldDelegate>
@property (nonatomic, strong) RDLibrary *library;
@property (nonatomic, strong) RDBookCache *cache;
@property (nonatomic, strong) RDCoverLoader *covers;
@property (nonatomic, copy) NSArray<RDBook *> *books;
@property (nonatomic, strong) RDBook *featured;
@property (nonatomic, strong) RDLibraryHeaderView *header;
@property (nonatomic, strong) UIView *emptyView;
@property (nonatomic, strong) UILabel *emptyLabel;
@property (nonatomic, strong) UIButton *clearButton;
@property (nonatomic, copy) NSString *searchText;
@property (nonatomic) RDLibraryFilter filter;
@property (nonatomic) RDLibrarySort sort;
@property (nonatomic) BOOL listMode;
@property (nonatomic) CGFloat lastWidth;
@end

@implementation RDLibraryViewController

- (instancetype)initWithLibrary:(RDLibrary *)library cache:(RDBookCache *)cache {
    UICollectionViewFlowLayout *layout = [[UICollectionViewFlowLayout alloc] init];
    if ((self = [super initWithCollectionViewLayout:layout])) {
        _library = library;
        _cache = cache;
        _covers = [[RDCoverLoader alloc] initWithLibrary:library];
        _searchText = @"";
        NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
        NSInteger sort = [defaults integerForKey:kSortKey];
        _sort = sort >= 0 && sort <= RDLibrarySortProgress ? (RDLibrarySort)sort
                                                           : RDLibrarySortLastRead;
        NSInteger filter = [defaults integerForKey:kFilterKey];
        _filter = filter >= 0 && filter <= RDLibraryFilterFinished ? (RDLibraryFilter)filter
                                                                   : RDLibraryFilterAll;
        _listMode = [defaults boolForKey:kListKey];
        self.title = @"451";
        self.automaticallyAdjustsScrollViewInsets = NO;
    }
    return self;
}

- (BOOL)prefersStatusBarHidden {
    return YES;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.collectionView.alwaysBounceVertical = YES;
    self.collectionView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    [self.collectionView registerClass:[RDBookCell class] forCellWithReuseIdentifier:@"grid"];
    [self.collectionView registerClass:[RDBookRowCell class] forCellWithReuseIdentifier:@"row"];

    self.header = [[RDLibraryHeaderView alloc] init];
    self.header.listMode = self.listMode;
    [self.collectionView addSubview:self.header];
    self.header.searchField.delegate = self;
    [self.header.searchField addTarget:self
                                action:@selector(searchChanged:)
                      forControlEvents:UIControlEventEditingChanged];
    [self.header.gridButton addTarget:self
                               action:@selector(showGrid)
                     forControlEvents:UIControlEventTouchUpInside];
    [self.header.listButton addTarget:self
                               action:@selector(showList)
                     forControlEvents:UIControlEventTouchUpInside];
    [self.header.filterButton addTarget:self
                                 action:@selector(showSortAndFilter)
                       forControlEvents:UIControlEventTouchUpInside];
    [self.header.themeButton addTarget:self
                                action:@selector(toggleTheme)
                      forControlEvents:UIControlEventTouchUpInside];
    [self.header.featuredCard addTarget:self
                                 action:@selector(continueReading)
                       forControlEvents:UIControlEventTouchUpInside];
    [self.header.continueButton addTarget:self
                                   action:@selector(continueReading)
                         forControlEvents:UIControlEventTouchUpInside];

    UILongPressGestureRecognizer *press =
        [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(handlePress:)];
    [self.collectionView addGestureRecognizer:press];

    self.emptyView = [[UIView alloc] init];
    self.emptyLabel = [[UILabel alloc] init];
    self.emptyLabel.numberOfLines = 0;
    self.emptyLabel.textAlignment = NSTextAlignmentCenter;
    self.emptyLabel.font = [UIFont systemFontOfSize:17];
    [self.emptyView addSubview:self.emptyLabel];
    self.clearButton = [UIButton buttonWithType:UIButtonTypeCustom];
    [self.clearButton setTitle:@"Clear search and filter" forState:UIControlStateNormal];
    self.clearButton.titleLabel.font = [UIFont boldSystemFontOfSize:16];
    self.clearButton.layer.cornerRadius = 22;
    [self.clearButton addTarget:self
                         action:@selector(clearSearchAndFilter)
               forControlEvents:UIControlEventTouchUpInside];
    [self.emptyView addSubview:self.clearButton];
    [self.collectionView addSubview:self.emptyView];

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(reload)
                                                 name:@"RDLibraryChanged"
                                               object:nil];
    [self applyTheme];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.navigationController setNavigationBarHidden:YES animated:animated];
    NSInteger hour =
        [[NSCalendar currentCalendar] components:NSCalendarUnitHour fromDate:[NSDate date]].hour;
    self.header.greeting = [RDLibraryQuery greetingForHour:hour];
    [self reload];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

// ---- theme ----

- (void)applyTheme {
    RDLibraryTheme *theme = [RDLibraryTheme current];
    self.view.backgroundColor = theme.background;
    self.collectionView.backgroundColor = theme.background;
    [self.header applyTheme:theme];
    self.emptyLabel.textColor = theme.secondary;
    self.clearButton.backgroundColor = theme.accent;
    [self.clearButton setTitleColor:theme.onAccent forState:UIControlStateNormal];
    self.collectionView.indicatorStyle =
        theme.dark ? UIScrollViewIndicatorStyleWhite : UIScrollViewIndicatorStyleDefault;
    [self.collectionView reloadData];
}

- (void)toggleTheme {
    [RDLibraryTheme setDark:![RDLibraryTheme current].dark];
    [self applyTheme];
}

// ---- what is shown ----

- (void)reload {
    self.books = [RDLibraryQuery booksFrom:self.library.books
                                  matching:self.searchText
                                    filter:self.filter
                                  sortedBy:self.sort];
    BOOL searching =
        [self.searchText
            stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]]
            .length > 0;
    self.featured = searching ? nil : [RDLibraryQuery continueReadingBook:self.library.books];
    self.header.featuredBook = self.featured;
    if (self.featured) {
        RDBook *book = self.featured;
        __weak typeof(self) weakSelf = self;
        [self.covers coverForBook:book
                             size:CGSizeMake(130, 195)
                           corner:10
                             done:^(UIImage *cover) {
                                 if (weakSelf.featured == book)
                                     weakSelf.header.featuredCoverView.image = cover;
                             }];
    }
    self.header.countText = [NSString stringWithFormat:@"%lu %@", (unsigned long)self.books.count,
                                                       self.books.count == 1 ? @"book" : @"books"];
    self.header.customised =
        self.sort != RDLibrarySortLastRead || self.filter != RDLibraryFilterAll;
    self.header.listMode = self.listMode;
    [self.collectionView reloadData];
    [self layoutHeader];
    [self updateEmptyState];
}

- (void)updateEmptyState {
    BOOL libraryEmpty = self.library.books.count == 0;
    self.emptyView.hidden = self.books.count > 0;
    self.clearButton.hidden = libraryEmpty;
    self.emptyLabel.text =
        libraryEmpty
            ? @"No books yet.\n\nOpen an .epub or .pdf in this app from another app, or copy it "
              @"to /451/Inbox on the iPad over USB (push-book.sh), then come back here."
            : @"No books match.";
    CGFloat width = self.collectionView.bounds.size.width;
    self.emptyView.frame = CGRectMake(kMargin, 24, width - 2 * kMargin, 220);
    CGFloat inner = width - 2 * kMargin;
    self.emptyLabel.frame = CGRectMake(0, 0, inner, libraryEmpty ? 140 : 60);
    self.clearButton.frame = CGRectMake((inner - 240) / 2, 80, 240, 44);
}

- (void)layoutHeader {
    CGFloat width = self.collectionView.bounds.size.width;
    if (width <= 0)
        return;
    CGFloat height = [self.header layoutForWidth:width];
    self.header.frame = CGRectMake(0, -height, width, height);
    UIEdgeInsets inset = self.collectionView.contentInset;
    if (inset.top != height) {
        BOOL atTop = self.collectionView.contentOffset.y <= -inset.top + 1;
        inset.top = height;
        self.collectionView.contentInset = inset;
        self.collectionView.scrollIndicatorInsets = inset;
        if (atTop)
            self.collectionView.contentOffset = CGPointMake(0, -height);
    }
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat width = self.collectionView.bounds.size.width;
    if (width != self.lastWidth) { // first layout, or the iPad turned
        self.lastWidth = width;
        [self.collectionView.collectionViewLayout invalidateLayout];
        [self.collectionView reloadData];
    }
    [self layoutHeader];
    [self updateEmptyState];
}

// ---- header buttons ----

- (void)setViewMode:(BOOL)list {
    if (self.listMode == list)
        return;
    self.listMode = list;
    [[NSUserDefaults standardUserDefaults] setBool:list forKey:kListKey];
    self.header.listMode = list;
    [self.collectionView.collectionViewLayout invalidateLayout];
    [self.collectionView reloadData];
}

- (void)showGrid {
    [self setViewMode:NO];
}

- (void)showList {
    [self setViewMode:YES];
}

- (void)searchChanged:(UITextField *)field {
    self.searchText = field.text ?: @"";
    [self reload];
}

- (BOOL)textFieldShouldReturn:(UITextField *)field {
    [field resignFirstResponder];
    return YES;
}

- (void)clearSearchAndFilter {
    self.header.searchField.text = nil;
    self.searchText = @"";
    self.filter = RDLibraryFilterAll;
    [[NSUserDefaults standardUserDefaults] setInteger:self.filter forKey:kFilterKey];
    [self.header.searchField resignFirstResponder];
    [self reload];
}

- (void)showSortAndFilter {
    UIAlertController *sheet =
        [UIAlertController alertControllerWithTitle:nil
                                            message:nil
                                     preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    void (^heading)(NSString *) = ^(NSString *text) {
        UIAlertAction *action = [UIAlertAction actionWithTitle:text
                                                         style:UIAlertActionStyleDefault
                                                       handler:nil];
        action.enabled = NO;
        [sheet addAction:action];
    };
    heading(@"Sort by");
    NSArray *sorts = @[
        @[ @"Recently opened", @(RDLibrarySortLastRead) ], @[ @"Title A–Z", @(RDLibrarySortTitle) ],
        @[ @"Title Z–A", @(RDLibrarySortTitleDescending) ], @[ @"Author", @(RDLibrarySortAuthor) ],
        @[ @"Reading progress", @(RDLibrarySortProgress) ],
        @[ @"Date added", @(RDLibrarySortDateAdded) ]
    ];
    for (NSArray *entry in sorts) {
        RDLibrarySort value = (RDLibrarySort)[entry[1] integerValue];
        NSString *title = value == self.sort ? [@"✓  " stringByAppendingString:entry[0]] : entry[0];
        [sheet addAction:[UIAlertAction actionWithTitle:title
                                                  style:UIAlertActionStyleDefault
                                                handler:^(UIAlertAction *action) {
                                                    weakSelf.sort = value;
                                                    [[NSUserDefaults standardUserDefaults]
                                                        setInteger:value
                                                            forKey:kSortKey];
                                                    [weakSelf reload];
                                                }]];
    }
    heading(@"Show");
    NSArray *filters = @[
        @[ @"All books", @(RDLibraryFilterAll) ],
        @[ @"Currently reading", @(RDLibraryFilterReading) ],
        @[ @"Not started", @(RDLibraryFilterNotStarted) ],
        @[ @"Finished", @(RDLibraryFilterFinished) ]
    ];
    for (NSArray *entry in filters) {
        RDLibraryFilter value = (RDLibraryFilter)[entry[1] integerValue];
        NSString *title =
            value == self.filter ? [@"✓  " stringByAppendingString:entry[0]] : entry[0];
        [sheet addAction:[UIAlertAction actionWithTitle:title
                                                  style:UIAlertActionStyleDefault
                                                handler:^(UIAlertAction *action) {
                                                    weakSelf.filter = value;
                                                    [[NSUserDefaults standardUserDefaults]
                                                        setInteger:value
                                                            forKey:kFilterKey];
                                                    [weakSelf reload];
                                                }]];
    }
    sheet.popoverPresentationController.sourceView = self.header.filterButton;
    sheet.popoverPresentationController.sourceRect = self.header.filterButton.bounds;
    [self presentViewController:sheet animated:YES completion:nil];
}

// ---- the books ----

- (NSInteger)columnsForWidth:(CGFloat)width {
    return MAX(2, (NSInteger)floor((width - 2 * kMargin + kGap) / (kMinCover + kGap)));
}

- (CGFloat)coverWidthForWidth:(CGFloat)width {
    NSInteger columns = [self columnsForWidth:width];
    return floor((width - 2 * kMargin - (columns - 1) * kGap) / columns);
}

- (CGSize)collectionView:(UICollectionView *)collectionView
                    layout:(UICollectionViewLayout *)layout
    sizeForItemAtIndexPath:(NSIndexPath *)indexPath {
    CGFloat width = collectionView.bounds.size.width;
    if (self.listMode)
        return CGSizeMake(width - 2 * kMargin, [RDBookRowCell rowHeight]);
    CGFloat cover = [self coverWidthForWidth:width];
    return CGSizeMake(cover, [RDBookCell heightForWidth:cover]);
}

- (UIEdgeInsets)collectionView:(UICollectionView *)collectionView
                        layout:(UICollectionViewLayout *)layout
        insetForSectionAtIndex:(NSInteger)section {
    return UIEdgeInsetsMake(0, kMargin, 40, kMargin);
}

- (CGFloat)collectionView:(UICollectionView *)collectionView
                                 layout:(UICollectionViewLayout *)layout
    minimumLineSpacingForSectionAtIndex:(NSInteger)section {
    return self.listMode ? 0 : 20;
}

- (CGFloat)collectionView:(UICollectionView *)collectionView
                                      layout:(UICollectionViewLayout *)layout
    minimumInteritemSpacingForSectionAtIndex:(NSInteger)section {
    return self.listMode ? 0 : kGap;
}

- (NSInteger)collectionView:(UICollectionView *)collectionView
     numberOfItemsInSection:(NSInteger)section {
    return self.books.count;
}

- (UICollectionViewCell *)collectionView:(UICollectionView *)collectionView
                  cellForItemAtIndexPath:(NSIndexPath *)indexPath {
    RDLibraryTheme *theme = [RDLibraryTheme current];
    RDBook *book = self.books[indexPath.item];
    if (self.listMode) {
        RDBookRowCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"row"
                                                                        forIndexPath:indexPath];
        NSTimeInterval now = [[NSDate date] timeIntervalSince1970];
        NSString *when = [RDLibraryQuery
              relativeDate:book.lastRead
                       now:now
            secondsFromGMT:[[NSTimeZone localTimeZone] secondsFromGMTForDate:[NSDate date]]];
        [cell configureWithBook:book
                          theme:theme
                       lastRead:book.lastRead > 0 ? [@"Last read: " stringByAppendingString:when]
                                                  : when];
        [self.covers coverForBook:book
                             size:CGSizeMake(48, 72)
                           corner:4
                             done:^(UIImage *cover) {
                                 if ([cell.bookIdentifier isEqualToString:book.identifier])
                                     cell.coverView.image = cover;
                             }];
        return cell;
    }
    RDBookCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"grid"
                                                                 forIndexPath:indexPath];
    [cell configureWithBook:book theme:theme];
    CGFloat width = [self coverWidthForWidth:collectionView.bounds.size.width];
    [self.covers coverForBook:book
                         size:CGSizeMake(width, floor(width * 1.5))
                       corner:8
                         done:^(UIImage *cover) {
                             if ([cell.bookIdentifier isEqualToString:book.identifier])
                                 cell.coverView.image = cover;
                         }];
    return cell;
}

- (void)collectionView:(UICollectionView *)collectionView
    didSelectItemAtIndexPath:(NSIndexPath *)indexPath {
    [self openBook:self.books[indexPath.item]];
}

- (void)continueReading {
    if (self.featured)
        [self openBook:self.featured];
}

- (void)openBook:(RDBook *)book {
    [self.header.searchField resignFirstResponder];
    if (book.format == RDBookFormatPDF) {
        [self.navigationController
            pushViewController:[[RDPDFReaderViewController alloc] initWithLibrary:self.library
                                                                             book:book]
                      animated:YES];
        return;
    }
    [self.navigationController
        pushViewController:[[RDNativeReaderViewController alloc] initWithLibrary:self.library
                                                                            book:book
                                                                           cache:self.cache]
                  animated:YES];
}

// ---- deleting ----

- (void)handlePress:(UILongPressGestureRecognizer *)press {
    if (press.state != UIGestureRecognizerStateBegan)
        return;
    NSIndexPath *indexPath =
        [self.collectionView indexPathForItemAtPoint:[press locationInView:self.collectionView]];
    if (!indexPath)
        return;
    RDBook *book = self.books[indexPath.item];
    UIAlertController *sheet =
        [UIAlertController alertControllerWithTitle:book.title
                                            message:nil
                                     preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    [sheet addAction:[UIAlertAction actionWithTitle:@"Delete Book, Keep Notes"
                                              style:UIAlertActionStyleDestructive
                                            handler:^(UIAlertAction *action) {
                                                [weakSelf deleteBook:book annotations:NO];
                                            }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Delete Book and Its Notes"
                                              style:UIAlertActionStyleDestructive
                                            handler:^(UIAlertAction *action) {
                                                [weakSelf deleteBook:book annotations:YES];
                                            }]];
    UICollectionViewCell *cell = [self.collectionView cellForItemAtIndexPath:indexPath];
    sheet.popoverPresentationController.sourceView = cell;
    sheet.popoverPresentationController.sourceRect = cell.bounds;
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)deleteBook:(RDBook *)book annotations:(BOOL)annotations {
    NSError *error = nil;
    if (![self.library deleteBook:book deletingAnnotations:annotations error:&error]) {
        UIAlertController *alert =
            [UIAlertController alertControllerWithTitle:@"Could not delete the book"
                                                message:error.localizedDescription
                                         preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"OK"
                                                  style:UIAlertActionStyleDefault
                                                handler:nil]];
        [self presentViewController:alert animated:YES completion:nil];
        return;
    }
    [self.cache removeCacheForIdentifier:book.identifier];
    [self.covers forgetBook:book];
    [self reload];
}

@end

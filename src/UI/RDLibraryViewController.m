#import "RDLibraryViewController.h"
#import "RDAnnotationStore.h"
#import "RDBookCell.h"
#import "RDBookRowCell.h"
#import "RDCoverLoader.h"
#import "RDLaunchLog.h"
#import "RDLibraryCollectionView.h"
#import "RDLibraryHeaderView.h"
#import "RDLibraryMenuView.h"
#import "RDLibraryQuery.h"
#import "RDLibraryTheme.h"
#import "RDNativeReaderViewController.h"
#import "RDPDFReaderViewController.h"
#import "RDScreen.h"
#import "RDSquashButton.h"

static NSString *const kSortKey = @"RDLibrarySort";
static NSString *const kFilterKey = @"RDLibraryFilter";
static NSString *const kListKey = @"RDLibraryList";
// Tighter on a phone (three covers across instead of two).
#define kMargin (RDCompact() ? 24.0 : 40.0)
#define kGap (RDCompact() ? 14.0 : 24.0)
#define kMinCover (RDCompact() ? 100.0 : 140.0)

@interface RDLibraryViewController () <UIGestureRecognizerDelegate,
                                       UICollectionViewDelegateFlowLayout, UITextFieldDelegate>
@property (nonatomic, strong) UICollectionViewFlowLayout *layout;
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
@property (nonatomic, weak) RDLibraryMenuView *menu;
@property (nonatomic) BOOL changingTheme;
@end

@implementation RDLibraryViewController

- (instancetype)initWithLibrary:(RDLibrary *)library cache:(RDBookCache *)cache {
    UICollectionViewFlowLayout *layout = [[UICollectionViewFlowLayout alloc] init];
    if ((self = [super initWithCollectionViewLayout:layout])) {
        _layout = layout;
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
        self.title = @"Vidya";
        self.automaticallyAdjustsScrollViewInsets = NO;
    }
    return self;
}

// A phone keeps its clock and battery; the books scroll below them, not under them.
- (BOOL)prefersStatusBarHidden {
    return !RDCompact();
}

- (UIStatusBarStyle)preferredStatusBarStyle {
    return RDStatusStyle([RDLibraryTheme current].dark);
}

/// Our own collection view class, which refuses UIKit's scrolling while the search is being typed.
- (void)loadView {
    RDLibraryCollectionView *view =
        [[RDLibraryCollectionView alloc] initWithFrame:[UIScreen mainScreen].bounds
                                  collectionViewLayout:self.layout];
    view.dataSource = self;
    view.delegate = self;
    self.collectionView = view;
    if (!RDCompact()) {
        self.view = view;
        return;
    }
    // viewDidLayoutSubviews puts the collection view under the status bar.
    self.view = [[UIView alloc] initWithFrame:[UIScreen mainScreen].bounds];
    [self.view addSubview:view];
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
    [self.header.viewModeButton addTarget:self
                                   action:@selector(toggleViewMode)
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
    self.clearButton = [[RDSquashButton alloc] initWithFrame:CGRectZero];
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
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(keyboardChanged:)
                                                 name:UIKeyboardWillChangeFrameNotification
                                               object:nil];
    [self applyTheme];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    RDLaunchLog(@"library on screen");
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    RDLaunchLog(@"library will appear");
    [self.navigationController setNavigationBarHidden:YES animated:animated];
    NSInteger hour =
        [[NSCalendar currentCalendar] components:NSCalendarUnitHour fromDate:[NSDate date]].hour;
    self.header.greeting = [RDLibraryQuery greetingForHour:hour];
    [self reload];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [self.menu dismiss];
}

- (void)viewWillTransitionToSize:(CGSize)size
       withTransitionCoordinator:(id<UIViewControllerTransitionCoordinator>)coordinator {
    [super viewWillTransitionToSize:size withTransitionCoordinator:coordinator];
    [self.menu dismiss];
}

/// Leaves room under the books for the keyboard, so the last ones can still be scrolled to.
- (void)keyboardChanged:(NSNotification *)note {
    CGRect keyboard =
        [self.view.window convertRect:[note.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue]
                           fromWindow:nil];
    CGRect page = [self.view.window convertRect:self.view.bounds fromView:self.view];
    UIEdgeInsets inset = self.collectionView.contentInset;
    inset.bottom = MAX(0, CGRectGetMaxY(page) - keyboard.origin.y);
    self.collectionView.contentInset = inset;
    self.collectionView.scrollIndicatorInsets = inset;
}

- (BOOL)textFieldShouldBeginEditing:(UITextField *)field {
    // Before the field takes focus, while UIKit decides whether to scroll it into view.
    [(RDLibraryCollectionView *)self.collectionView setHoldOffset:YES];
    return YES;
}

- (void)textFieldDidEndEditing:(UITextField *)field {
    [(RDLibraryCollectionView *)self.collectionView setHoldOffset:NO];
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
    [self setNeedsStatusBarAppearanceUpdate];
}

/// Switches theme with a wipe: the old page, kept as a picture, gets a hole that grows from the
/// theme button until the new page shows everywhere, with a thin ring of the new accent colour at
/// its edge; the sun and moon swap icons as it goes.
- (void)toggleTheme {
    if (self.changingTheme)
        return;
    self.changingTheme = YES;
    [self.menu dismiss];
    [self.header.searchField resignFirstResponder];
    UIWindow *window = self.view.window;
    UIButton *button = self.header.themeButton;
    CGPoint centre = [window
        convertPoint:CGPointMake(button.bounds.size.width / 2, button.bounds.size.height / 2)
            fromView:button];
    CGSize size = window.bounds.size;
    // Far enough to cover the farthest corner.
    CGFloat reach =
        hypot(MAX(centre.x, size.width - centre.x), MAX(centre.y, size.height - centre.y));

    UIView *wipe = [[UIView alloc] initWithFrame:window.bounds];
    [wipe addSubview:[window snapshotViewAfterScreenUpdates:NO]];
    [window addSubview:wipe]; // also blocks touches until it is gone

    // The old page shows everywhere except inside the circle (an even-odd path with a hole).
    CAShapeLayer *mask = [CAShapeLayer layer];
    mask.frame = wipe.bounds;
    mask.fillRule = kCAFillRuleEvenOdd;
    mask.fillColor = [UIColor blackColor].CGColor;
    wipe.layer.mask = mask;
    CGRect everything = CGRectMake(0, 0, size.width, size.height);
    UIBezierPath * (^path)(CGFloat) = ^UIBezierPath *(CGFloat radius) {
        UIBezierPath *shape = [UIBezierPath bezierPathWithRect:everything];
        [shape appendPath:[UIBezierPath bezierPathWithArcCenter:centre
                                                         radius:radius
                                                     startAngle:0
                                                       endAngle:M_PI * 2
                                                      clockwise:YES]];
        return shape;
    };
    UIImage *oldIcon = [button imageForState:UIControlStateNormal];

    [RDLibraryTheme setDark:![RDLibraryTheme current].dark];
    [self applyTheme];
    [self.header animateThemeIconFrom:oldIcon];

    CAShapeLayer *ring = [CAShapeLayer layer];
    ring.fillColor = nil;
    ring.strokeColor = [RDLibraryTheme current].accent.CGColor;
    ring.lineWidth = 3;
    [window.layer addSublayer:ring];

    CFTimeInterval duration = 0.7;
    CAMediaTimingFunction *ease =
        [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
    [CATransaction begin];
    [CATransaction setCompletionBlock:^{
        [ring removeFromSuperlayer];
        [wipe removeFromSuperview];
        self.changingTheme = NO;
    }];
    mask.path = path(reach).CGPath;
    CABasicAnimation *grow = [CABasicAnimation animationWithKeyPath:@"path"];
    grow.fromValue = (__bridge id)path(22).CGPath;
    grow.toValue = (__bridge id)path(reach).CGPath;
    grow.duration = duration;
    grow.timingFunction = ease;
    [mask addAnimation:grow forKey:@"grow"];
    UIBezierPath * (^circle)(CGFloat) = ^UIBezierPath *(CGFloat radius) {
        return [UIBezierPath bezierPathWithArcCenter:centre
                                              radius:radius
                                          startAngle:0
                                            endAngle:M_PI * 2
                                           clockwise:YES];
    };
    ring.path = circle(reach).CGPath;
    CABasicAnimation *ringGrow = [CABasicAnimation animationWithKeyPath:@"path"];
    ringGrow.fromValue = (__bridge id)circle(22).CGPath;
    ringGrow.toValue = (__bridge id)circle(reach).CGPath;
    ringGrow.duration = duration;
    ringGrow.timingFunction = ease;
    [ring addAnimation:ringGrow forKey:@"grow"];
    CABasicAnimation *fade = [CABasicAnimation animationWithKeyPath:@"opacity"];
    fade.fromValue = @1;
    fade.toValue = @0;
    fade.beginTime = CACurrentMediaTime() + duration * 0.6;
    fade.duration = duration * 0.4;
    fade.fillMode = kCAFillModeBoth;
    [ring addAnimation:fade forKey:@"fade"];
    [CATransaction commit];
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
        [self fillCardFacts:self.featured];
        RDBook *book = self.featured;
        __weak typeof(self) weakSelf = self;
        [self.covers coverForBook:book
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
    RDLaunchLog(@"library reloaded");
}

/// What the card says about the book: when it was read and started, what is left, what has been
/// marked, and the last highlight.
- (void)fillCardFacts:(RDBook *)book {
    NSTimeInterval now = [[NSDate date] timeIntervalSince1970];
    NSInteger zone = [[NSTimeZone localTimeZone] secondsFromGMTForDate:[NSDate date]];
    NSMutableArray *lines = [NSMutableArray array];
    [lines
        addObject:[@"Last read " stringByAppendingString:[[RDLibraryQuery relativeDate:book.lastRead
                                                                                   now:now
                                                                        secondsFromGMT:zone]
                                                             lowercaseString]]];
    NSString *left = [RDLibraryQuery remainingForPlace:book.place];
    if (left)
        [lines addObject:left];
    NSString *quote = nil;
    RDAnnotationStore *store =
        [RDAnnotationStore storeAtPath:[self.library annotationsPathForBook:book] error:NULL];
    if (store) {
        NSUInteger notes = store.pins.count;
        RDHighlight *last = nil;
        for (RDHighlight *highlight in store.highlights) {
            if (highlight.note.length)
                notes++;
            if (!last || highlight.created >= last.created)
                last = highlight;
        }
        [lines addObjectsFromArray:[RDLibraryQuery markLinesWithHighlights:store.highlights.count
                                                                     notes:notes
                                                                 bookmarks:store.bookmarks.count]];
        NSString *excerpt = [RDLibraryQuery excerptOfText:last.quote maxLength:120];
        if (excerpt.length)
            quote = [NSString stringWithFormat:@"\u201c%@\u201d", excerpt];
    }
    [lines addObject:[@"Started " stringByAppendingString:[[RDLibraryQuery relativeDate:book.added
                                                                                    now:now
                                                                         secondsFromGMT:zone]
                                                              lowercaseString]]];
    if (lines.count > 4)
        [lines removeObjectsInRange:NSMakeRange(4, lines.count - 4)];
    [self.header setFeaturedLines:lines quote:quote];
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
            [(RDLibraryCollectionView *)self.collectionView moveContentTo:CGPointMake(0, -height)];
    }
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    if (RDCompact()) {
        // Clear of the status bar, and of the notch when held sideways.
        UIEdgeInsets safe = RDSafeInsets();
        safe.bottom = 0; // the books may run under the home bar
        self.collectionView.frame = UIEdgeInsetsInsetRect(self.view.bounds, safe);
    }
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

- (void)toggleViewMode {
    [UIView transitionWithView:self.header.viewModeButton
                      duration:0.2
                       options:UIViewAnimationOptionTransitionCrossDissolve
                    animations:^{
                        [self setViewMode:!self.listMode];
                    }
                    completion:nil];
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
    if (self.menu) {
        [self.menu dismiss];
        return;
    }
    [self.header.searchField resignFirstResponder];
    RDLibraryMenuView *menu = [[RDLibraryMenuView alloc] initWithTheme:[RDLibraryTheme current]];
    __weak typeof(self) weakSelf = self;
    [menu addHeading:@"Sort by"];
    NSArray *sorts = @[
        @[ @"Recently opened", @(RDLibrarySortLastRead) ], @[ @"Title A–Z", @(RDLibrarySortTitle) ],
        @[ @"Title Z–A", @(RDLibrarySortTitleDescending) ], @[ @"Author", @(RDLibrarySortAuthor) ],
        @[ @"Reading progress", @(RDLibrarySortProgress) ],
        @[ @"Date added", @(RDLibrarySortDateAdded) ]
    ];
    for (NSArray *entry in sorts) {
        RDLibrarySort value = (RDLibrarySort)[entry[1] integerValue];
        [menu addItem:entry[0]
             selected:value == self.sort
              handler:^{
                  weakSelf.sort = value;
                  [[NSUserDefaults standardUserDefaults] setInteger:value forKey:kSortKey];
                  [weakSelf reload];
              }];
    }
    [menu addHeading:@"Show"];
    NSArray *filters = @[
        @[ @"All books", @(RDLibraryFilterAll) ],
        @[ @"Currently reading", @(RDLibraryFilterReading) ],
        @[ @"Not started", @(RDLibraryFilterNotStarted) ],
        @[ @"Finished", @(RDLibraryFilterFinished) ]
    ];
    for (NSArray *entry in filters) {
        RDLibraryFilter value = (RDLibraryFilter)[entry[1] integerValue];
        [menu addItem:entry[0]
             selected:value == self.filter
              handler:^{
                  weakSelf.filter = value;
                  [[NSUserDefaults standardUserDefaults] setInteger:value forKey:kFilterKey];
                  [weakSelf reload];
              }];
    }
    UIView *container = self.navigationController.view;
    [menu showInView:container
               below:[container convertRect:self.header.filterButton.bounds
                                   fromView:self.header.filterButton]];
    self.menu = menu;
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
                             done:^(UIImage *cover) {
                                 if ([cell.bookIdentifier isEqualToString:book.identifier])
                                     cell.coverView.image = cover;
                             }];
        return cell;
    }
    RDBookCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"grid"
                                                                 forIndexPath:indexPath];
    [cell configureWithBook:book theme:theme];
    [self.covers coverForBook:book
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

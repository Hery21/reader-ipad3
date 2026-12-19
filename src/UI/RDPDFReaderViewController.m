#import "RDPDFReaderViewController.h"
#import "RDAnnotationStore.h"
#import "RDAnnotationsViewController.h"
#import "RDNoteViewController.h"
#import "RDPDFDrawPlan.h"
#import "RDPDFLayout.h"
#import "RDPDFPagesViewController.h"
#import "RDPDFRender.h"
#import <QuartzCore/QuartzCore.h>

static const CGFloat kPageSpacing = 12;

@interface RDPDFReaderViewController ()
@property (nonatomic, strong) RDLibrary *library;
@property (nonatomic, strong) RDBook *book;
@property (nonatomic) CGPDFDocumentRef document;
@property (nonatomic, copy) NSArray *pageSizes; // [width, height] per page
@property (nonatomic, strong) RDPDFLayout *layout;
@property (nonatomic, strong) RDAnnotationStore *store;
@property (nonatomic, strong) UIScrollView *scrollView;
@property (nonatomic, strong) UIView *contentView;
@property (nonatomic, strong) NSMutableDictionary *pageViews; // page -> UIImageView on screen
@property (nonatomic, strong) NSCache *pictures;              // page -> UIImage for this width
@property (nonatomic, strong) dispatch_queue_t renderQueue;
@property (nonatomic) BOOL rendering;
@property (nonatomic, strong)
    NSMutableDictionary *fastSeconds;          // page -> how long its 1x drawing took
@property (nonatomic) NSUInteger visibleCount; // the first of `wanted` that are on screen
@property (nonatomic, copy) NSArray *wanted;   // pages to draw, most wanted first
@property (nonatomic, strong) UILabel *pageLabel;
@property (nonatomic) NSUInteger currentPage;
@property (nonatomic)
    double currentFraction; // how far down the current page the top of the screen is
@property (nonatomic) BOOL opened;
/// Bumped whenever sharp zoomed-in pieces are thrown away, so a late one is not shown.
@property (nonatomic) NSUInteger detailGeneration;
@end

@implementation RDPDFReaderViewController

- (instancetype)initWithLibrary:(RDLibrary *)library book:(RDBook *)book {
    if ((self = [super init])) {
        _library = library;
        _book = book;
        _pageViews = [NSMutableDictionary dictionary];
        _pictures = [[NSCache alloc] init];
        _pictures.totalCostLimit = 80 * 1024 * 1024;
        _renderQueue = dispatch_queue_create("dev.local.reader.pdf", DISPATCH_QUEUE_SERIAL);
        _fastSeconds = [NSMutableDictionary dictionary];
        self.title = book.title;
        self.automaticallyAdjustsScrollViewInsets = NO;
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    CGPDFDocumentRelease(_document);
}

- (BOOL)prefersStatusBarHidden {
    return YES;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor colorWithWhite:0.35 alpha:1];
    NSString *path = [self.library filePathForBook:self.book];
    self.document = CGPDFDocumentCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:path]);
    NSError *error = nil;
    self.store = [RDAnnotationStore storeAtPath:[self.library annotationsPathForBook:self.book]
                                          error:&error];
    if (!self.document || !CGPDFDocumentIsUnlocked(self.document) ||
        CGPDFDocumentGetNumberOfPages(self.document) == 0 || !self.store) {
        [self showProblem:!self.store ? error.localizedDescription
                                      : @"This PDF is missing, damaged or locked with a password."];
        return;
    }
    NSMutableArray *sizes = [NSMutableArray array];
    size_t count = CGPDFDocumentGetNumberOfPages(self.document);
    for (size_t i = 1; i <= count; i++) {
        CGSize size = RDPDFPageSize(CGPDFDocumentGetPage(self.document, i));
        [sizes addObject:@[ @(size.width), @(size.height) ]];
    }
    self.pageSizes = sizes;

    self.scrollView = [[UIScrollView alloc] initWithFrame:self.view.bounds];
    self.scrollView.autoresizingMask =
        UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.scrollView.delegate = self;
    self.scrollView.minimumZoomScale = 1;
    self.scrollView.maximumZoomScale = 4;
    self.scrollView.showsHorizontalScrollIndicator = NO;
    [self.view addSubview:self.scrollView];
    self.contentView = [[UIView alloc] init];
    [self.scrollView addSubview:self.contentView];
    [self.scrollView
        addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self
                                                                     action:@selector(toggleBar)]];
    [self.scrollView addGestureRecognizer:[[UILongPressGestureRecognizer alloc]
                                              initWithTarget:self
                                                      action:@selector(handlePress:)]];

    self.pageLabel = [[UILabel alloc] init];
    self.pageLabel.font = [UIFont systemFontOfSize:12];
    self.pageLabel.textColor = [UIColor whiteColor];
    self.pageLabel.backgroundColor = [UIColor colorWithWhite:0 alpha:0.5];
    self.pageLabel.textAlignment = NSTextAlignmentCenter;
    self.pageLabel.layer.cornerRadius = 10;
    self.pageLabel.clipsToBounds = YES;
    [self.view addSubview:self.pageLabel];

    self.navigationItem.rightBarButtonItems = @[
        [[UIBarButtonItem alloc] initWithTitle:@"Go to Page"
                                         style:UIBarButtonItemStylePlain
                                        target:self
                                        action:@selector(askForPage)],
        [[UIBarButtonItem alloc] initWithTitle:@"Pages"
                                         style:UIBarButtonItemStylePlain
                                        target:self
                                        action:@selector(showPages)],
        [[UIBarButtonItem alloc] initWithTitle:@"Bookmark"
                                         style:UIBarButtonItemStylePlain
                                        target:self
                                        action:@selector(toggleBookmark)],
        [[UIBarButtonItem alloc] initWithTitle:@"Notes"
                                         style:UIBarButtonItemStylePlain
                                        target:self
                                        action:@selector(showNotes)]
    ];

    RDLocation *saved = self.store.position;
    if (saved && saved.spineIndex < count) {
        self.currentPage = saved.spineIndex;
        self.currentFraction = MIN(saved.offset, (NSUInteger)1000) / 1000.0;
    }
    self.opened = YES;
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(saveNow)
                                                 name:UIApplicationWillResignActiveNotification
                                               object:nil];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.navigationController setNavigationBarHidden:YES animated:animated];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [self.navigationController setNavigationBarHidden:NO animated:animated];
    [self saveNow];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    if (!self.opened)
        return;
    CGFloat width = self.view.bounds.size.width;
    if (!self.layout || self.contentView.bounds.size.width != width)
        [self layOutForWidth:width];
    self.pageLabel.frame =
        CGRectMake((width - 120) / 2, self.view.bounds.size.height - 34, 120, 22);
}

- (void)showProblem:(NSString *)problem {
    UIAlertController *alert =
        [UIAlertController alertControllerWithTitle:@"Cannot open this PDF"
                                            message:problem
                                     preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK"
                                              style:UIAlertActionStyleDefault
                                            handler:^(UIAlertAction *action) {
                                                [self.navigationController
                                                    popViewControllerAnimated:YES];
                                            }]];
    dispatch_async(dispatch_get_main_queue(), ^{
        [self presentViewController:alert animated:YES completion:nil];
    });
}

// ---- layout ----

/// Lays the pages out across `width` and puts the current place back on screen.
- (void)layOutForWidth:(CGFloat)width {
    // Taken first: resizing the scroll view below fires scroll events that would overwrite them.
    NSUInteger page = self.currentPage;
    double fraction = self.currentFraction;
    self.layout = [[RDPDFLayout alloc] initWithPageSizes:self.pageSizes
                                                   width:width
                                                 spacing:kPageSpacing];
    self.scrollView.zoomScale = 1;
    self.detailGeneration++; // pieces still being drawn are for the old width
    for (UIView *view in self.pageViews.allValues)
        [view removeFromSuperview];
    [self.pageViews removeAllObjects];
    [self.pictures removeAllObjects]; // drawn for another width
    self.contentView.frame = CGRectMake(0, 0, width, self.layout.totalHeight);
    self.scrollView.contentSize = self.contentView.frame.size;
    [self scrollToPage:page fraction:fraction];
}

- (void)scrollToPage:(NSUInteger)page fraction:(double)fraction {
    page = MIN(page, self.layout.pageCount - 1);
    CGFloat y = [self.layout topOfPage:page] + fraction * [self.layout heightOfPage:page];
    CGFloat maxY = MAX(0, self.scrollView.contentSize.height - self.scrollView.bounds.size.height);
    self.scrollView.contentOffset = CGPointMake(0, MIN(y * self.scrollView.zoomScale, maxY));
    [self updateVisiblePages];
}

/// Shows the pages on screen (and one either side), and decides what to draw next.
- (void)updateVisiblePages {
    CGFloat zoom = self.scrollView.zoomScale;
    CGFloat top = self.scrollView.contentOffset.y / zoom;
    CGFloat bottom = top + self.scrollView.bounds.size.height / zoom;
    NSRange visible = [self.layout pagesFrom:top to:bottom];
    if (visible.length == 0)
        return;
    self.currentPage = [self.layout pageAtY:top];
    self.currentFraction = [self.layout fractionDownPageAtY:top];
    self.pageLabel.text =
        [NSString stringWithFormat:@"%lu / %lu", (unsigned long)self.currentPage + 1,
                                   (unsigned long)self.layout.pageCount];

    NSUInteger first = visible.location > 0 ? visible.location - 1 : 0;
    NSUInteger last = MIN(NSMaxRange(visible), self.layout.pageCount - 1); // one past what shows
    for (NSNumber *page in self.pageViews.allKeys) {
        if (page.unsignedIntegerValue < first || page.unsignedIntegerValue > last) {
            [self.pageViews[page] removeFromSuperview];
            [self.pageViews removeObjectForKey:page];
        }
    }
    for (NSUInteger page = first; page <= last; page++) {
        if (self.pageViews[@(page)])
            continue;
        UIImageView *view =
            [[UIImageView alloc] initWithFrame:CGRectMake(0, [self.layout topOfPage:page],
                                                          self.contentView.bounds.size.width,
                                                          [self.layout heightOfPage:page])];
        view.backgroundColor = [UIColor whiteColor]; // a page still being drawn shows blank paper
        view.image = [self.pictures objectForKey:@(page)];
        view.userInteractionEnabled = YES; // for its pins
        [self updateRibbonOnPageView:view page:page];
        [self updatePinsOnPageView:view page:page];
        [self.contentView addSubview:view];
        self.pageViews[@(page)] = view;
    }
    // What shows first, then the page after, then the page before.
    NSMutableArray *wanted = [NSMutableArray array];
    for (NSUInteger page = visible.location; page < NSMaxRange(visible); page++)
        [wanted addObject:@(page)];
    if (NSMaxRange(visible) < self.layout.pageCount)
        [wanted addObject:@(NSMaxRange(visible))];
    if (visible.location > 0)
        [wanted addObject:@(visible.location - 1)];
    self.wanted = wanted;
    self.visibleCount = visible.length;
    [self drawNextPage];
}

// ---- drawing pages ----

/// Draws one page at a time, as RDPDFDrawPlan decides: missing pages fast, then the cheap ones on
/// screen sharp. Pages scrolled past drop out of `wanted` and are never drawn.
- (void)drawNextPage {
    if (self.rendering)
        return;
    NSMutableDictionary *drawnScales = [NSMutableDictionary dictionary];
    for (NSNumber *page in self.wanted) {
        UIImage *picture = [self.pictures objectForKey:page];
        if (picture)
            drawnScales[page] = @(picture.scale);
    }
    NSUInteger index = 0;
    double planned = 1;
    if (![RDPDFDrawPlan nextPageFromWanted:self.wanted
                              visibleCount:self.visibleCount
                               drawnScales:drawnScales
                               fastSeconds:self.fastSeconds
                                sharpScale:[UIScreen mainScreen].scale
                                      page:&index
                                     scale:&planned])
        return;
    self.rendering = YES;
    CGFloat scale = planned;
    CGSize size = CGSizeMake(self.contentView.bounds.size.width, [self.layout heightOfPage:index]);
    CGPDFDocumentRef document = CGPDFDocumentRetain(self.document); // kept alive while drawing
    __weak typeof(self) weakSelf = self;
    dispatch_async(self.renderQueue, ^{
        CFTimeInterval start = CACurrentMediaTime();
        UIImage *picture = RDRenderPDFPage(CGPDFDocumentGetPage(document, index + 1), size, scale);
        CFTimeInterval took = CACurrentMediaTime() - start;
        CGPDFDocumentRelease(document);
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf didDrawPage:index picture:picture took:took scale:scale width:size.width];
        });
    });
}

- (void)didDrawPage:(NSUInteger)page
            picture:(UIImage *)picture
               took:(CFTimeInterval)took
              scale:(CGFloat)scale
              width:(CGFloat)width {
    self.rendering = NO;
    NSLog(@"RD pdf: page %lu drawn at %.0fx in %.0f ms", (unsigned long)page + 1, scale,
          took * 1000);
    if (scale == 1)
        self.fastSeconds[@(page)] = @(took);
    if (width == self.contentView.bounds.size.width) { // not drawn for a width since left behind
        NSUInteger cost =
            (NSUInteger)(picture.size.width * picture.size.height * scale * scale * 4);
        [self.pictures setObject:picture forKey:@(page) cost:cost];
        UIImageView *view = self.pageViews[@(page)];
        view.image = picture;
    }
    [self drawNextPage];
}

// ---- bookmarks and pages ----

- (BOOL)isBookmarked:(NSUInteger)page {
    return [self.store bookmarksInSpine:page from:0 to:NSUIntegerMax].count > 0;
}

/// A red ribbon hanging from the top right of a bookmarked page.
- (void)updateRibbonOnPageView:(UIImageView *)view page:(NSUInteger)page {
    const NSInteger kRibbonTag = 451;
    UIView *ribbon = [view viewWithTag:kRibbonTag];
    if (![self isBookmarked:page]) {
        [ribbon removeFromSuperview];
        return;
    }
    if (ribbon)
        return;
    static UIImage *image = nil;
    if (!image) {
        UIGraphicsBeginImageContextWithOptions(CGSizeMake(22, 40), NO, 0);
        UIBezierPath *path = [UIBezierPath bezierPath];
        [path moveToPoint:CGPointMake(0, 0)];
        [path addLineToPoint:CGPointMake(22, 0)];
        [path addLineToPoint:CGPointMake(22, 40)];
        [path addLineToPoint:CGPointMake(11, 32)];
        [path addLineToPoint:CGPointMake(0, 40)];
        [path closePath];
        [[UIColor colorWithRed:0.85 green:0.25 blue:0.25 alpha:1] setFill];
        [path fill];
        image = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
    }
    UIImageView *mark = [[UIImageView alloc] initWithImage:image];
    mark.tag = kRibbonTag;
    mark.frame = CGRectMake(view.bounds.size.width - 56, 0, 22, 40);
    mark.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
    [view addSubview:mark];
}

- (void)toggleBookmark {
    NSUInteger page = self.currentPage;
    NSArray *marks = [self.store bookmarksInSpine:page from:0 to:NSUIntegerMax];
    if (marks.count) {
        for (RDBookmark *mark in marks)
            [self.store removeBookmarkWithIdentifier:mark.identifier];
    } else {
        [self.store addBookmarkAtLocation:[RDLocation locationWithSpineIndex:page offset:0]
                                    label:nil];
    }
    NSError *error = nil;
    if (![self.store save:&error])
        NSLog(@"RD could not save bookmarks: %@", error);
    UIImageView *view = self.pageViews[@(page)];
    if (view)
        [self updateRibbonOnPageView:view page:page];
}

// ---- note pins ----

static const NSInteger kPinTag = 452;

/// Puts a button on the page for each of its pins, where it was placed.
- (void)updatePinsOnPageView:(UIImageView *)view page:(NSUInteger)page {
    for (UIView *subview in view.subviews)
        if (subview.tag == kPinTag)
            [subview removeFromSuperview];
    for (RDPin *pin in [self.store pinsOnPage:page]) {
        UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
        button.tag = kPinTag;
        button.accessibilityIdentifier = pin.identifier;
        button.frame = CGRectMake(pin.x * view.bounds.size.width - 14,
                                  pin.y * view.bounds.size.height - 14, 28, 28);
        button.autoresizingMask =
            UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin |
            UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleBottomMargin;
        button.backgroundColor = [UIColor colorWithRed:1 green:0.82 blue:0.2 alpha:0.95];
        button.layer.cornerRadius = 14;
        button.layer.borderColor = [UIColor colorWithWhite:0.3 alpha:0.6].CGColor;
        button.layer.borderWidth = 1;
        [button setTitle:@"✎" forState:UIControlStateNormal];
        [button setTitleColor:[UIColor colorWithWhite:0.15 alpha:1] forState:UIControlStateNormal];
        [button addTarget:self
                      action:@selector(pinTapped:)
            forControlEvents:UIControlEventTouchUpInside];
        [view addSubview:button];
    }
}

- (void)refreshPage:(NSUInteger)page {
    UIImageView *view = self.pageViews[@(page)];
    if (view) {
        [self updatePinsOnPageView:view page:page];
        [self updateRibbonOnPageView:view page:page];
    }
}

- (void)saveMarks {
    NSError *error = nil;
    if (![self.store save:&error])
        NSLog(@"RD could not save bookmarks and pins: %@", error);
}

/// Holding a spot on a page pins a note there.
- (void)handlePress:(UILongPressGestureRecognizer *)press {
    if (press.state != UIGestureRecognizerStateBegan)
        return;
    CGPoint point = [press locationInView:self.contentView];
    NSUInteger page = [self.layout pageAtY:point.y];
    double top = [self.layout topOfPage:page], height = [self.layout heightOfPage:page];
    if (point.y > top + height)
        return; // in the gap between pages
    double x = point.x / self.contentView.bounds.size.width, y = (point.y - top) / height;
    __weak typeof(self) weakSelf = self;
    [self
        editNoteTitled:[NSString stringWithFormat:@"Page %lu", (unsigned long)page + 1]
                  text:@""
                onSave:^(NSString *text) {
                    if (![text
                             stringByTrimmingCharactersInSet:[NSCharacterSet
                                                                 whitespaceAndNewlineCharacterSet]]
                             .length)
                        return;
                    [weakSelf.store addPinOnPage:page x:x y:y text:text];
                    [weakSelf saveMarks];
                    [weakSelf refreshPage:page];
                }];
}

- (void)pinTapped:(UIButton *)button {
    RDPin *pin = nil;
    for (RDPin *candidate in self.store.pins)
        if ([candidate.identifier isEqualToString:button.accessibilityIdentifier])
            pin = candidate;
    if (!pin)
        return;
    NSString *identifier = pin.identifier;
    NSUInteger page = pin.page;
    __weak typeof(self) weakSelf = self;
    [self
        editNoteTitled:[NSString stringWithFormat:@"Page %lu", (unsigned long)page + 1]
                  text:pin.text
                onSave:^(NSString *text) {
                    // An emptied note takes its pin away.
                    if ([text stringByTrimmingCharactersInSet:[NSCharacterSet
                                                                  whitespaceAndNewlineCharacterSet]]
                            .length)
                        [weakSelf.store setText:text forPinWithIdentifier:identifier];
                    else
                        [weakSelf.store removePinWithIdentifier:identifier];
                    [weakSelf saveMarks];
                    [weakSelf refreshPage:page];
                }];
}

- (void)editNoteTitled:(NSString *)title text:(NSString *)text onSave:(void (^)(NSString *))onSave {
    RDNoteViewController *editor = [[RDNoteViewController alloc] initWithQuote:title
                                                                          note:text
                                                                        onSave:onSave];
    UINavigationController *navigation =
        [[UINavigationController alloc] initWithRootViewController:editor];
    navigation.modalPresentationStyle = UIModalPresentationFormSheet;
    [self presentViewController:navigation animated:YES completion:nil];
}

- (void)showNotes {
    __weak typeof(self) weakSelf = self;
    RDAnnotationsViewController *list =
        [[RDAnnotationsViewController alloc] initWithAnnotations:self.store.pdfMarksInPageOrder
            contents:nil
            onSelect:^(RDLocation *location) {
                // A pin's place is how far down its page it is; show a little above it.
                double fraction = MAX(0, location.offset / 1000.0 - 0.1);
                [weakSelf scrollToPage:location.spineIndex fraction:fraction];
                [weakSelf saveNow];
            }
            onDelete:^(id mark) {
                NSUInteger page = 0;
                if ([mark isKindOfClass:[RDPin class]]) {
                    page = [(RDPin *)mark page];
                    [weakSelf.store removePinWithIdentifier:[mark identifier]];
                } else {
                    page = [(RDBookmark *)mark location].spineIndex;
                    [weakSelf.store removeBookmarkWithIdentifier:[mark identifier]];
                }
                [weakSelf saveMarks];
                [weakSelf refreshPage:page];
            }];
    UINavigationController *navigation =
        [[UINavigationController alloc] initWithRootViewController:list];
    navigation.modalPresentationStyle = UIModalPresentationFormSheet;
    [self presentViewController:navigation animated:YES completion:nil];
}

- (void)showPages {
    __weak typeof(self) weakSelf = self;
    NSMutableIndexSet *bookmarked = [NSMutableIndexSet indexSet];
    for (RDBookmark *mark in self.store.bookmarks)
        [bookmarked addIndex:mark.location.spineIndex];
    RDPDFPagesViewController *pages = [[RDPDFPagesViewController alloc]
        initWithDocument:self.document
                   queue:self.renderQueue
             currentPage:self.currentPage
              bookmarked:bookmarked
                onSelect:^(NSUInteger page) {
                    [weakSelf.navigationController popToViewController:weakSelf animated:YES];
                    [weakSelf scrollToPage:page fraction:0];
                    [weakSelf saveNow];
                }];
    [self.navigationController pushViewController:pages animated:YES];
}

// ---- scrolling, zoom, taps ----

- (void)scrollViewDidScroll:(UIScrollView *)scrollView {
    [self updateVisiblePages];
}

- (UIView *)viewForZoomingInScrollView:(UIScrollView *)scrollView {
    return self.contentView;
}

- (void)scrollViewWillBeginZooming:(UIScrollView *)scrollView withView:(UIView *)view {
    [self removeDetails];
}

- (void)scrollViewDidEndZooming:(UIScrollView *)scrollView
                       withView:(UIView *)view
                        atScale:(CGFloat)scale {
    [self drawDetail];
}

- (void)scrollViewDidEndDecelerating:(UIScrollView *)scrollView {
    [self saveNow];
    [self drawDetail];
}

- (void)scrollViewDidEndDragging:(UIScrollView *)scrollView willDecelerate:(BOOL)decelerate {
    if (!decelerate) {
        [self saveNow];
        [self drawDetail];
    }
}

// ---- sharp pieces when zoomed in ----

static const NSInteger kDetailTag = 453;

- (void)removeDetails {
    self.detailGeneration++;
    for (UIView *view in self.pageViews.allValues)
        [[view viewWithTag:kDetailTag] removeFromSuperview];
}

/// When zoomed in, draws just the part of each page on screen at the zoomed sharpness and lays it
/// over the page picture. About one screen of pixels, whatever the zoom.
- (void)drawDetail {
    [self removeDetails];
    CGFloat zoom = self.scrollView.zoomScale;
    if (zoom < 1.05)
        return;
    NSUInteger generation = self.detailGeneration;
    CGRect band = CGRectMake(
        self.scrollView.contentOffset.x / zoom, self.scrollView.contentOffset.y / zoom,
        self.scrollView.bounds.size.width / zoom, self.scrollView.bounds.size.height / zoom);
    NSRange pages = [self.layout pagesFrom:CGRectGetMinY(band) to:CGRectGetMaxY(band)];
    CGFloat width = self.contentView.bounds.size.width;
    CGFloat scale = zoom * [UIScreen mainScreen].scale;
    for (NSUInteger page = pages.location; page < NSMaxRange(pages); page++) {
        CGFloat top = [self.layout topOfPage:page];
        CGSize size = CGSizeMake(width, [self.layout heightOfPage:page]);
        CGRect region = CGRectIntegral(CGRectIntersection(
            CGRectOffset(band, 0, -top), CGRectMake(0, 0, size.width, size.height)));
        if (CGRectIsEmpty(region))
            continue;
        CGPDFDocumentRef document = CGPDFDocumentRetain(self.document);
        __weak typeof(self) weakSelf = self;
        dispatch_async(self.renderQueue, ^{
            UIImage *piece = RDRenderPDFPageRegion(CGPDFDocumentGetPage(document, page + 1), size,
                                                   region, scale);
            CGPDFDocumentRelease(document);
            dispatch_async(dispatch_get_main_queue(), ^{
                [weakSelf showDetail:piece page:page region:region generation:generation];
            });
        });
    }
}

- (void)showDetail:(UIImage *)piece
              page:(NSUInteger)page
            region:(CGRect)region
        generation:(NSUInteger)generation {
    UIImageView *view = self.pageViews[@(page)];
    if (generation != self.detailGeneration || !view)
        return;
    UIImageView *detail = [[UIImageView alloc] initWithImage:piece];
    detail.frame = region;
    detail.tag = kDetailTag;
    [view insertSubview:detail atIndex:0]; // under the pins and the ribbon
}

- (void)toggleBar {
    [self.navigationController setNavigationBarHidden:!self.navigationController.navigationBarHidden
                                             animated:YES];
}

- (void)askForPage {
    UIAlertController *alert = [UIAlertController
        alertControllerWithTitle:@"Go to Page"
                         message:[NSString stringWithFormat:@"1 to %lu",
                                                            (unsigned long)self.layout.pageCount]
                  preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.keyboardType = UIKeyboardTypeNumberPad;
        field.text = [NSString stringWithFormat:@"%lu", (unsigned long)self.currentPage + 1];
    }];
    __weak typeof(self) weakSelf = self;
    __weak UIAlertController *weakAlert = alert;
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel"
                                              style:UIAlertActionStyleCancel
                                            handler:nil]];
    [alert addAction:[UIAlertAction
                         actionWithTitle:@"Go"
                                   style:UIAlertActionStyleDefault
                                 handler:^(UIAlertAction *action) {
                                     NSInteger number =
                                         weakAlert.textFields.firstObject.text.integerValue;
                                     if (number < 1)
                                         return;
                                     [weakSelf scrollToPage:(NSUInteger)number - 1 fraction:0];
                                     [weakSelf saveNow];
                                 }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)viewWillTransitionToSize:(CGSize)size
       withTransitionCoordinator:(id<UIViewControllerTransitionCoordinator>)coordinator {
    [super viewWillTransitionToSize:size withTransitionCoordinator:coordinator];
    // The page and place on it stay; viewDidLayoutSubviews lays out for the new width.
    NSUInteger page = self.currentPage;
    double fraction = self.currentFraction;
    [coordinator
        animateAlongsideTransition:nil
                        completion:^(id<UIViewControllerTransitionCoordinatorContext> context) {
                            [self scrollToPage:page fraction:fraction];
                        }];
}

// ---- saving ----

- (void)saveNow {
    if (!self.opened || !self.layout)
        return;
    self.store.position =
        [RDLocation locationWithSpineIndex:self.currentPage
                                    offset:(NSUInteger)(self.currentFraction * 1000)];
    NSError *error = nil;
    if (![self.store save:&error])
        NSLog(@"RD could not save the reading position: %@", error);
    double progress = (self.currentPage + self.currentFraction) / self.layout.pageCount;
    [self.library recordReadingOfBook:self.book
                             progress:progress
                                   at:[[NSDate date] timeIntervalSince1970]];
    if (![self.library save:&error])
        NSLog(@"RD could not save the library: %@", error);
}

@end

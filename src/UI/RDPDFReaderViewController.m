#import "RDPDFReaderViewController.h"
#import "RDAnnotationStore.h"
#import "RDPDFLayout.h"
#import <QuartzCore/QuartzCore.h>

static const CGFloat kPageSpacing = 12;
/// A page that takes longer than this to draw at retina sharpness switches the book to 1x.
static const CFTimeInterval kSlowPage = 0.4;

/// The size a page shows at, in points, after its rotation.
static CGSize PageSize(CGPDFPageRef page) {
    CGRect box = CGPDFPageGetBoxRect(page, kCGPDFCropBox);
    int rotation = CGPDFPageGetRotationAngle(page) % 180;
    return rotation ? CGSizeMake(box.size.height, box.size.width) : box.size;
}

/// Draws `page` whole into a picture `size` points across, at `scale`, on a white background.
static UIImage *RenderPage(CGPDFPageRef page, CGSize size, CGFloat scale) {
    CGSize pageSize = PageSize(page);
    UIGraphicsBeginImageContextWithOptions(size, YES, scale);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSetFillColorWithColor(context, [UIColor whiteColor].CGColor);
    CGContextFillRect(context, CGRectMake(0, 0, size.width, size.height));
    CGContextTranslateCTM(context, 0, size.height);
    CGContextScaleCTM(context, 1, -1);
    CGContextScaleCTM(context, size.width / pageSize.width, size.height / pageSize.height);
    // At its own size the drawing transform only handles the page's rotation and offset; the
    // scale above makes it fill the picture (the transform alone never scales up).
    CGContextConcatCTM(context, CGPDFPageGetDrawingTransform(
                                    page, kCGPDFCropBox,
                                    CGRectMake(0, 0, pageSize.width, pageSize.height), 0, true));
    CGContextSetInterpolationQuality(context, kCGInterpolationHigh);
    CGContextDrawPDFPage(context, page);
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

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
@property (nonatomic) CGFloat renderScale;
@property (nonatomic, copy) NSArray *wanted; // pages to draw, most wanted first
@property (nonatomic, strong) UILabel *pageLabel;
@property (nonatomic) NSUInteger currentPage;
@property (nonatomic)
    double currentFraction; // how far down the current page the top of the screen is
@property (nonatomic) BOOL opened;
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
        _renderScale = [UIScreen mainScreen].scale;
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
        CGSize size = PageSize(CGPDFDocumentGetPage(self.document, i));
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

    self.pageLabel = [[UILabel alloc] init];
    self.pageLabel.font = [UIFont systemFontOfSize:12];
    self.pageLabel.textColor = [UIColor whiteColor];
    self.pageLabel.backgroundColor = [UIColor colorWithWhite:0 alpha:0.5];
    self.pageLabel.textAlignment = NSTextAlignmentCenter;
    self.pageLabel.layer.cornerRadius = 10;
    self.pageLabel.clipsToBounds = YES;
    [self.view addSubview:self.pageLabel];

    self.navigationItem.rightBarButtonItem =
        [[UIBarButtonItem alloc] initWithTitle:@"Go to Page"
                                         style:UIBarButtonItemStylePlain
                                        target:self
                                        action:@selector(askForPage)];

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
    [self drawNextPage];
}

// ---- drawing pages ----

/// Draws the most wanted page that has no picture yet, one at a time. Pages scrolled past drop out
/// of `wanted` and are never drawn.
- (void)drawNextPage {
    if (self.rendering)
        return;
    NSNumber *next = nil;
    for (NSNumber *page in self.wanted)
        if (![self.pictures objectForKey:page]) {
            next = page;
            break;
        }
    if (!next)
        return;
    self.rendering = YES;
    NSUInteger index = next.unsignedIntegerValue;
    CGSize size = CGSizeMake(self.contentView.bounds.size.width, [self.layout heightOfPage:index]);
    CGFloat scale = self.renderScale;
    CGPDFDocumentRef document = CGPDFDocumentRetain(self.document); // kept alive while drawing
    __weak typeof(self) weakSelf = self;
    dispatch_async(self.renderQueue, ^{
        CFTimeInterval start = CACurrentMediaTime();
        UIImage *picture = RenderPage(CGPDFDocumentGetPage(document, index + 1), size, scale);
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
    if (scale > 1 && took > kSlowPage) {
        self.renderScale = 1;
        NSLog(@"RD pdf: pages are slow to draw, using 1x from now on");
    }
    if (width == self.contentView.bounds.size.width) { // not drawn for a width since left behind
        NSUInteger cost =
            (NSUInteger)(picture.size.width * picture.size.height * scale * scale * 4);
        [self.pictures setObject:picture forKey:@(page) cost:cost];
        UIImageView *view = self.pageViews[@(page)];
        view.image = picture;
    }
    [self drawNextPage];
}

// ---- scrolling, zoom, taps ----

- (void)scrollViewDidScroll:(UIScrollView *)scrollView {
    [self updateVisiblePages];
}

- (UIView *)viewForZoomingInScrollView:(UIScrollView *)scrollView {
    return self.contentView;
}

- (void)scrollViewDidEndDecelerating:(UIScrollView *)scrollView {
    [self saveNow];
}

- (void)scrollViewDidEndDragging:(UIScrollView *)scrollView willDecelerate:(BOOL)decelerate {
    if (!decelerate)
        [self saveNow];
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

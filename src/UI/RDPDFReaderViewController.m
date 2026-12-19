#import "RDPDFReaderViewController.h"
#import "RDAnnotationStore.h"
#import "RDAnnotationsViewController.h"
#import "RDContentsViewController.h"
#import "RDLibraryIcons.h"
#import "RDLibraryQuery.h"
#import "RDLibraryTheme.h"
#import "RDNoteCallout.h"
#import "RDNoteViewController.h"
#import "RDPDFDocument.h"
#import "RDPDFDrawPlan.h"
#import "RDPDFLayout.h"
#import "RDPDFMarkupView.h"
#import "RDPDFPagesViewController.h"
#import "RDPageScrubber.h"
#import "RDReaderBar.h"
#import "RDReaderSettings.h"
#import "RDSelectionHandles.h"
#import "RDSelectionMenu.h"
#import "RDSettingsPanel.h"
#import "RDSheet.h"
#import "RDTextPageView.h"
#import <QuartzCore/QuartzCore.h>

static const CGFloat kPageSpacing = 12;
static NSString *const kSettingsKey = @"RDReaderSettings"; // shared with the EPUB reader
static const CGFloat kTurnZone = 0.2;
static const NSInteger kDetailTag = 453; // a sharp zoomed-in piece laid over a page
static const NSInteger kMarkupTag = 454; // highlights and selection laid over a page
static const CGFloat kCorner = 6;        // the rounded corners of a page sheet

static UIColor *ColorFromRGB(unsigned rgb) {
    return [RDLibraryTheme colorFromHex:rgb];
}

/// The back of a page, seen as it curls over: plain paper in the theme's colour.
@interface RDPDFBackController : UIViewController
@property (nonatomic) NSUInteger page; // the page whose back this is
@property (nonatomic) unsigned paperRGB;
@end

@implementation RDPDFBackController
- (void)loadView {
    self.view = [[UIView alloc] initWithFrame:[UIScreen mainScreen].bounds];
    self.view.backgroundColor = [RDLibraryTheme colorFromHex:self.paperRGB];
}
@end

/// One page of a PDF on its own, fitted to the screen, pinch to zoom: what the pager turns.
@interface RDPDFPageController : UIViewController <UIScrollViewDelegate>
@property (nonatomic) NSUInteger page;
@property (nonatomic) CGSize pageSize; // in PDF points
@property (nonatomic, strong) UIScrollView *zoomer;
@property (nonatomic, strong) UIImageView *paper;
/// Told when the page is zoomed in or out (YES = zoomed in), when zooming starts, and when zooming
/// or scrolling has come to rest.
@property (nonatomic, copy) void (^zoomChanged)(RDPDFPageController *, BOOL);
@property (nonatomic, copy) void (^settled)(RDPDFPageController *);
/// Bumped to throw away a sharp piece still being drawn.
@property (nonatomic) NSUInteger detailGeneration;
@end

@implementation RDPDFPageController

- (void)loadView {
    self.view = [[UIView alloc] initWithFrame:[UIScreen mainScreen].bounds];
    self.zoomer = [[UIScrollView alloc] initWithFrame:self.view.bounds];
    self.zoomer.autoresizingMask =
        UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.zoomer.minimumZoomScale = 1;
    self.zoomer.maximumZoomScale = 4;
    self.zoomer.delegate = self;
    [self.view addSubview:self.zoomer];
    self.paper = [[UIImageView alloc] init];
    self.paper.userInteractionEnabled = YES; // for its pins
    self.paper.layer.cornerRadius = kCorner; // the picture has its corners rounded itself
    self.paper.layer.borderWidth = 0.5;
    [self.zoomer addSubview:self.paper];
}

/// The theme's colours: what lies behind the page, the blank paper while it is drawn, its edge.
- (void)useBackdrop:(unsigned)backdrop paper:(unsigned)paper ink:(unsigned)ink {
    self.view.backgroundColor = ColorFromRGB(backdrop);
    self.paper.backgroundColor = ColorFromRGB(paper);
    self.paper.layer.borderColor = [ColorFromRGB(ink) colorWithAlphaComponent:0.18].CGColor;
}

/// The page's frame fitted inside `bounds`, centred.
+ (CGRect)fit:(CGSize)page in:(CGSize)bounds {
    if (page.width <= 0 || page.height <= 0)
        page = CGSizeMake(1, 1);
    CGFloat scale = MIN(bounds.width / page.width, bounds.height / page.height);
    CGFloat width = floor(page.width * scale), height = floor(page.height * scale);
    return CGRectMake(floor((bounds.width - width) / 2), floor((bounds.height - height) / 2), width,
                      height);
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    if (self.zoomer.zoomScale == 1) {
        self.paper.frame = [RDPDFPageController fit:self.pageSize in:self.zoomer.bounds.size];
        self.zoomer.contentSize = self.paper.frame.size; // zooming scales this
    }
}

- (UIView *)viewForZoomingInScrollView:(UIScrollView *)scrollView {
    return self.paper;
}

- (void)scrollViewDidZoom:(UIScrollView *)scrollView {
    // Keep a page smaller than the screen in the middle.
    CGSize bounds = scrollView.bounds.size, content = scrollView.contentSize;
    self.paper.center =
        CGPointMake(MAX(bounds.width, content.width) / 2, MAX(bounds.height, content.height) / 2);
    if (self.zoomChanged)
        self.zoomChanged(self, scrollView.zoomScale > 1.01);
}

- (void)removeDetail {
    self.detailGeneration++;
    [[self.paper viewWithTag:kDetailTag] removeFromSuperview];
}

- (void)scrollViewWillBeginZooming:(UIScrollView *)scrollView withView:(UIView *)view {
    [self removeDetail];
}

- (void)scrollViewDidEndZooming:(UIScrollView *)scrollView
                       withView:(UIView *)view
                        atScale:(CGFloat)scale {
    if (self.settled)
        self.settled(self);
}

- (void)scrollViewDidEndDecelerating:(UIScrollView *)scrollView {
    if (self.settled)
        self.settled(self);
}

- (void)scrollViewDidEndDragging:(UIScrollView *)scrollView willDecelerate:(BOOL)decelerate {
    if (!decelerate && self.settled)
        self.settled(self);
}

@end

@interface RDPDFReaderViewController ()
@property (nonatomic, strong) RDLibrary *library;
@property (nonatomic, strong) RDBook *book;
@property (nonatomic, strong) RDPDFDocument *document;
@property (nonatomic, strong) RDReaderSettings *settings;
/// Bumped when the theme changes, so a picture drawn in the old one is thrown away.
@property (nonatomic) NSUInteger themeEpoch;
@property (nonatomic) CGFloat originalBrightness;
/// Page text, read in the background: page -> RDPageText.
@property (nonatomic, strong) NSCache *texts;
@property (nonatomic, strong) NSMutableSet *textsRequested;
/// What is selected (NSNotFound for no page when nothing is), and the highlight whose menu is open.
@property (nonatomic) NSUInteger selectionPage;
@property (nonatomic) NSRange selection;
@property (nonatomic) NSRange selectionStartWord;
@property (nonatomic, strong) RDHighlight *menuHighlight;
/// The colour the selection is drawn in while highlighting (nil: the usual blue).
@property (nonatomic, strong) UIColor *selectionTint;
/// Highlighter mode: one finger drags across text to highlight it, two fingers scroll.
@property (nonatomic) BOOL highlighting;
@property (nonatomic) NSUInteger highlighterColor;
@property (nonatomic, strong) RDReaderBar *bar;
/// The floating menu over a selection or highlight, and the colour a plain Highlight uses.
@property (nonatomic, weak) RDSelectionMenu *menu;
/// The drag handles at the ends of a selection.
@property (nonatomic, strong) RDSelectionHandles *handles;
@property (nonatomic, weak) RDSettingsPanel *panel; // the Aa card, while open
@property (nonatomic) NSUInteger lastColor;
@property (nonatomic, strong) UIButton *highlighterButton;
@property (nonatomic, strong) UIButton *bookmarkButton;
@property (nonatomic, strong) NSArray<UILabel *> *edgeHints; // "‹" and "›", shown briefly
@property (nonatomic, strong) UIPanGestureRecognizer *highlighterPan;
/// The PDF's table of contents, once read (nil until then).
@property (nonatomic, copy) NSArray<RDEPUBTOCEntry *> *outline;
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
/// Shown with the top bar: drag to go to any page.
@property (nonatomic, strong) RDPageScrubber *scrubber;
@property (nonatomic) NSUInteger previewWanted; // the page the scrubber wants a picture of
@property (nonatomic) BOOL previewBusy;
/// The note bubble that is open, if any.
@property (nonatomic, weak) RDNoteCallout *callout;
/// In the column: one fixed ribbon in the corner, shown while most of a bookmarked page is on
/// screen (a ribbon on each page would float mid-screen).
@property (nonatomic, strong) UIImageView *ribbonView;
@property (nonatomic) NSUInteger currentPage;
@property (nonatomic)
    double currentFraction; // how far down the current page the top of the screen is
@property (nonatomic) BOOL opened;
/// Bumped whenever sharp zoomed-in pieces are thrown away, so a late one is not shown.
@property (nonatomic) NSUInteger detailGeneration;
/// Curl and slide: the pager (nil in the scroll), and its page controllers by page.
@property (nonatomic, strong) UIPageViewController *pager;
@property (nonatomic, strong) NSMapTable *pageControllers;
@property (nonatomic, strong) NSMutableSet *pending; // pages queued for drawing in the pager
@property (nonatomic, strong) NSArray *pagerGestures;
@property (nonatomic) BOOL pagedTurning;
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
        _pageControllers = [NSMapTable strongToWeakObjectsMapTable];
        _pending = [NSMutableSet set];
        _texts = [[NSCache alloc] init];
        _texts.countLimit = 60;
        _textsRequested = [NSMutableSet set];
        _selectionPage = NSNotFound;
        self.title = book.title;
        self.automaticallyAdjustsScrollViewInsets = NO;
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (BOOL)prefersStatusBarHidden {
    return YES;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.settings = [self savedSettings];
    self.originalBrightness = [UIScreen mainScreen].brightness;
    self.view.backgroundColor = ColorFromRGB(self.settings.theme.backdropRGB);
    NSString *path = [self.library filePathForBook:self.book];
    self.document = [RDPDFDocument openAtPath:path];
    NSError *error = nil;
    self.store = [RDAnnotationStore storeAtPath:[self.library annotationsPathForBook:self.book]
                                          error:&error];
    if (!self.document || !self.store) {
        [self showProblem:!self.store ? error.localizedDescription
                                      : @"This PDF is missing, damaged or locked with a password."];
        return;
    }
    NSMutableArray *sizes = [NSMutableArray array];
    NSUInteger count = self.document.pageCount;
    for (NSUInteger i = 0; i < count; i++) {
        CGSize size = [self.document sizeOfPage:i];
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
                                                                     action:@selector(columnTap:)]];
    [self.scrollView addGestureRecognizer:[[UILongPressGestureRecognizer alloc]
                                              initWithTarget:self
                                                      action:@selector(handlePress:)]];

    self.ribbonView = [[UIImageView alloc] initWithImage:[RDTextPageView ribbonImage]];
    self.ribbonView.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
    self.ribbonView.hidden = YES;
    [self.view addSubview:self.ribbonView];
    self.pageLabel = [[UILabel alloc] init];
    self.pageLabel.font = [UIFont systemFontOfSize:12];
    self.pageLabel.textColor = [UIColor whiteColor];
    self.pageLabel.backgroundColor = [UIColor colorWithWhite:0 alpha:0.5];
    self.pageLabel.textAlignment = NSTextAlignmentCenter;
    self.pageLabel.layer.cornerRadius = 10;
    self.pageLabel.clipsToBounds = YES;
    [self.view addSubview:self.pageLabel];
    [self setUpScrubber];

    self.highlighterPan =
        [[UIPanGestureRecognizer alloc] initWithTarget:self
                                                action:@selector(handleHighlighterPan:)];
    self.highlighterPan.enabled = NO;
    self.highlighterPan.maximumNumberOfTouches = 1; // two fingers scroll
    [self.scrollView addGestureRecognizer:self.highlighterPan];
    [self buildBar];
    [self setUpHandles];

    NSInteger colour =
        [[NSUserDefaults standardUserDefaults] integerForKey:@"RDLastHighlightColor"];
    self.lastColor = colour >= 0 && colour < 5 ? (NSUInteger)colour : 0;

    RDLocation *saved = self.store.position;
    if (saved && saved.spineIndex < count) {
        self.currentPage = saved.spineIndex;
        self.currentFraction = MIN(saved.offset, (NSUInteger)1000) / 1000.0;
    }
    UITapGestureRecognizer *tap =
        [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(pagedTap:)];
    UILongPressGestureRecognizer *press =
        [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(handlePress:)];
    self.pagerGestures = @[ tap, press ];
    self.opened = YES;
    [self refreshBarForPage:self.currentPage];
    [self buildForTurn:self.settings.pageTurn];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(saveNow)
                                                 name:UIApplicationWillResignActiveNotification
                                               object:nil];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self setBarHidden:YES animated:animated];
    if (self.settings.brightness >= 0)
        [UIScreen mainScreen].brightness = self.settings.brightness;
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [UIScreen mainScreen].brightness = self.originalBrightness;
    [self saveNow];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    if (!self.opened)
        return;
    CGFloat width = self.view.bounds.size.width;
    if (self.pager) {
        if (self.pager.viewControllers.count == 0)
            [self showPagedPage:self.currentPage];
    } else if (!self.layout || self.contentView.bounds.size.width != width) {
        [self layOutForWidth:width];
    }
    self.ribbonView.frame = CGRectMake(width - 72, 0, 40, 60);
    self.pageLabel.frame =
        CGRectMake((width - 120) / 2, self.view.bounds.size.height - 34, 120, 22);
    [self layOutScrubber];
    UILabel *left = self.edgeHints.firstObject, *right = self.edgeHints.lastObject;
    left.frame = CGRectMake(4, self.view.bounds.size.height / 2 - 40, 36, 80);
    right.frame = CGRectMake(width - 40, self.view.bounds.size.height / 2 - 40, 36, 80);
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
    if (self.pager) {
        [self showPagedPage:page];
        return;
    }
    page = MIN(page, self.layout.pageCount - 1);
    CGFloat y = [self.layout topOfPage:page] + fraction * [self.layout heightOfPage:page];
    CGFloat maxY = MAX(0, self.scrollView.contentSize.height - self.scrollView.bounds.size.height);
    self.scrollView.contentOffset = CGPointMake(0, MIN(y * self.scrollView.zoomScale, maxY));
    [self updateVisiblePages];
}

/// Shows the pages on screen (and one either side), and decides what to draw next.
- (void)updateVisiblePages {
    if (self.pager)
        return;
    CGFloat zoom = self.scrollView.zoomScale;
    CGFloat top = self.scrollView.contentOffset.y / zoom;
    CGFloat bottom = top + self.scrollView.bounds.size.height / zoom;
    NSRange visible = [self.layout pagesFrom:top to:bottom];
    if (visible.length == 0)
        return;
    self.currentPage = [self.layout pageAtY:top];
    self.currentFraction = [self.layout fractionDownPageAtY:top];
    self.scrubber.page = self.currentPage;
    self.pageLabel.text =
        [NSString stringWithFormat:@"%lu / %lu", (unsigned long)self.currentPage + 1,
                                   (unsigned long)self.layout.pageCount];

    [self updateRibbon];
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
        [self styleSheet:view];
        view.image = [self.pictures objectForKey:@(page)];
        view.userInteractionEnabled = YES; // for its pins
        [self attachMarkupToView:view page:page];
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
    RDPDFDocument *document = self.document;
    RDReaderTheme *theme = self.settings.theme;
    NSUInteger epoch = self.themeEpoch;
    __weak typeof(self) weakSelf = self;
    dispatch_async(self.renderQueue, ^{
        CFTimeInterval start = CACurrentMediaTime();
        UIImage *picture = [document imageOfPage:index
                                            size:size
                                           scale:scale
                                             ink:theme.inkRGB
                                           paper:theme.paperRGB
                                          corner:kCorner];
        CFTimeInterval took = CACurrentMediaTime() - start;
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf didDrawPage:index
                          picture:picture
                             took:took
                            scale:scale
                            width:size.width
                            epoch:epoch];
        });
    });
}

/// Blank paper, for a page that could not be drawn (so it is not tried again and again).
- (UIImage *)blankPageOfSize:(CGSize)size {
    UIGraphicsBeginImageContextWithOptions(size, YES, 1);
    [ColorFromRGB(self.settings.theme.paperRGB) setFill];
    UIRectFill(CGRectMake(0, 0, size.width, size.height));
    UIImage *blank = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return blank;
}

/// A page on screen as a sheet: the theme's paper, rounded corners, a hairline edge.
- (void)styleSheet:(UIView *)view {
    RDReaderTheme *theme = self.settings.theme;
    view.backgroundColor = ColorFromRGB(theme.paperRGB);
    view.layer.cornerRadius = kCorner;
    view.layer.borderWidth = 0.5;
    view.layer.borderColor = [ColorFromRGB(theme.inkRGB) colorWithAlphaComponent:0.18].CGColor;
}

- (void)didDrawPage:(NSUInteger)page
            picture:(UIImage *)picture
               took:(CFTimeInterval)took
              scale:(CGFloat)scale
              width:(CGFloat)width
              epoch:(NSUInteger)epoch {
    self.rendering = NO;
    if (epoch != self.themeEpoch) { // drawn in a theme that is gone
        [self drawNextPage];
        return;
    }
    if (!picture)
        picture = [self blankPageOfSize:CGSizeMake(width, [self.layout heightOfPage:page])];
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
    if (!self.pager || ![self isBookmarked:page]) { // the column has its own fixed ribbon
        [ribbon removeFromSuperview];
        return;
    }
    if (ribbon)
        return;
    UIImageView *mark = [[UIImageView alloc] initWithImage:[RDTextPageView ribbonImage]];
    mark.tag = kRibbonTag;
    mark.frame = CGRectMake(view.bounds.size.width - 72, 0, 40, 60);
    mark.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
    [view addSubview:mark];
}

/// The page most on screen in the column (the current one when paged), and whether most of it is
/// shown: at least half of it, or half the screen when the page is taller than that (zoomed in).
- (NSUInteger)mostVisiblePage:(BOOL *)mostlyShown {
    *mostlyShown = YES;
    if (self.pager || !self.layout)
        return self.currentPage;
    CGFloat zoom = self.scrollView.zoomScale, top = self.scrollView.contentOffset.y / zoom;
    CGFloat bottom = top + self.scrollView.bounds.size.height / zoom;
    NSRange visible = [self.layout pagesFrom:top to:bottom];
    NSUInteger best = self.currentPage;
    CGFloat bestShown = 0, bestHeight = 1;
    for (NSUInteger page = visible.location; page < NSMaxRange(visible); page++) {
        CGFloat pageTop = [self.layout topOfPage:page], height = [self.layout heightOfPage:page];
        CGFloat shown = MIN(bottom, pageTop + height) - MAX(top, pageTop);
        if (shown > bestShown) {
            best = page;
            bestShown = shown;
            bestHeight = height;
        }
    }
    *mostlyShown = bestShown >= MIN(bestHeight, bottom - top) / 2;
    return best;
}

- (void)updateRibbon {
    BOOL mostly;
    NSUInteger page = [self mostVisiblePage:&mostly];
    self.ribbonView.hidden = self.pager || !mostly || ![self isBookmarked:page];
    [self refreshBarForPage:page];
}

- (void)toggleBookmark {
    BOOL mostly;
    NSUInteger page = [self mostVisiblePage:&mostly];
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
    [self refreshPage:page];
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
    [self updateRibbon];
    UIImageView *view =
        self.pager ? [[self.pageControllers objectForKey:@(page)] paper] : self.pageViews[@(page)];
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

/// Holding a word selects it (drag to take in more words); holding anywhere else pins a note there.
- (void)handlePress:(UILongPressGestureRecognizer *)press {
    switch (press.state) {
    case UIGestureRecognizerStateBegan:
        [self pressBegan:press];
        break;
    case UIGestureRecognizerStateChanged:
        if (self.selectionPage != NSNotFound)
            [self extendSelectionTo:[press locationInView:[self markupOfPage:self.selectionPage]]];
        break;
    case UIGestureRecognizerStateEnded:
        if (self.selectionPage != NSNotFound) {
            NSRange range = [self trimmedSelection];
            if (range.length) {
                [self showMenuOnPage:self.selectionPage range:range];
                [self showHandles];
            } else
                [self clearSelection];
        }
        break;
    case UIGestureRecognizerStateCancelled:
    case UIGestureRecognizerStateFailed:
        [self clearSelection];
        break;
    default:
        break;
    }
}

- (void)pressBegan:(UILongPressGestureRecognizer *)press {
    NSUInteger page;
    UIView *view;
    if (self.pager) {
        RDPDFPageController *controller = [self shownPageController];
        if (!controller)
            return;
        page = controller.page;
        view = controller.paper;
    } else {
        CGPoint point = [press locationInView:self.contentView];
        page = [self.layout pageAtY:point.y];
        view = self.pageViews[@(page)];
        if (!view || point.y > [self.layout topOfPage:page] + [self.layout heightOfPage:page])
            return; // in the gap between pages
    }
    CGPoint local = [press locationInView:view];
    if (!CGRectContainsPoint(view.bounds, local))
        return; // off the page
    [self clearSelection];
    RDPDFMarkupView *markup = (RDPDFMarkupView *)[view viewWithTag:kMarkupTag];
    RDPageText *text = [self.texts objectForKey:@(page)];
    if (markup && text) {
        CGPoint onPage = [markup pagePointFromViewPoint:local];
        NSUInteger index = [text indexAtX:onPage.x y:onPage.y slop:3];
        if (index != NSNotFound) {
            [self beginSelectionOnPage:page index:index];
            return;
        }
    }
    [self pinOnPage:page x:local.x / view.bounds.size.width y:local.y / view.bounds.size.height];
}

/// A note pinned at a spot on a page (x and y as fractions of the page).
- (void)pinOnPage:(NSUInteger)page x:(double)x y:(double)y {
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
    __weak typeof(self) weakSelf = self;
    // A tap shows the note in a bubble; its Edit button opens the editor.
    [self showCalloutAt:[self.view convertRect:button.bounds fromView:button]
                  title:[NSString stringWithFormat:@"Page %lu", (unsigned long)pin.page + 1]
                   text:pin.text
                 onEdit:^{
                     [weakSelf editPin:pin];
                 }];
}

- (void)editPin:(RDPin *)pin {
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

- (void)showCalloutAt:(CGRect)anchor
                title:(NSString *)title
                 text:(NSString *)text
               onEdit:(void (^)(void))onEdit {
    [self.callout dismiss];
    RDReaderTheme *theme = self.settings.theme;
    self.callout = [RDNoteCallout showInView:self.view
                                      anchor:anchor
                                       title:title
                                        text:text
                                       paper:ColorFromRGB(theme.paperRGB)
                                         ink:ColorFromRGB(theme.inkRGB)
                                      accent:ColorFromRGB(self.settings.theme.accentRGB)
                                      onEdit:onEdit];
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

/// How far down its page a note in the list is, to show a little above it: a pin has its place; a
/// highlight is found by its first character (when the page's text has been read).
- (double)fractionForNoteAt:(RDLocation *)location {
    for (RDHighlight *highlight in [self.store highlightsInSpine:location.spineIndex]) {
        if (highlight.start != location.offset)
            continue;
        RDPageText *text = [self.texts objectForKey:@(location.spineIndex)];
        RDBox *line = [[text boxesForRange:NSMakeRange(highlight.start, 1)] firstObject];
        double height = [self.pageSizes[location.spineIndex][1] doubleValue];
        return line && height > 0 ? MAX(0, line.y0 / height - 0.1) : 0;
    }
    return MAX(0, location.offset / 1000.0 - 0.1); // a pin: its y in thousandths
}

- (void)showNotes {
    __weak typeof(self) weakSelf = self;
    RDAnnotationsViewController *list =
        [[RDAnnotationsViewController alloc] initWithAnnotations:self.store.pdfMarksInPageOrder
            contents:nil
            onSelect:^(RDLocation *location) {
                [weakSelf scrollToPage:location.spineIndex
                              fraction:[weakSelf fractionForNoteAt:location]];
                [weakSelf saveNow];
            }
            onDelete:^(id mark) {
                NSUInteger page = 0;
                if ([mark isKindOfClass:[RDHighlight class]]) {
                    page = [(RDHighlight *)mark spineIndex];
                    [weakSelf.store removeHighlightWithIdentifier:[mark identifier]];
                } else if ([mark isKindOfClass:[RDPin class]]) {
                    page = [(RDPin *)mark page];
                    [weakSelf.store removePinWithIdentifier:[mark identifier]];
                } else {
                    page = [(RDBookmark *)mark location].spineIndex;
                    [weakSelf.store removeBookmarkWithIdentifier:[mark identifier]];
                }
                [weakSelf saveMarks];
                [weakSelf refreshPage:page];
                [weakSelf refreshMarkupOfPage:page];
            }];
    [list useTheme:self.settings.theme];
    UINavigationController *navigation = RDThemedSheet(list, self.settings.theme);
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
                   theme:self.settings.theme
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
    [self.menu dismiss]; // it points at a spot that is moving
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
        RDPDFDocument *document = self.document;
        RDReaderTheme *theme = self.settings.theme;
        __weak typeof(self) weakSelf = self;
        dispatch_async(self.renderQueue, ^{
            UIImage *piece = [document imageOfPage:page
                                              size:size
                                            region:region
                                             scale:scale
                                               ink:theme.inkRGB
                                             paper:theme.paperRGB
                                            corner:0];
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
    [self setBarHidden:self.bar.shown animated:YES];
}

/// Shows or hides the top bar; the scrubber comes with it, and the small page label goes.
- (void)setBarHidden:(BOOL)hidden animated:(BOOL)animated {
    [self.navigationController setNavigationBarHidden:YES
                                             animated:animated]; // never the system bar
    [self.bar setShown:!hidden animated:animated];
    if (!hidden && self.pager)
        [self flashEdgeHints];
    self.pageLabel.hidden = !hidden;
    NSTimeInterval duration = animated ? 0.25 : 0;
    if (!hidden)
        self.scrubber.hidden = NO;
    [UIView animateWithDuration:duration
        animations:^{
            self.scrubber.alpha = hidden ? 0 : 1;
        }
        completion:^(BOOL finished) {
            if (hidden)
                self.scrubber.hidden = YES;
        }];
}

- (void)askForPage {
    UIAlertController *alert = [UIAlertController
        alertControllerWithTitle:@"Go to Page"
                         message:[NSString stringWithFormat:@"1 to %lu",
                                                            (unsigned long)self.pageSizes.count]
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
    [self.callout dismiss];
    [self.menu dismiss];
    [self.panel dismiss];
    // The page and place on it stay; viewDidLayoutSubviews lays out for the new width.
    NSUInteger page = self.currentPage;
    double fraction = self.currentFraction;
    [coordinator
        animateAlongsideTransition:nil
                        completion:^(id<UIViewControllerTransitionCoordinatorContext> context) {
                            [self scrollToPage:page fraction:fraction];
                        }];
}

// ---- text, selection and highlights ----

- (UIView *)viewOfPage:(NSUInteger)page {
    if (self.pager)
        return [(RDPDFPageController *)[self.pageControllers objectForKey:@(page)] paper];
    return self.pageViews[@(page)];
}

- (RDPDFMarkupView *)markupOfPage:(NSUInteger)page {
    return (RDPDFMarkupView *)[[self viewOfPage:page] viewWithTag:kMarkupTag];
}

/// Puts the highlights-and-selection layer on a page's view (under its ribbon and pins).
- (void)attachMarkupToView:(UIView *)view page:(NSUInteger)page {
    RDPDFMarkupView *markup = [[RDPDFMarkupView alloc] initWithFrame:view.bounds];
    markup.tag = kMarkupTag;
    NSArray *size = self.pageSizes[page];
    markup.pageSize = CGSizeMake([size[0] doubleValue], [size[1] doubleValue]);
    [view addSubview:markup];
    [self fillMarkup:markup page:page]; // the view is not in the page lists yet
    [self requestTextForPage:page];
}

- (void)refreshMarkupOfPage:(NSUInteger)page {
    [self fillMarkup:[self markupOfPage:page] page:page];
}

- (void)fillMarkup:(RDPDFMarkupView *)markup page:(NSUInteger)page {
    markup.pageText = [self.texts objectForKey:@(page)];
    markup.highlights = [self.store highlightsInSpine:page];
    markup.selection = page == self.selectionPage ? self.selection : NSMakeRange(0, 0);
    markup.selectionColor = page == self.selectionPage ? self.selectionTint : nil;
}

/// Reads a page's text in the background (after what is being drawn), once.
- (void)requestTextForPage:(NSUInteger)page {
    if ([self.texts objectForKey:@(page)] || [self.textsRequested containsObject:@(page)])
        return;
    [self.textsRequested addObject:@(page)];
    RDPDFDocument *document = self.document;
    __weak typeof(self) weakSelf = self;
    dispatch_async(self.renderQueue, ^{
        RDPageText *text = [document textOfPage:page];
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf.textsRequested removeObject:@(page)];
            if (!text)
                return;
            [weakSelf.texts setObject:text forKey:@(page)];
            [weakSelf refreshMarkupOfPage:page];
        });
    });
}

/// While words are being selected the page must not scroll or turn under the finger.
- (void)setBrowsingEnabled:(BOOL)on {
    // In highlighter mode scrolling stays on, with two fingers, so one finger can highlight.
    self.scrollView.scrollEnabled = on || self.highlighting;
    RDPDFPageController *controller = [self shownPageController];
    controller.zoomer.scrollEnabled = on || self.highlighting;
    [self setPagerSwipes:on && !self.highlighting && controller.zoomer.zoomScale <= 1.01];
}

- (void)beginSelectionOnPage:(NSUInteger)page index:(NSUInteger)index {
    self.selectionPage = page;
    self.selectionStartWord = [[self.texts objectForKey:@(page)] wordRangeAtIndex:index];
    self.selection = self.selectionStartWord;
    [self refreshMarkupOfPage:page];
    [self setBrowsingEnabled:NO];
}

/// Dragging takes in whole words, from where the press began to the word under the finger.
- (void)extendSelectionTo:(CGPoint)point {
    RDPDFMarkupView *markup = [self markupOfPage:self.selectionPage];
    RDPageText *text = [self.texts objectForKey:@(self.selectionPage)];
    if (!markup || !text)
        return;
    CGPoint onPage = [markup pagePointFromViewPoint:point];
    NSUInteger index = [text nearestIndexAtX:onPage.x y:onPage.y];
    if (index == NSNotFound)
        return;
    self.selection = NSUnionRange(self.selectionStartWord, [text wordRangeAtIndex:index]);
    markup.selection = self.selection;
}

/// The selection without the spaces and line breaks at either end.
- (NSRange)trimmedSelection {
    RDPageText *text = [self.texts objectForKey:@(self.selectionPage)];
    NSCharacterSet *blank = [NSCharacterSet whitespaceAndNewlineCharacterSet];
    NSUInteger start = self.selection.location, end = NSMaxRange(self.selection);
    end = MIN(end, text.length);
    while (start < end && [blank characterIsMember:[text.string characterAtIndex:start]])
        start++;
    while (end > start && [blank characterIsMember:[text.string characterAtIndex:end - 1]])
        end--;
    return NSMakeRange(start, end - start);
}

- (NSString *)selectedText {
    RDPageText *text = [self.texts objectForKey:@(self.selectionPage)];
    return [RDLibraryQuery excerptOfText:[text stringWithRange:[self trimmedSelection]]
                               maxLength:1000];
}

- (void)showMenuOnPage:(NSUInteger)page range:(NSRange)range {
    RDPDFMarkupView *markup = [self markupOfPage:page];
    CGRect box = [markup rectForRange:range];
    if (!markup || CGRectIsNull(box))
        return;
    [self showSelectionMenuAt:[markup convertRect:box toView:self.view]];
}

- (void)clearSelection {
    NSUInteger page = self.selectionPage;
    self.selectionPage = NSNotFound;
    self.selection = NSMakeRange(0, 0);
    self.menuHighlight = nil;
    self.selectionTint = nil;
    [self.menu dismiss];
    [self.handles hide];
    if (page != NSNotFound)
        [self refreshMarkupOfPage:page];
    [self setBrowsingEnabled:YES];
}

// ---- the selection's drag handles ----

- (void)setUpHandles {
    self.handles = [[RDSelectionHandles alloc] initWithContainer:self.view];
    __weak typeof(self) weakSelf = self;
    self.handles.onBegan = ^(BOOL start) {
        [weakSelf.menu dismiss];
    };
    self.handles.onMoved = ^(BOOL start, CGPoint point) {
        [weakSelf moveHandle:start to:point];
    };
    self.handles.onEnded = ^{
        NSRange range = [weakSelf trimmedSelection];
        if (weakSelf.selectionPage != NSNotFound && range.length)
            [weakSelf showMenuOnPage:weakSelf.selectionPage range:range];
    };
}

/// Puts the handles on the ends of the selection (not on a highlight that was tapped).
- (void)showHandles {
    RDPDFMarkupView *markup =
        self.selectionPage != NSNotFound ? [self markupOfPage:self.selectionPage] : nil;
    NSRange range = self.selectionPage != NSNotFound ? [self trimmedSelection] : NSMakeRange(0, 0);
    NSArray<NSValue *> *lines =
        markup && range.length && !self.menuHighlight ? [markup lineRectsForRange:range] : nil;
    if (!lines.count) {
        [self.handles hide];
        return;
    }
    self.handles.colour = ColorFromRGB(self.settings.theme.accentRGB);
    [self.handles showFirstLine:[markup convertRect:lines.firstObject.CGRectValue toView:self.view]
                       lastLine:[markup convertRect:lines.lastObject.CGRectValue toView:self.view]];
}

/// A handle is dragged: its end of the selection goes to the word under the finger, the other end
/// stays where it was.
- (void)moveHandle:(BOOL)start to:(CGPoint)point {
    RDPDFMarkupView *markup = [self markupOfPage:self.selectionPage];
    RDPageText *text = [self.texts objectForKey:@(self.selectionPage)];
    NSRange selection = [self trimmedSelection];
    if (!markup || !text || !selection.length)
        return;
    CGPoint onPage = [markup pagePointFromViewPoint:[markup convertPoint:point fromView:self.view]];
    NSUInteger index = [text nearestIndexAtX:onPage.x y:onPage.y];
    if (index == NSNotFound)
        return;
    NSRange other = [text wordRangeAtIndex:start ? NSMaxRange(selection) - 1 : selection.location];
    self.selection = NSUnionRange([text wordRangeAtIndex:index], other);
    markup.selection = self.selection;
    [self showHandles];
}

// ---- the top bar ----

- (void)buildBar {
    CGFloat width = self.view.bounds.size.width;
    self.bar = [[RDReaderBar alloc] initWithFrame:CGRectMake(24, 12, width - 48, 64)];
    self.bar.title = self.book.title;
    [self.bar.backButton addTarget:self
                            action:@selector(closeBook)
                  forControlEvents:UIControlEventTouchUpInside];
    [self.bar addToolWithIcon:[RDLibraryIcons textSettings]
                        label:@"Settings"
                       target:self
                       action:@selector(showSettings:)];
    [self.bar addToolWithIcon:[RDLibraryIcons contents]
                        label:@"Contents"
                       target:self
                       action:@selector(showContents)];
    self.highlighterButton = [self.bar addToolWithIcon:[RDLibraryIcons highlighter]
                                                 label:@"Highlighter"
                                                target:self
                                                action:@selector(highlighterTapped:)];
    [self.bar addToolWithIcon:[RDLibraryIcons goToPage]
                        label:@"Go to page"
                       target:self
                       action:@selector(askForPage)];
    [self.bar addToolWithIcon:[RDLibraryIcons pages]
                        label:@"Pages"
                       target:self
                       action:@selector(showPages)];
    self.bookmarkButton = [self.bar addToolWithIcon:[RDLibraryIcons bookmark]
                                              label:@"Bookmark"
                                             target:self
                                             action:@selector(toggleBookmark)];
    [self.bar addToolWithIcon:[RDLibraryIcons notes]
                        label:@"Notes"
                       target:self
                       action:@selector(showNotes)];
    NSMutableArray *hints = [NSMutableArray array];
    for (NSString *arrow in @[ @"‹", @"›" ]) {
        UILabel *hint = [[UILabel alloc] init];
        hint.text = arrow;
        hint.font = [UIFont systemFontOfSize:56 weight:UIFontWeightLight];
        hint.textAlignment = NSTextAlignmentCenter;
        hint.alpha = 0;
        hint.userInteractionEnabled = NO;
        [self.view addSubview:hint];
        [hints addObject:hint];
    }
    self.edgeHints = hints;
    [self.view addSubview:self.bar];
    [self colourBar];
}

- (void)colourBar {
    RDReaderTheme *theme = self.settings.theme;
    UIColor *ink = ColorFromRGB(theme.inkRGB);
    [self.bar useInk:ink paper:ColorFromRGB(theme.paperRGB)];
    for (UILabel *hint in self.edgeHints)
        hint.textColor = ink;
}

/// "Page 204 of 311" under the title, and a filled ribbon if the page is bookmarked.
- (void)refreshBarForPage:(NSUInteger)page {
    self.bar.subtitle = [RDLibraryQuery placeForPage:page of:self.pageSizes.count];
    BOOL marked = [self isBookmarked:page];
    [self.bookmarkButton
        setImage:marked ? [[RDLibraryIcons bookmarkFilled]
                              imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal]
                        : [RDLibraryIcons bookmark]
        forState:UIControlStateNormal];
}

/// The tap zones at the two page edges, made visible for a moment (only where they turn pages).
- (void)flashEdgeHints {
    for (UILabel *hint in self.edgeHints) {
        hint.alpha = 0.5;
        [UIView animateWithDuration:0.8
                              delay:1.0
                            options:0
                         animations:^{
                             hint.alpha = 0;
                         }
                         completion:nil];
    }
}

- (void)closeBook {
    [self.navigationController popViewControllerAnimated:YES];
}

// ---- the page scrubber ----

- (void)setUpScrubber {
    self.scrubber = [[RDPageScrubber alloc] init];
    self.scrubber.pageCount = self.pageSizes.count;
    self.scrubber.hidden = YES;
    self.scrubber.alpha = 0;
    [self colourScrubber];
    __weak typeof(self) weakSelf = self;
    self.scrubber.onMove = ^(NSUInteger page) {
        weakSelf.previewWanted = page;
        [weakSelf drawScrubberPreview];
    };
    self.scrubber.onLift = ^(NSUInteger page) {
        weakSelf.previewWanted = NSNotFound;
        [weakSelf scrollToPage:page fraction:0];
        [weakSelf saveNow];
    };
    [self.view addSubview:self.scrubber];
}

/// Along the right edge for the vertical scroll, along the bottom for the page turns.
- (void)layOutScrubber {
    CGFloat width = self.view.bounds.size.width, height = self.view.bounds.size.height;
    self.scrubber.vertical = !self.pager;
    self.scrubber.frame = self.pager ? CGRectMake(40, height - 76, width - 80, 44)
                                     : CGRectMake(width - 64, 110, 44, MAX(160, height - 110 - 90));
}

- (void)colourScrubber {
    RDReaderTheme *theme = self.settings.theme;
    [self.scrubber useInk:ColorFromRGB(theme.inkRGB)
                    paper:ColorFromRGB(theme.paperRGB)
                   accent:ColorFromRGB(theme.accentRGB)];
}

/// Draws a small picture of the page the finger is over, one at a time: when it is done, and the
/// finger has moved on, the page it is over now is drawn.
- (void)drawScrubberPreview {
    if (self.previewBusy || self.previewWanted == NSNotFound)
        return;
    NSUInteger page = self.previewWanted;
    if (page >= self.pageSizes.count)
        return;
    self.previewBusy = YES;
    NSArray *size = self.pageSizes[page];
    CGFloat width = 84, height = width * [size[1] doubleValue] / MAX(1, [size[0] doubleValue]);
    RDPDFDocument *document = self.document;
    RDReaderTheme *theme = self.settings.theme;
    __weak typeof(self) weakSelf = self;
    dispatch_async(self.renderQueue, ^{
        UIImage *image = [document imageOfPage:page
                                          size:CGSizeMake(width, MIN(height, 160))
                                         scale:[UIScreen mainScreen].scale
                                           ink:theme.inkRGB
                                         paper:theme.paperRGB
                                        corner:3];
        dispatch_async(dispatch_get_main_queue(), ^{
            weakSelf.previewBusy = NO;
            [weakSelf.scrubber showPreview:image forPage:page];
            if (weakSelf.previewWanted != page)
                [weakSelf drawScrubberPreview]; // the finger moved on meanwhile
        });
    });
}

// ---- contents and the highlighter ----

- (void)showContents {
    if (self.outline) {
        [self presentContents];
        return;
    }
    RDPDFDocument *document = self.document;
    __weak typeof(self) weakSelf = self;
    dispatch_async(self.renderQueue, ^{
        NSArray *entries = [document outlineEntries];
        dispatch_async(dispatch_get_main_queue(), ^{
            weakSelf.outline = entries;
            [weakSelf presentContents];
        });
    });
}

- (void)presentContents {
    if (self.outline.count == 0) {
        UIAlertController *alert = [UIAlertController
            alertControllerWithTitle:@"No table of contents"
                             message:@"This PDF has none. Pages shows every page."
                      preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"OK"
                                                  style:UIAlertActionStyleDefault
                                                handler:nil]];
        [self presentViewController:alert animated:YES completion:nil];
        return;
    }
    __weak typeof(self) weakSelf = self;
    RDContentsViewController *contents = [[RDContentsViewController alloc]
          initWithEntries:self.outline
        currentSpineIndex:self.currentPage
                 onSelect:^(RDEPUBTOCEntry *entry) {
                     if (entry.spineIndex == NSNotFound)
                         return;
                     [weakSelf setBarHidden:YES animated:YES];
                     [weakSelf scrollToPage:entry.spineIndex fraction:0];
                     [weakSelf saveNow];
                 }];
    [contents useTheme:self.settings.theme];
    UINavigationController *navigation = RDThemedSheet(contents, self.settings.theme);
    [self presentViewController:navigation animated:YES completion:nil];
}

- (void)highlighterTapped:(UIButton *)button {
    if (self.highlighting) {
        [self stopHighlighting];
        return;
    }
    UIAlertController *sheet =
        [UIAlertController alertControllerWithTitle:@"Highlight in"
                                            message:nil
                                     preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    NSArray *names = @[ @"Yellow", @"Green", @"Blue", @"Pink", @"Orange" ];
    for (NSUInteger i = 0; i < names.count; i++)
        [sheet addAction:[UIAlertAction actionWithTitle:names[i]
                                                  style:UIAlertActionStyleDefault
                                                handler:^(UIAlertAction *action) {
                                                    [weakSelf startHighlightingInColor:i];
                                                }]];
    sheet.popoverPresentationController.sourceView = button;
    sheet.popoverPresentationController.sourceRect = button.bounds;
    [self presentViewController:sheet animated:YES completion:nil];
}

/// One finger now highlights and two scroll; a long press (selection, pins) is off meanwhile.
- (void)setHighlighterMode:(BOOL)on {
    self.highlighting = on;
    self.highlighterPan.enabled = on;
    NSInteger touches = on ? 2 : 1;
    self.scrollView.panGestureRecognizer.minimumNumberOfTouches = touches;
    for (RDPDFPageController *controller in self.pageControllers.objectEnumerator)
        controller.zoomer.panGestureRecognizer.minimumNumberOfTouches = touches;
    NSMutableArray *recognizers = [self.scrollView.gestureRecognizers mutableCopy];
    [recognizers addObjectsFromArray:self.pagerGestures];
    for (UIGestureRecognizer *recognizer in recognizers)
        if ([recognizer isKindOfClass:[UILongPressGestureRecognizer class]])
            recognizer.enabled = !on;
    [self setBrowsingEnabled:YES];
}

- (void)startHighlightingInColor:(NSUInteger)color {
    [self clearSelection];
    self.highlighterColor = color;
    [self setHighlighterMode:YES];
    // The button fills with the highlight colour, so the bar shows what colour is on.
    [self.bar setTool:self.highlighterButton
          activeColor:[[RDTextPageView highlightColor:color] colorWithAlphaComponent:1]];
}

- (void)stopHighlighting {
    [self clearSelection];
    [self setHighlighterMode:NO];
    [self.bar setTool:self.highlighterButton activeColor:nil];
}

/// Dragging over text in highlighter mode: whole words from where the finger went down to where
/// it is, saved as a highlight when it lifts.
- (void)handleHighlighterPan:(UIPanGestureRecognizer *)pan {
    switch (pan.state) {
    case UIGestureRecognizerStateBegan:
        [self highlighterBegan:pan];
        break;
    case UIGestureRecognizerStateChanged:
        if (self.selectionPage != NSNotFound)
            [self extendSelectionTo:[pan locationInView:[self markupOfPage:self.selectionPage]]];
        break;
    case UIGestureRecognizerStateEnded:
        if (self.selectionPage != NSNotFound && [self trimmedSelection].length) {
            [self addHighlightFromSelectionInColor:self.highlighterColor];
            [self highlightsChanged];
        } else {
            [self clearSelection];
        }
        break;
    default:
        [self clearSelection];
        break;
    }
}

- (void)highlighterBegan:(UIPanGestureRecognizer *)pan {
    NSUInteger page;
    UIView *view;
    if (self.pager) {
        RDPDFPageController *controller = [self shownPageController];
        if (!controller)
            return;
        page = controller.page;
        view = controller.paper;
    } else {
        // Where the finger went down, not where the pan was recognised a little later.
        CGPoint here = [pan locationInView:self.contentView];
        CGPoint moved = [pan translationInView:self.contentView];
        page = [self.layout pageAtY:here.y - moved.y];
        view = self.pageViews[@(page)];
    }
    RDPDFMarkupView *markup = (RDPDFMarkupView *)[view viewWithTag:kMarkupTag];
    RDPageText *text = [self.texts objectForKey:@(page)];
    if (!markup || !text)
        return;
    CGPoint here = [pan locationInView:view], moved = [pan translationInView:view];
    CGPoint onPage =
        [markup pagePointFromViewPoint:CGPointMake(here.x - moved.x, here.y - moved.y)];
    NSUInteger index = [text indexAtX:onPage.x y:onPage.y slop:4];
    if (index == NSNotFound)
        return;
    [self clearSelection];
    self.selectionTint = [RDTextPageView highlightColor:self.highlighterColor];
    [self beginSelectionOnPage:page index:index];
}

- (void)copy:(id)sender {
    [UIPasteboard generalPasteboard].string = self.selectedText;
    [self clearSelection];
}

- (void)defineSelection:(id)sender {
    NSString *term = self.selectedText;
    RDPDFMarkupView *markup = [self markupOfPage:self.selectionPage];
    CGRect box = [markup rectForRange:[self trimmedSelection]];
    UIReferenceLibraryViewController *dictionary =
        [[UIReferenceLibraryViewController alloc] initWithTerm:term];
    dictionary.modalPresentationStyle = UIModalPresentationPopover;
    dictionary.popoverPresentationController.sourceView = markup;
    dictionary.popoverPresentationController.sourceRect = box;
    [self clearSelection];
    [self presentViewController:dictionary animated:YES completion:nil];
}

/// Saves the selection as a highlight and returns it.
- (RDHighlight *)addHighlightFromSelectionInColor:(NSUInteger)color {
    NSRange range = [self trimmedSelection];
    if (!range.length)
        return nil;
    return [self.store addHighlightInSpine:self.selectionPage
                                     start:range.location
                                       end:NSMaxRange(range)
                                     quote:self.selectedText
                                colorIndex:color];
}

- (void)highlightSelection:(id)sender {
    [self addHighlightFromSelectionInColor:self.lastColor];
    [self highlightsChanged];
}

- (void)editNote:(id)sender {
    RDHighlight *highlight = self.menuHighlight;
    if (!highlight) { // writing a note on a selection highlights it first
        highlight = [self addHighlightFromSelectionInColor:self.lastColor];
        [self highlightsChanged];
    }
    [self clearSelection];
    if (highlight)
        [self openNoteForHighlight:highlight];
}

- (void)openNoteForHighlight:(RDHighlight *)highlight {
    NSString *identifier = highlight.identifier;
    __weak typeof(self) weakSelf = self;
    [self editNoteTitled:highlight.quote
                    text:highlight.note ?: @""
                  onSave:^(NSString *text) {
                      [weakSelf.store setNote:text forHighlightWithIdentifier:identifier];
                      [weakSelf highlightsChanged];
                  }];
}

/// The menu's words: Copy of a highlight copies its quote, of a selection the selected text.
- (void)menuItem:(NSString *)item {
    if ([item isEqualToString:@"Highlight"])
        [self highlightSelection:nil];
    else if ([item isEqualToString:@"Note"])
        [self editNote:nil];
    else if ([item isEqualToString:@"Define"])
        [self defineSelection:nil];
    else if ([item isEqualToString:@"Remove"])
        [self removeHighlight:nil];
    else if ([item isEqualToString:@"Copy"]) {
        if (self.menuHighlight) {
            [UIPasteboard generalPasteboard].string = self.menuHighlight.quote;
            [self clearSelection];
        } else {
            [self copy:nil];
        }
    }
}

/// A colour dot: on a selection it highlights in that colour (and is the colour from then on); on a
/// highlight it changes its colour.
- (void)menuColour:(NSUInteger)colour {
    self.lastColor = colour;
    [[NSUserDefaults standardUserDefaults] setInteger:(NSInteger)colour
                                               forKey:@"RDLastHighlightColor"];
    if (self.menuHighlight)
        [self.store setColorIndex:colour forHighlightWithIdentifier:self.menuHighlight.identifier];
    else
        [self addHighlightFromSelectionInColor:colour];
    [self highlightsChanged];
}

/// Opens the menu over `anchor` (in the reader's view): for a highlight that was tapped, its own
/// words; for a selection, the words that act on it.
- (void)showSelectionMenuAt:(CGRect)anchor {
    [self.menu dismiss];
    RDHighlight *tapped = self.menuHighlight;
    __weak typeof(self) weakSelf = self;
    self.menu = [RDSelectionMenu showInView:self.view
        anchor:anchor
        items:tapped ? @[ @"Note", @"Copy", @"Remove" ]
                     : @[ @"Highlight", @"Note", @"Define", @"Copy" ]
        activeColour:tapped ? tapped.colorIndex : NSNotFound
        onItem:^(NSString *item) {
            [weakSelf menuItem:item];
        }
        onColour:^(NSUInteger colour) {
            [weakSelf menuColour:colour];
        }];
}

- (void)removeHighlight:(id)sender {
    [self.store removeHighlightWithIdentifier:self.menuHighlight.identifier];
    [self highlightsChanged];
}

- (void)highlightsChanged {
    NSError *error = nil;
    if (![self.store save:&error])
        NSLog(@"RD could not save annotations: %@", error);
    NSMutableSet *pages = [NSMutableSet setWithArray:self.pageViews.allKeys];
    for (NSNumber *page in self.pageControllers.keyEnumerator)
        [pages addObject:page];
    for (NSNumber *page in pages)
        [self refreshMarkupOfPage:page.unsignedIntegerValue];
    [self clearSelection];
}

/// A tap on a highlight or a note icon (not on blank page): the highlight's menu, or its note.
/// NO if the tap was on neither, or if it only put away a selection or menu.
- (BOOL)handleTapOnPage:(UITapGestureRecognizer *)tap {
    if (self.selectionPage != NSNotFound || self.menuHighlight) {
        [self clearSelection];
        return YES;
    }
    NSUInteger page;
    UIView *view;
    if (self.pager) {
        RDPDFPageController *controller = [self shownPageController];
        page = controller.page;
        view = controller.paper;
    } else {
        CGPoint point = [tap locationInView:self.contentView];
        page = [self.layout pageAtY:point.y];
        view = self.pageViews[@(page)];
    }
    RDPDFMarkupView *markup = (RDPDFMarkupView *)[view viewWithTag:kMarkupTag];
    if (!markup)
        return NO;
    CGPoint point = [tap locationInView:markup];
    RDHighlight *note = [markup noteIconAtPoint:point];
    if (note) {
        __weak typeof(self) weakSelf = self;
        [self showCalloutAt:[markup convertRect:[markup noteIconRectForHighlight:note]
                                         toView:self.view]
                      title:[RDLibraryQuery excerptOfText:note.quote maxLength:70]
                       text:note.note
                     onEdit:^{
                         [weakSelf openNoteForHighlight:note];
                     }];
        return YES;
    }
    RDHighlight *highlight = [markup highlightAtPoint:point];
    if (!highlight)
        return NO;
    self.menuHighlight = highlight;
    [self showMenuOnPage:page range:NSMakeRange(highlight.start, highlight.end - highlight.start)];
    return YES;
}

- (void)columnTap:(UITapGestureRecognizer *)tap {
    if (![self handleTapOnPage:tap])
        [self toggleBar];
}

// ---- curl and slide ----

- (RDReaderSettings *)savedSettings {
    return [RDReaderSettings settingsFromDictionary:[[NSUserDefaults standardUserDefaults]
                                                        dictionaryForKey:kSettingsKey]];
}

/// The same card as the EPUB reader's, without what a fixed page cannot change.
- (void)showSettings:(UIButton *)button {
    [self.panel dismiss];
    __weak typeof(self) weakSelf = self;
    UIButton *aa = button;
    self.panel = [RDSettingsPanel showInView:self.view
        anchor:[self.view convertRect:button.bounds fromView:button]
        settings:self.settings
        fixedLayout:YES
        onChange:^(RDReaderSettings *changed) {
            [weakSelf applySettings:changed];
        }
        onClose:^{
            [weakSelf.bar setTool:aa activeColor:nil];
        }];
    [self.bar setTool:button activeColor:ColorFromRGB(self.settings.theme.accentRGB)];
}

- (void)applySettings:(RDReaderSettings *)settings {
    RDReaderSettings *old = self.settings;
    self.settings = settings;
    [[NSUserDefaults standardUserDefaults] setObject:settings.dictionaryRepresentation
                                              forKey:kSettingsKey];
    if (settings.themeIndex != old.themeIndex)
        [self themeChanged];
    if (settings.pageTurn != old.pageTurn)
        [self buildForTurn:settings.pageTurn];
}

/// New ink and paper: every picture is drawn again, the old ones (and any still being drawn) go.
- (void)themeChanged {
    self.themeEpoch++;
    [self colourBar];
    [self colourScrubber];
    [self.pictures removeAllObjects];
    [self.pending removeAllObjects];
    [self removeDetails];
    RDReaderTheme *theme = self.settings.theme;
    self.view.backgroundColor = ColorFromRGB(theme.backdropRGB);
    for (UIImageView *view in self.pageViews.allValues) {
        [self styleSheet:view];
        view.image = nil;
    }
    for (RDPDFPageController *controller in self.pageControllers.objectEnumerator) {
        [controller removeDetail];
        [controller useBackdrop:theme.backdropRGB paper:theme.paperRGB ink:theme.inkRGB];
        controller.paper.image = nil;
    }
    if (self.pager) {
        NSUInteger page = self.currentPage;
        [self drawPagedPage:page size:[self fittedSizeOfPage:page]];
        if (page + 1 < self.pageSizes.count)
            [self drawPagedPage:page + 1 size:[self fittedSizeOfPage:page + 1]];
        if (page > 0)
            [self drawPagedPage:page - 1 size:[self fittedSizeOfPage:page - 1]];
    } else {
        [self updateVisiblePages];
    }
}

/// Switches between the column (Scroll) and the pager (Curl, Slide), keeping the page.
- (void)buildForTurn:(RDPageTurn)turn {
    NSUInteger page = self.currentPage;
    if (self.pager) {
        [self.pager willMoveToParentViewController:nil];
        [self.pager.view removeFromSuperview];
        [self.pager removeFromParentViewController];
        self.pager = nil;
    }
    [self.pictures removeAllObjects]; // drawn for the other way of showing pages
    [self.pending removeAllObjects];
    if (turn == RDPageTurnScroll) {
        self.scrollView.hidden = NO;
        [self.scrollView addGestureRecognizer:self.highlighterPan]; // moves it from the pager
        self.layout = nil; // laid out again on the next layout pass
        [self layOutScrubber];
        [self.view setNeedsLayout];
        return;
    }
    [self removeDetails];
    for (UIView *view in self.pageViews.allValues)
        [view removeFromSuperview];
    [self.pageViews removeAllObjects];
    self.scrollView.hidden = YES;
    self.ribbonView.hidden = YES; // the pages carry their own
    self.pager = [[UIPageViewController alloc]
        initWithTransitionStyle:turn == RDPageTurnCurl ? UIPageViewControllerTransitionStylePageCurl
                                                       : UIPageViewControllerTransitionStyleScroll
          navigationOrientation:UIPageViewControllerNavigationOrientationHorizontal
                        options:@{UIPageViewControllerOptionInterPageSpacingKey : @(kPageSpacing)}];
    self.pager.doubleSided = turn == RDPageTurnCurl;
    self.pager.dataSource = self;
    self.pager.delegate = self;
    [self addChildViewController:self.pager];
    self.pager.view.frame = self.view.bounds;
    self.pager.view.autoresizingMask =
        UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view insertSubview:self.pager.view belowSubview:self.pageLabel];
    [self.pager didMoveToParentViewController:self];
    // Our tap decides: edges turn, the middle shows the bar.
    for (UIGestureRecognizer *recognizer in self.pager.gestureRecognizers)
        if ([recognizer isKindOfClass:[UITapGestureRecognizer class]])
            recognizer.enabled = NO;
    for (UIGestureRecognizer *recognizer in self.pagerGestures)
        [self.pager.view addGestureRecognizer:recognizer];
    [self.pager.view addGestureRecognizer:self.highlighterPan]; // moves it from the column
    self.currentPage = page;
    self.currentFraction = 0;
    [self layOutScrubber];
    if (self.view.window)
        [self showPagedPage:page];
}

- (RDPDFPageController *)controllerForPage:(NSUInteger)page {
    RDPDFPageController *controller = [[RDPDFPageController alloc] init];
    controller.page = page;
    NSArray *size = self.pageSizes[page];
    controller.pageSize = CGSizeMake([size[0] doubleValue], [size[1] doubleValue]);
    __weak typeof(self) weakSelf = self;
    // While the page is zoomed in a drag moves the page, not the pager.
    controller.zoomChanged = ^(RDPDFPageController *zoomed, BOOL isZoomed) {
        if (zoomed.page == weakSelf.currentPage)
            [weakSelf setPagerSwipes:!isZoomed];
    };
    controller.settled = ^(RDPDFPageController *settled) {
        [weakSelf drawPagedDetail:settled];
    };
    controller.view.frame = self.view.bounds;
    [controller.view layoutIfNeeded];
    RDReaderTheme *theme = self.settings.theme;
    [controller useBackdrop:theme.backdropRGB paper:theme.paperRGB ink:theme.inkRGB];
    controller.zoomer.panGestureRecognizer.minimumNumberOfTouches = self.highlighting ? 2 : 1;
    controller.paper.frame = [RDPDFPageController fit:controller.pageSize in:self.view.bounds.size];
    UIImage *picture = [self.pictures objectForKey:@(page)];
    if (CGSizeEqualToSize(picture.size, controller.paper.bounds.size))
        controller.paper.image = picture;
    [self.pageControllers setObject:controller forKey:@(page)];
    [self attachMarkupToView:controller.paper page:page];
    [self updateRibbonOnPageView:controller.paper page:page];
    [self updatePinsOnPageView:controller.paper page:page];
    [self drawPagedPage:page size:controller.paper.bounds.size];
    return controller;
}

- (void)showPagedPage:(NSUInteger)page {
    page = MIN(page, self.pageSizes.count - 1);
    [self.pager setViewControllers:@[ [self controllerForPage:page] ]
                         direction:UIPageViewControllerNavigationDirectionForward
                          animated:NO
                        completion:nil];
    [self pagedMovedTo:page];
}

- (void)setPagerSwipes:(BOOL)on {
    for (UIGestureRecognizer *recognizer in self.pager.gestureRecognizers)
        if (![recognizer isKindOfClass:[UITapGestureRecognizer class]])
            recognizer.enabled = on;
    for (UIView *view in self.pager.view.subviews) // the sliding pager's own scroll view
        if ([view isKindOfClass:[UIScrollView class]])
            [(UIScrollView *)view setScrollEnabled:on];
}

/// The visible part of a zoomed-in page, drawn again at the zoom's sharpness over the page, as in
/// the column.
- (void)drawPagedDetail:(RDPDFPageController *)controller {
    CGFloat zoom = controller.zoomer.zoomScale;
    if (zoom < 1.05) {
        [controller removeDetail];
        return;
    }
    CGSize size = controller.paper.bounds.size;
    CGRect region =
        CGRectIntegral(CGRectIntersection([controller.zoomer convertRect:controller.zoomer.bounds
                                                                  toView:controller.paper],
                                          CGRectMake(0, 0, size.width, size.height)));
    if (CGRectIsEmpty(region))
        return;
    NSUInteger generation = ++controller.detailGeneration, page = controller.page;
    CGFloat scale = zoom * [UIScreen mainScreen].scale;
    RDPDFDocument *document = self.document;
    RDReaderTheme *theme = self.settings.theme;
    dispatch_async(self.renderQueue, ^{
        UIImage *piece = [document imageOfPage:page
                                          size:size
                                        region:region
                                         scale:scale
                                           ink:theme.inkRGB
                                         paper:theme.paperRGB
                                        corner:0];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (generation != controller.detailGeneration)
                return; // zoomed or scrolled again since
            [[controller.paper viewWithTag:kDetailTag] removeFromSuperview];
            UIImageView *detail = [[UIImageView alloc] initWithImage:piece];
            detail.frame = region;
            detail.tag = kDetailTag;
            [controller.paper insertSubview:detail atIndex:0]; // under the pins and the ribbon
        });
    });
}

- (void)pagedMovedTo:(NSUInteger)page {
    [self setPagerSwipes:YES]; // a new page starts unzoomed
    self.currentPage = page;
    self.scrubber.page = page;
    [self refreshBarForPage:page];
    self.currentFraction = 0;
    self.pageLabel.text = [NSString stringWithFormat:@"%lu / %lu", (unsigned long)page + 1,
                                                     (unsigned long)self.pageSizes.count];
    // The pages either side, ready before they are turned to.
    if (page + 1 < self.pageSizes.count)
        [self drawPagedPage:page + 1 size:[self fittedSizeOfPage:page + 1]];
    if (page > 0)
        [self drawPagedPage:page - 1 size:[self fittedSizeOfPage:page - 1]];
    [self saveNow];
}

- (CGSize)fittedSizeOfPage:(NSUInteger)page {
    NSArray *size = self.pageSizes[page];
    return [RDPDFPageController fit:CGSizeMake([size[0] doubleValue], [size[1] doubleValue])
                                 in:self.view.bounds.size]
        .size;
}

/// Draws a page for the pager unless it is drawn or queued: quickly first, then sharp if the quick
/// one was cheap.
- (void)drawPagedPage:(NSUInteger)page size:(CGSize)size {
    UIImage *picture = [self.pictures objectForKey:@(page)];
    BOOL haveFast = CGSizeEqualToSize(picture.size, size);
    if ((haveFast && picture.scale > 1) || [self.pending containsObject:@(page)] || size.width < 1)
        return;
    // A page too slow to draw sharp stays quick, as in the column.
    if (haveFast && [self.fastSeconds[@(page)] doubleValue] >= RDPDFCheapPageSeconds)
        return;
    [self.pending addObject:@(page)];
    CGFloat sharp = [UIScreen mainScreen].scale;
    RDPDFDocument *document = self.document;
    RDReaderTheme *theme = self.settings.theme;
    NSUInteger epoch = self.themeEpoch;
    __weak typeof(self) weakSelf = self;
    dispatch_async(self.renderQueue, ^{
        if (!haveFast) {
            CFTimeInterval start = CACurrentMediaTime();
            UIImage *fast = [document imageOfPage:page
                                             size:size
                                            scale:1
                                              ink:theme.inkRGB
                                            paper:theme.paperRGB
                                           corner:kCorner];
            CFTimeInterval took = CACurrentMediaTime() - start;
            dispatch_async(dispatch_get_main_queue(), ^{
                weakSelf.fastSeconds[@(page)] = @(took);
                [weakSelf didDrawPagedPage:page picture:fast epoch:epoch];
            });
            if (took >= RDPDFCheapPageSeconds) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    [weakSelf.pending removeObject:@(page)];
                });
                return;
            }
        }
        UIImage *picture = [document imageOfPage:page
                                            size:size
                                           scale:sharp
                                             ink:theme.inkRGB
                                           paper:theme.paperRGB
                                          corner:kCorner];
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf didDrawPagedPage:page picture:picture epoch:epoch];
            [weakSelf.pending removeObject:@(page)];
        });
    });
}

- (void)didDrawPagedPage:(NSUInteger)page picture:(UIImage *)picture epoch:(NSUInteger)epoch {
    if (!self.pager || epoch != self.themeEpoch)
        return;
    if (!picture)
        picture = [self blankPageOfSize:[self fittedSizeOfPage:page]];
    NSUInteger cost =
        (NSUInteger)(picture.size.width * picture.size.height * picture.scale * picture.scale * 4);
    [self.pictures setObject:picture forKey:@(page) cost:cost];
    UIImageView *paper = [(RDPDFPageController *)[self.pageControllers objectForKey:@(page)] paper];
    if (CGSizeEqualToSize(paper.bounds.size, picture.size))
        paper.image = picture;
}

/// The back of `page`, for the curl (which is two-sided so the back is in the theme's paper, not
/// UIKit's colour): the pager then walks front, back, front, back...
- (UIViewController *)backOfPage:(NSUInteger)page {
    RDPDFBackController *back = [[RDPDFBackController alloc] init];
    back.page = page;
    back.paperRGB = self.settings.theme.paperRGB;
    back.view.frame = self.view.bounds;
    return back;
}

/// The page controller on show (a curl in progress may also hold a back).
- (RDPDFPageController *)shownPageController {
    for (UIViewController *controller in self.pager.viewControllers)
        if ([controller isKindOfClass:[RDPDFPageController class]])
            return (RDPDFPageController *)controller;
    return nil;
}

- (UIViewController *)pageViewController:(UIPageViewController *)pageViewController
      viewControllerBeforeViewController:(UIViewController *)viewController {
    if ([viewController isKindOfClass:[RDPDFBackController class]])
        return [self controllerForPage:[(RDPDFBackController *)viewController page]];
    NSUInteger page = [(RDPDFPageController *)viewController page];
    if (page == 0)
        return nil;
    return pageViewController.doubleSided ? [self backOfPage:page - 1]
                                          : [self controllerForPage:page - 1];
}

- (UIViewController *)pageViewController:(UIPageViewController *)pageViewController
       viewControllerAfterViewController:(UIViewController *)viewController {
    if ([viewController isKindOfClass:[RDPDFBackController class]]) {
        NSUInteger next = [(RDPDFBackController *)viewController page] + 1;
        return next < self.pageSizes.count ? [self controllerForPage:next] : nil;
    }
    NSUInteger page = [(RDPDFPageController *)viewController page];
    if (page + 1 >= self.pageSizes.count)
        return nil; // no sheet to curl over at the end of the book
    return pageViewController.doubleSided ? [self backOfPage:page]
                                          : [self controllerForPage:page + 1];
}

- (void)pageViewController:(UIPageViewController *)pageViewController
         didFinishAnimating:(BOOL)finished
    previousViewControllers:(NSArray<UIViewController *> *)previousViewControllers
        transitionCompleted:(BOOL)completed {
    if (completed)
        [self pagedMovedTo:[self shownPageController].page];
}

- (void)pagedTap:(UITapGestureRecognizer *)tap {
    if ([self handleTapOnPage:tap])
        return;
    CGFloat x = [tap locationInView:self.view].x, width = self.view.bounds.size.width;
    NSUInteger page = self.currentPage;
    BOOL back = x<width * kTurnZone, forward = x> width * (1 - kTurnZone);
    if (!back && !forward) {
        [self toggleBar];
        return;
    }
    if ((back && page == 0) || (forward && page + 1 >= self.pageSizes.count) || self.pagedTurning)
        return;
    NSUInteger next = forward ? page + 1 : page - 1;
    self.pagedTurning = YES;
    __weak typeof(self) weakSelf = self;
    // An animated two-sided curl needs the sheet it lands on, front and back; iOS 9 throws
    // otherwise.
    UIViewController *landing = [self controllerForPage:next];
    [self.pager setViewControllers:self.pager.doubleSided ? @[ landing, [self backOfPage:next] ]
                                                          : @[ landing ]
                         direction:forward ? UIPageViewControllerNavigationDirectionForward
                                           : UIPageViewControllerNavigationDirectionReverse
                          animated:YES
                        completion:^(BOOL finished) {
                            weakSelf.pagedTurning = NO;
                            [weakSelf pagedMovedTo:next];
                        }];
}

// ---- saving ----

- (void)saveNow {
    if (!self.opened || self.pageSizes.count == 0)
        return;
    self.store.position =
        [RDLocation locationWithSpineIndex:self.currentPage
                                    offset:(NSUInteger)(self.currentFraction * 1000)];
    NSError *error = nil;
    if (![self.store save:&error])
        NSLog(@"RD could not save the reading position: %@", error);
    double progress = (self.currentPage + self.currentFraction) / self.pageSizes.count;
    [self.library recordReadingOfBook:self.book
                             progress:progress
                                place:[RDLibraryQuery placeForPage:self.currentPage
                                                                of:self.pageSizes.count]
                                   at:[[NSDate date] timeIntervalSince1970]];
    if (![self.library save:&error])
        NSLog(@"RD could not save the library: %@", error);
}

@end

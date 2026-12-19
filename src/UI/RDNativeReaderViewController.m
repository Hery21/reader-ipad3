#import "RDNativeReaderViewController.h"
#import "RDAnnotationStore.h"
#import "RDAnnotationsViewController.h"
#import "RDChapterHTML.h"
#import "RDContentsViewController.h"
#import "RDEPUBPackage.h"
#import "RDLibraryIcons.h"
#import "RDLibraryQuery.h"
#import "RDLibraryTheme.h"
#import "RDLocation.h"
#import "RDNoteCallout.h"
#import "RDNoteViewController.h"
#import "RDPageOverlap.h"
#import "RDReaderBar.h"
#import "RDReaderSettings.h"
#import "RDScrollStrip.h"
#import "RDSelectionHandles.h"
#import "RDSelectionMenu.h"
#import "RDSettingsPanel.h"
#import "RDSheet.h"
#import "RDTextPageView.h"
#import "RDZipArchive.h"
#import <QuartzCore/QuartzCore.h>

static NSString *const kSettingsKey = @"RDReaderSettings";
static const CGFloat kTopMargin = 48, kBottomMargin = 48;
/// Laid-out chapters kept: the current one and its neighbours, plus one spare.
static const NSUInteger kChaptersKept = 4;
/// The share of the width at each side that turns the page when tapped.
static const CGFloat kTurnZone = 0.2;

@interface RDNativeReaderViewController ()
@property (nonatomic, strong) RDLibrary *library;
@property (nonatomic, strong) RDBook *book;
@property (nonatomic, strong) RDBookCache *cache;
@property (nonatomic, strong) RDEPUBPackage *package;
@property (nonatomic, copy) NSString *bookDirectory;
@property (nonatomic, strong) RDAnnotationStore *store;
@property (nonatomic, strong) RDBookProgress *bookProgress;
@property (nonatomic, strong) RDReaderSettings *settings;
@property (nonatomic, strong) UIPageViewController *pager;
/// Our tap, long press and highlighter drag, moved onto each new pager.
@property (nonatomic, copy) NSArray<UIGestureRecognizer *> *ownGestures;
/// The continuous scroll, used instead of the pager when the page turn is Scroll: the chapters it
/// holds (strip, and the laid-out chapters in the same order) and the page views on screen.
@property (nonatomic, strong) UIScrollView *scroller;
@property (nonatomic, strong) RDScrollStrip *strip;
@property (nonatomic, strong) NSMutableArray<RDTextChapter *> *stripChapters;
@property (nonatomic, strong) NSMutableDictionary *scrollPages; // "chapter:page" -> RDTextPageView
@property (nonatomic) BOOL adjustingStrip;
/// The note bubble that is open, if any.
@property (nonatomic, weak) RDNoteCallout *callout;
/// In the scroll: one fixed ribbon in the corner, shown while most of a bookmarked page is on
/// screen (a ribbon on each page would float mid-screen).
@property (nonatomic, strong) UIImageView *ribbonView;
/// In the scroll, where several pages show: the page the last touch went down on.
@property (nonatomic, strong) RDTextPageView *touchedPage;
@property (nonatomic) CGFloat originalBrightness;
@property (nonatomic) BOOL opened;
@property (nonatomic) BOOL turning;
/// While text is selected: the word the long press started on, so dragging extends from it.
@property (nonatomic) NSRange selectionStartWord;
/// The highlight whose menu (Remove) is showing, if any.
@property (nonatomic, strong) RDHighlight *menuHighlight;
/// Highlighter mode: a drag across text highlights it; swipes do not turn pages (edge taps still
/// do).
@property (nonatomic) BOOL highlighting;
@property (nonatomic, strong) UIPanGestureRecognizer *highlighterPan;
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
/// Where the reader is: changed only when the reader turns a page, never by a relayout.
@property (nonatomic, strong) RDLocation *anchor;
/// Source offset where the page the reader turned to ends, or NSNotFound if the anchor is a single
/// place (a jump, the scroll). With the anchor it is what was on screen, so that after the pages
/// change the page showing the most of it can be found.
@property (nonatomic) NSUInteger anchorEnd;
/// Touched only on `queue`: flows by chapter, and laid-out chapters by chapter.
@property (nonatomic, strong) dispatch_queue_t queue;
@property (nonatomic, strong) NSMutableDictionary *flows;
@property (nonatomic, strong) NSMutableDictionary *chapters;
@property (nonatomic, strong) NSMutableArray *chapterOrder; // least recently used first
@end

@implementation RDNativeReaderViewController

- (instancetype)initWithLibrary:(RDLibrary *)library
                           book:(RDBook *)book
                          cache:(RDBookCache *)cache {
    if ((self = [super init])) {
        _library = library;
        _book = book;
        _cache = cache;
        _queue = dispatch_queue_create("dev.local.reader.layout", DISPATCH_QUEUE_SERIAL);
        _flows = [NSMutableDictionary dictionary];
        _chapters = [NSMutableDictionary dictionary];
        _chapterOrder = [NSMutableArray array];
        self.title = book.title;
        self.automaticallyAdjustsScrollViewInsets = NO;
    }
    return self;
}

- (BOOL)prefersStatusBarHidden {
    return YES;
}

// ---- opening the book ----

- (BOOL)openBookReportingTo:(NSString **)problem {
    NSString *file = [self.library filePathForBook:self.book];
    NSError *error = nil;
    RDZipArchive *archive = [RDZipArchive archiveAtPath:file error:&error];
    self.package = archive ? [RDEPUBPackage packageWithArchive:archive error:&error] : nil;
    self.bookDirectory = self.package ? [self.cache directoryForEPUBAtPath:file
                                                                identifier:self.book.identifier
                                                                     error:&error]
                                      : nil;
    if (!self.bookDirectory || self.package.spine.count == 0) {
        *problem = [NSString
            stringWithFormat:@"This book could not be opened.\n\n%@",
                             error.localizedDescription ?: @"The file is missing or damaged."];
        return NO;
    }
    NSMutableArray *lengths = [NSMutableArray array];
    for (NSUInteger i = 0; i < self.package.spine.count; i++) {
        NSData *data = [NSData dataWithContentsOfFile:[self pathOfChapter:i]];
        [lengths addObject:@([RDChapterHTML textLengthOfChapterData:data ?: [NSData data]])];
    }
    self.bookProgress = [[RDBookProgress alloc] initWithChapterLengths:lengths];
    self.store = [RDAnnotationStore storeAtPath:[self.library annotationsPathForBook:self.book]
                                          error:&error];
    if (!self.store) {
        *problem =
            [NSString stringWithFormat:
                          @"Your notes for this book cannot be opened (they may come from a newer "
                          @"version of the app), so it is not opened to avoid damaging them.\n\n%@",
                          error.localizedDescription];
        return NO;
    }
    return YES;
}

- (NSString *)pathOfChapter:(NSUInteger)index {
    RDEPUBItem *item = self.package.spine[index];
    return [self.bookDirectory stringByAppendingPathComponent:item.path];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.settings = [RDReaderSettings settingsFromDictionary:[[NSUserDefaults standardUserDefaults]
                                                                 dictionaryForKey:kSettingsKey]];
    self.originalBrightness = [UIScreen mainScreen].brightness;
    self.view.backgroundColor = [UIColor whiteColor];
    self.automaticallyAdjustsScrollViewInsets =
        NO; // the scroll keeps its insets when the bar shows

    NSString *problem = nil;
    if (![self openBookReportingTo:&problem]) {
        [self showProblem:problem];
        return;
    }
    UITapGestureRecognizer *tap =
        [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleTap:)];
    tap.delegate = self;
    UILongPressGestureRecognizer *press =
        [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(handlePress:)];
    press.delegate = self;
    self.highlighterPan =
        [[UIPanGestureRecognizer alloc] initWithTarget:self
                                                action:@selector(handleHighlighterPan:)];
    self.highlighterPan.enabled = NO;
    self.highlighterPan.delegate = self;
    self.ownGestures = @[ tap, press, self.highlighterPan ];
    [self buildPager];
    NSInteger colour =
        [[NSUserDefaults standardUserDefaults] integerForKey:@"RDLastHighlightColor"];
    self.lastColor = colour >= 0 && colour < 5 ? (NSUInteger)colour : 0;

    [self buildBar];
    [self setUpHandles];

    RDLocation *saved = self.store.position;
    self.anchor = saved && saved.spineIndex < self.package.spine.count
                      ? saved
                      : [RDLocation locationWithSpineIndex:0 offset:0];
    self.opened = YES;

    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    [center addObserver:self
               selector:@selector(saveNow)
                   name:UIApplicationWillResignActiveNotification
                 object:nil];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.navigationController setNavigationBarHidden:YES animated:animated];
    if (self.settings.brightness >= 0)
        [UIScreen mainScreen].brightness = self.settings.brightness;
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    // The first time the size is known: show the saved place.
    if (self.opened && !self.currentPage)
        [self showAnchorAnimated:NO];
    CGFloat width = self.view.bounds.size.width, height = self.view.bounds.size.height;
    UILabel *left = self.edgeHints.firstObject, *right = self.edgeHints.lastObject;
    left.frame = CGRectMake(4, height / 2 - 40, 36, 80);
    right.frame = CGRectMake(width - 40, height / 2 - 40, 36, 80);
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [UIScreen mainScreen].brightness = self.originalBrightness;
    [self saveNow];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)setAnchor:(RDLocation *)anchor {
    _anchor = anchor;
    _anchorEnd = NSNotFound; // whoever knows the end sets it after
}

- (void)showProblem:(NSString *)problem {
    UIAlertController *alert =
        [UIAlertController alertControllerWithTitle:@"Cannot open this book"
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

// ---- laying out chapters (all on `queue`) ----

- (CGSize)textSize {
    CGSize page = self.view.bounds.size;
    return CGSizeMake(page.width - 2 * self.settings.margin,
                      page.height - kTopMargin - kBottomMargin);
}

/// Runs on `queue`.
- (RDTextChapter *)layOutChapter:(NSUInteger)index
                        textSize:(CGSize)textSize
                        settings:(RDReaderSettings *)settings {
    RDTextChapter *chapter = self.chapters[@(index)];
    if (chapter && CGSizeEqualToSize(chapter.textSize, textSize))
        return chapter;
    CFTimeInterval start = CACurrentMediaTime();
    RDTextFlow *flow = self.flows[@(index)];
    if (!flow) {
        NSData *data = [NSData dataWithContentsOfFile:[self pathOfChapter:index]];
        flow = [RDTextFlow flowWithChapterData:data ?: [NSData data]];
        self.flows[@(index)] = flow;
    }
    CFTimeInterval parsed = CACurrentMediaTime();
    chapter = [[RDTextChapter alloc] initWithFlow:flow
                                         settings:settings
                                         textSize:textSize
                                      chapterPath:[self pathOfChapter:index]];
    NSLog(@"RD native: chapter %lu, %lu characters, %lu pages: parse %.0f ms, layout %.0f ms",
          (unsigned long)index, (unsigned long)flow.string.length, (unsigned long)chapter.pageCount,
          (parsed - start) * 1000, (CACurrentMediaTime() - parsed) * 1000);
    self.chapters[@(index)] = chapter;
    [self.chapterOrder removeObject:@(index)];
    [self.chapterOrder addObject:@(index)];
    while (self.chapterOrder.count > kChaptersKept) {
        [self.chapters removeObjectForKey:self.chapterOrder.firstObject];
        [self.chapterOrder removeObjectAtIndex:0];
    }
    return chapter;
}

/// The chapter laid out for the current size, waiting for it if needed.
- (RDTextChapter *)chapterAtIndex:(NSUInteger)index {
    __block RDTextChapter *chapter = nil;
    CGSize textSize = self.textSize;
    RDReaderSettings *settings = self.settings;
    dispatch_sync(self.queue, ^{
        chapter = [self layOutChapter:index textSize:textSize settings:settings];
    });
    return chapter;
}

/// Lays out the chapters either side of `index` in the background, so crossing into them is
/// instant.
- (void)prepareNeighboursOf:(NSUInteger)index {
    CGSize textSize = self.textSize;
    RDReaderSettings *settings = self.settings;
    NSUInteger count = self.package.spine.count;
    dispatch_async(self.queue, ^{
        if (index + 1 < count)
            [self layOutChapter:index + 1 textSize:textSize settings:settings];
        if (index > 0)
            [self layOutChapter:index - 1 textSize:textSize settings:settings];
    });
}

// ---- pages ----

- (UIViewController *)pageControllerForChapter:(NSUInteger)chapterIndex page:(NSUInteger)page {
    RDTextChapter *chapter = [self chapterAtIndex:chapterIndex];
    page = MIN(page, chapter.pageCount - 1);
    NSUInteger offset =
        [chapter.flow sourceOffsetAtIndex:[chapter characterRangeOfPage:page].location];
    double fraction = [self.bookProgress
        fractionAtLocation:[RDLocation locationWithSpineIndex:chapterIndex offset:offset]];
    UIViewController *controller = [[UIViewController alloc] init];
    controller.view =
        [self pageViewForChapter:chapter
                           index:chapterIndex
                            page:page
                           frame:self.view.bounds
                      textOrigin:CGPointMake(self.settings.margin, kTopMargin)
                          footer:[NSString stringWithFormat:@"%.0f%%", fraction * 100]];
    return controller;
}

- (RDTextPageView *)pageViewForChapter:(RDTextChapter *)chapter
                                 index:(NSUInteger)chapterIndex
                                  page:(NSUInteger)page
                                 frame:(CGRect)frame
                            textOrigin:(CGPoint)textOrigin
                                footer:(NSString *)footer {
    RDTextPageView *view = [[RDTextPageView alloc] initWithFrame:frame
                                                         chapter:chapter
                                                    chapterIndex:chapterIndex
                                                            page:page
                                                      textOrigin:textOrigin
                                                          footer:footer
                                                     footerColor:[UIColor colorWithWhite:0.5
                                                                                   alpha:1]];
    view.highlights = [self.store highlightsInSpine:chapterIndex];
    view.bookmarked = [self bookmarksOnPage:view].count > 0;
    return view;
}

/// A pager for the chosen page turn, replacing any old one. Curl pages are double-sided so the
/// curl shows our own back (theme paper) instead of iOS's white; slides need no back.
- (void)buildPager {
    if (self.pager) {
        [self.pager willMoveToParentViewController:nil];
        [self.pager.view removeFromSuperview];
        [self.pager removeFromParentViewController];
        self.pager = nil;
    }
    [self.scroller removeFromSuperview];
    self.scroller = nil;
    [self.ribbonView removeFromSuperview];
    self.ribbonView = nil;
    self.strip = nil;
    self.stripChapters = nil;
    self.scrollPages = nil;
    self.touchedPage = nil;
    self.turning = NO;
    RDPageTurn turn = self.settings.pageTurn;
    if (turn == RDPageTurnScroll) {
        [self buildScroller];
        return;
    }
    self.pager = [[UIPageViewController alloc]
        initWithTransitionStyle:turn == RDPageTurnCurl ? UIPageViewControllerTransitionStylePageCurl
                                                       : UIPageViewControllerTransitionStyleScroll
          navigationOrientation:UIPageViewControllerNavigationOrientationHorizontal
                        options:nil];
    self.pager.doubleSided = turn == RDPageTurnCurl;
    self.pager.dataSource = self;
    self.pager.delegate = self;
    [self addChildViewController:self.pager];
    self.pager.view.frame = self.view.bounds;
    self.pager.view.autoresizingMask =
        UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view insertSubview:self.pager.view atIndex:0];
    [self.pager didMoveToParentViewController:self];
    // Our own tap decides: left fifth back, right fifth forward, the rest shows the bar. The
    // curl's edge taps would compete with it; its swipes stay.
    for (UIGestureRecognizer *recognizer in self.pager.gestureRecognizers)
        if ([recognizer isKindOfClass:[UITapGestureRecognizer class]])
            recognizer.enabled = NO;
    for (UIGestureRecognizer *recognizer in self.ownGestures)
        [self.pager.view addGestureRecognizer:recognizer];
    if (self.highlighting)
        [self setPageTurningEnabled:NO];
}

- (RDTextPageView *)currentPage {
    if (self.scroller) {
        if (self.touchedPage.superview)
            return self.touchedPage;
        return [self scrollPageAtY:self.scroller.contentOffset.y + kTopMargin];
    }
    // Found by type: during and after an animated turn the pager may also hold a page back.
    for (UIViewController *controller in self.pager.viewControllers)
        if ([controller.view isKindOfClass:[RDTextPageView class]])
            return (RDTextPageView *)controller.view;
    return nil;
}

// A double-sided curl walks front, back, front, back... when the app sets a page itself it passes
// only the front (iOS 9 refuses two for a spine at the edge).

- (UIViewController *)backOf:(UIViewController *)front {
    UIViewController *back = [[UIViewController alloc] init];
    back.view = [[RDTextPageBackView alloc] initWithFrame:self.view.bounds
                                                    front:(RDTextPageView *)front.view];
    return back;
}

- (UIViewController *)frontAfter:(RDTextPageView *)page {
    if (page.page + 1 < page.chapter.pageCount)
        return [self pageControllerForChapter:page.chapterIndex page:page.page + 1];
    if (page.chapterIndex + 1 >= self.package.spine.count)
        return nil;
    return [self pageControllerForChapter:page.chapterIndex + 1 page:0];
}

- (UIViewController *)frontBefore:(RDTextPageView *)page {
    if (page.page > 0)
        return [self pageControllerForChapter:page.chapterIndex page:page.page - 1];
    if (page.chapterIndex == 0)
        return nil;
    return [self pageControllerForChapter:page.chapterIndex - 1 page:NSUIntegerMax];
}

- (UIViewController *)pageViewController:(UIPageViewController *)pageViewController
      viewControllerBeforeViewController:(UIViewController *)viewController {
    if ([viewController.view isKindOfClass:[RDTextPageBackView class]]) {
        RDTextPageView *front = [(RDTextPageBackView *)viewController.view front];
        return [self pageControllerForChapter:front.chapterIndex page:front.page];
    }
    UIViewController *previous = [self frontBefore:(RDTextPageView *)viewController.view];
    return previous && pageViewController.doubleSided ? [self backOf:previous] : previous;
}

- (UIViewController *)pageViewController:(UIPageViewController *)pageViewController
       viewControllerAfterViewController:(UIViewController *)viewController {
    if ([viewController.view isKindOfClass:[RDTextPageBackView class]])
        return [self frontAfter:[(RDTextPageBackView *)viewController.view front]];
    if (!pageViewController.doubleSided)
        return [self frontAfter:(RDTextPageView *)viewController.view];
    // No back to curl over at the end of the book.
    return [self frontAfter:(RDTextPageView *)viewController.view] ? [self backOf:viewController]
                                                                   : nil;
}

- (void)pageViewController:(UIPageViewController *)pageViewController
    willTransitionToViewControllers:(NSArray<UIViewController *> *)pendingViewControllers {
    self.turning = YES;
}

- (void)pageViewController:(UIPageViewController *)pageViewController
         didFinishAnimating:(BOOL)finished
    previousViewControllers:(NSArray<UIViewController *> *)previousViewControllers
        transitionCompleted:(BOOL)completed {
    self.turning = NO;
    if (completed)
        [self readerMovedToCurrentPage];
}

/// The reader turned to another page: it becomes the anchor.
- (void)readerMovedToCurrentPage {
    if (self.scroller) {
        [self scrollerMoved];
        return;
    }
    RDTextPageView *page = self.currentPage;
    if (!page)
        return; // never record a made-up place
    NSRange shown = [page.chapter characterRangeOfPage:page.page];
    self.anchor =
        [RDLocation locationWithSpineIndex:page.chapterIndex
                                    offset:[page.chapter.flow sourceOffsetAtIndex:shown.location]];
    self.anchorEnd = [page.chapter.flow sourceOffsetAtIndex:NSMaxRange(shown)];
    [self prepareNeighboursOf:page.chapterIndex];
    [self saveNow];
}

/// Shows the page holding the anchor, for the current size (after opening or rotating).
- (void)showAnchorAnimated:(BOOL)animated {
    if (self.scroller) {
        [self showAnchorInScroller];
        return;
    }
    CFTimeInterval start = CACurrentMediaTime();
    RDTextChapter *chapter = [self chapterAtIndex:self.anchor.spineIndex];
    NSUInteger from = [chapter.flow indexAtSourceOffset:self.anchor.offset], page;
    if (self.anchorEnd != NSNotFound) {
        // The page that shows the most of what was on screen, not the one holding its first line.
        NSMutableArray *starts = [NSMutableArray array];
        for (NSUInteger i = 0; i < chapter.pageCount; i++)
            [starts addObject:@([chapter characterRangeOfPage:i].location)];
        NSUInteger to = MAX(from, [chapter.flow indexAtSourceOffset:self.anchorEnd]);
        page = [RDPageOverlap pageForRange:NSMakeRange(from, to - from)
                                pageStarts:starts
                                     total:chapter.flow.string.length];
    } else {
        page = [chapter pageForCharacterIndex:from];
        self.anchorEnd =
            [chapter.flow sourceOffsetAtIndex:NSMaxRange([chapter characterRangeOfPage:page])];
    }
    UIViewController *front = [self pageControllerForChapter:self.anchor.spineIndex page:page];
    [self.pager setViewControllers:@[ front ]
                         direction:UIPageViewControllerNavigationDirectionForward
                          animated:animated
                        completion:nil];
    NSLog(@"RD native: showed chapter %lu page %lu in %.0f ms",
          (unsigned long)self.anchor.spineIndex, (unsigned long)page,
          (CACurrentMediaTime() - start) * 1000);
    [self prepareNeighboursOf:self.anchor.spineIndex];
    [self refreshBar];
}

- (void)turnForward:(BOOL)forward {
    if (self.scroller) {
        [self scrollScreenForward:forward];
        return;
    }
    UIViewController *next =
        forward ? [self frontAfter:self.currentPage] : [self frontBefore:self.currentPage];
    if (!next || self.turning)
        return;
    self.turning = YES;
    __weak typeof(self) weakSelf = self;
    // An animated two-sided curl needs the sheet it lands on, front and back (iOS 9 throws
    // otherwise); without animation it takes the front alone.
    [self.pager
        setViewControllers:self.pager.doubleSided ? @[ next, [self backOf:next] ] : @[ next ]
                 direction:forward ? UIPageViewControllerNavigationDirectionForward
                                   : UIPageViewControllerNavigationDirectionReverse
                  animated:YES
                completion:^(BOOL finished) {
                    weakSelf.turning = NO;
                    [weakSelf readerMovedToCurrentPage];
                }];
}

// ---- the continuous scroll ----
// Pages are stacked edge to edge, each as tall as the text area, so the text runs on; the page's
// top and bottom margins become the scroll's insets. "The reading line" is the top of the text
// area on screen: the anchor is the character there.

- (void)buildScroller {
    self.scroller = [[UIScrollView alloc] initWithFrame:self.view.bounds];
    self.scroller.autoresizingMask =
        UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.scroller.contentInset = UIEdgeInsetsMake(kTopMargin, 0, kBottomMargin, 0);
    self.scroller.showsHorizontalScrollIndicator = NO;
    self.scroller.delegate = self;
    self.scrollPages = [NSMutableDictionary dictionary];
    [self.view insertSubview:self.scroller atIndex:0];
    self.ribbonView = [[UIImageView alloc] initWithImage:[RDTextPageView ribbonImage]];
    self.ribbonView.frame = CGRectMake(self.view.bounds.size.width - 72, 0, 40, 60);
    self.ribbonView.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
    self.ribbonView.hidden = YES;
    [self.view insertSubview:self.ribbonView aboveSubview:self.scroller];
    for (UIGestureRecognizer *recognizer in self.ownGestures)
        [self.scroller addGestureRecognizer:recognizer];
    if (self.highlighting)
        [self setPageTurningEnabled:NO];
}

- (CGFloat)rowHeight {
    return self.textSize.height;
}

- (RDTextPageView *)scrollPageAtY:(CGFloat)y {
    RDTextPageView *any = nil;
    for (RDTextPageView *page in self.scrollPages.allValues) {
        if (y >= CGRectGetMinY(page.frame) && y < CGRectGetMaxY(page.frame))
            return page;
        any = page;
    }
    return any;
}

- (void)showAnchorInScroller {
    for (UIView *view in self.scrollPages.allValues)
        [view removeFromSuperview];
    [self.scrollPages removeAllObjects];
    self.touchedPage = nil;
    NSUInteger index = self.anchor.spineIndex;
    RDTextChapter *chapter = [self chapterAtIndex:index];
    self.strip = [[RDScrollStrip alloc] initWithChapter:index pageCount:chapter.pageCount];
    self.stripChapters = [NSMutableArray arrayWithObject:chapter];
    // The next chapter too, so an anchor near the chapter's end is not held up by its bottom.
    if (index + 1 < self.package.spine.count) {
        RDTextChapter *next = [self chapterAtIndex:index + 1];
        [self.strip appendChapterWithPageCount:next.pageCount];
        [self.stripChapters addObject:next];
    }
    self.scroller.backgroundColor = chapter.backgroundColor;
    self.scroller.contentSize =
        CGSizeMake(self.scroller.bounds.size.width, self.strip.rowCount * self.rowHeight);
    // The anchor's line goes on the reading line.
    NSUInteger character = [chapter.flow indexAtSourceOffset:self.anchor.offset];
    NSUInteger page = [chapter pageForCharacterIndex:character];
    CGFloat lineTop = 0;
    if (character < chapter.flow.string.length) {
        NSUInteger glyph = [chapter.layoutManager glyphIndexForCharacterAtIndex:character];
        lineTop = [chapter.layoutManager lineFragmentRectForGlyphAtIndex:glyph effectiveRange:NULL]
                      .origin.y;
    }
    [self scrollToY:page * self.rowHeight + lineTop - kTopMargin animated:NO];
    [self scrollViewDidScroll:self.scroller]; // in case the offset did not change
    [self prepareNeighboursOf:index];
    [self refreshBar];
}

/// Scrolls to content offset `y`, kept within the content and its insets.
- (void)scrollToY:(CGFloat)y animated:(BOOL)animated {
    UIScrollView *scroller = self.scroller;
    CGFloat top = -scroller.contentInset.top;
    CGFloat bottom = MAX(top, scroller.contentSize.height + scroller.contentInset.bottom -
                                  scroller.bounds.size.height);
    [scroller setContentOffset:CGPointMake(0, MIN(MAX(y, top), bottom)) animated:animated];
}

/// An edge tap: one screen on, keeping a line of the last one.
- (void)scrollScreenForward:(BOOL)forward {
    CGFloat step = self.rowHeight - self.settings.fontSize * self.settings.lineSpacing;
    [self scrollToY:self.scroller.contentOffset.y + (forward ? step : -step) animated:YES];
}

- (void)scrollViewDidScroll:(UIScrollView *)scrollView {
    [self.menu dismiss]; // it points at a spot that is moving
    if (scrollView != self.scroller || !self.strip || self.adjustingStrip)
        return;
    self.adjustingStrip = YES; // moving the offset below scrolls again
    [self growAndTrimStrip];
    self.adjustingStrip = NO;
    [self tileScroller];
}

/// Adds the chapter before or after when the screen comes within a screen of the strip's ends, and
/// drops chapters well off screen, moving the offset so nothing on screen moves.
- (void)growAndTrimStrip {
    CGFloat row = self.rowHeight, height = self.scroller.bounds.size.height;
    CGFloat y = self.scroller.contentOffset.y, shift = 0;
    NSUInteger rows = self.strip.rowCount;
    if (y < height && self.strip.firstChapter > 0) {
        NSUInteger index = self.strip.firstChapter - 1;
        RDTextChapter *before = [self chapterAtIndex:index];
        [self.strip prependChapterWithPageCount:before.pageCount];
        [self.stripChapters insertObject:before atIndex:0];
        shift += before.pageCount * row;
        [self prepareNeighboursOf:index];
    }
    if (self.strip.rowCount * row - (y + shift + height) < height &&
        self.strip.lastChapter + 1 < self.package.spine.count) {
        NSUInteger index = self.strip.lastChapter + 1;
        RDTextChapter *after = [self chapterAtIndex:index];
        [self.strip appendChapterWithPageCount:after.pageCount];
        [self.stripChapters addObject:after];
        [self prepareNeighboursOf:index];
    }
    while (self.strip.chapterCount > 3) {
        CGFloat top = y + shift;
        if (self.stripChapters.firstObject.pageCount * row < top - height) {
            shift -= [self.strip dropFirstChapter] * row;
            [self.stripChapters removeObjectAtIndex:0];
        } else if ((self.strip.rowCount - self.stripChapters.lastObject.pageCount) * row >
                   top + 2 * height) {
            [self.strip dropLastChapter];
            [self.stripChapters removeLastObject];
        } else {
            break;
        }
    }
    if (rows == self.strip.rowCount && shift == 0)
        return;
    self.scroller.contentSize =
        CGSizeMake(self.scroller.bounds.size.width, self.strip.rowCount * row);
    if (shift != 0)
        self.scroller.contentOffset = CGPointMake(0, y + shift);
}

/// Puts a page view on each row that shows and takes the others away.
- (void)tileScroller {
    CGFloat row = self.rowHeight, y = self.scroller.contentOffset.y;
    NSInteger first = MAX(0, (NSInteger)floor(y / row));
    NSInteger last = MIN((NSInteger)self.strip.rowCount - 1,
                         (NSInteger)floor((y + self.scroller.bounds.size.height) / row));
    NSMutableDictionary *shown = [NSMutableDictionary dictionary];
    for (NSInteger i = first; i <= last; i++) {
        NSUInteger chapterIndex = 0, page = 0;
        if (![self.strip getChapter:&chapterIndex page:&page atRow:(NSUInteger)i])
            break;
        NSString *key = [NSString
            stringWithFormat:@"%lu:%lu", (unsigned long)chapterIndex, (unsigned long)page];
        CGRect frame = CGRectMake(0, i * row, self.scroller.bounds.size.width, row);
        RDTextPageView *view = self.scrollPages[key];
        if (view) {
            view.frame = frame;
        } else {
            view =
                [self pageViewForChapter:self.stripChapters[chapterIndex - self.strip.firstChapter]
                                   index:chapterIndex
                                    page:page
                                   frame:frame
                              textOrigin:CGPointMake(self.settings.margin, 0)
                                  footer:@""];
            view.autoresizingMask = UIViewAutoresizingNone;
            view.bookmarked = NO; // the scroll shows one ribbon of its own
            [self.scroller addSubview:view];
        }
        shown[key] = view;
    }
    for (NSString *key in self.scrollPages)
        if (!shown[key])
            [self.scrollPages[key] removeFromSuperview];
    self.scrollPages = shown;
    [self updateScrollRibbon];
}

/// The page most of the text area shows: the rows are as tall as it, so it is the one the middle of
/// the text area is on. Nil outside the scroll.
- (RDTextPageView *)dominantScrollPage {
    CGFloat middle = self.scroller.contentOffset.y + kTopMargin + self.rowHeight / 2;
    for (RDTextPageView *page in self.scrollPages.allValues)
        if (middle >= CGRectGetMinY(page.frame) && middle < CGRectGetMaxY(page.frame))
            return page;
    return nil;
}

/// The page Bookmark acts on.
- (RDTextPageView *)bookmarkPage {
    return self.scroller ? self.dominantScrollPage : self.currentPage;
}

- (void)updateScrollRibbon {
    RDTextPageView *page = self.dominantScrollPage;
    self.ribbonView.hidden = !(page && [self bookmarksOnPage:page].count > 0);
}

/// The scroll came to rest: the character on the reading line becomes the anchor.
- (void)scrollerMoved {
    CGFloat line = self.scroller.contentOffset.y + kTopMargin;
    RDTextPageView *page = [self scrollPageAtY:line];
    if (!page)
        return;
    NSUInteger index = [page characterIndexAtPoint:CGPointMake(self.settings.margin + 1,
                                                               line - CGRectGetMinY(page.frame) + 1)
                                           nearest:YES];
    if (index == NSNotFound)
        index = [page.chapter characterRangeOfPage:page.page].location;
    self.anchor = [RDLocation locationWithSpineIndex:page.chapterIndex
                                              offset:[page.chapter.flow sourceOffsetAtIndex:index]];
    [self saveNow];
}

- (void)scrollViewDidEndDecelerating:(UIScrollView *)scrollView {
    if (scrollView == self.scroller)
        [self scrollerMoved];
}

- (void)scrollViewDidEndDragging:(UIScrollView *)scrollView willDecelerate:(BOOL)decelerate {
    if (scrollView == self.scroller && !decelerate)
        [self scrollerMoved];
}

- (void)scrollViewDidEndScrollingAnimation:(UIScrollView *)scrollView {
    if (scrollView == self.scroller)
        [self scrollerMoved];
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
        NSRange selection = weakSelf.currentPage.selection;
        if (selection.length)
            [weakSelf showMenuForRange:selection.location end:NSMaxRange(selection)];
    };
}

/// Puts the handles on the ends of the selection (not on a highlight that was tapped).
- (void)showHandles {
    RDTextPageView *page = self.currentPage;
    NSArray<NSValue *> *lines = page.selection.length && !self.menuHighlight
                                    ? [page lineRectsForCharacterRange:page.selection]
                                    : nil;
    if (!lines.count) {
        [self.handles hide];
        return;
    }
    self.handles.colour = [RDLibraryTheme colorFromHex:self.settings.theme.accentRGB];
    [self.handles showFirstLine:[page convertRect:lines.firstObject.CGRectValue toView:self.view]
                       lastLine:[page convertRect:lines.lastObject.CGRectValue toView:self.view]];
}

/// A handle is dragged: its end of the selection goes to the word under the finger, the other end
/// stays where it was.
- (void)moveHandle:(BOOL)start to:(CGPoint)point {
    RDTextPageView *page = self.currentPage;
    NSRange selection = page.selection;
    NSUInteger index = [page characterIndexAtPoint:[page convertPoint:point fromView:self.view]
                                           nearest:YES];
    if (!selection.length || index == NSNotFound)
        return;
    RDTextFlow *flow = page.chapter.flow;
    NSRange other = [flow wordRangeAtIndex:start ? NSMaxRange(selection) - 1 : selection.location];
    page.selection = NSUnionRange([flow wordRangeAtIndex:index], other);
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
                        label:@"Text settings"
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
    self.bookmarkButton = [self.bar addToolWithIcon:[RDLibraryIcons bookmark]
                                              label:@"Bookmark"
                                             target:self
                                             action:@selector(toggleBookmark)];
    [self.bar addToolWithIcon:[RDLibraryIcons notes]
                        label:@"Notes"
                       target:self
                       action:@selector(showAnnotations)];
    [self colourBar];
    [self.view addSubview:self.bar];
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
}

- (void)colourBar {
    RDReaderTheme *theme = self.settings.theme;
    UIColor *ink = [RDLibraryTheme colorFromHex:theme.inkRGB];
    [self.bar useInk:ink paper:[RDLibraryTheme colorFromHex:theme.paperRGB]];
    for (UILabel *hint in self.edgeHints)
        hint.textColor = ink;
}

/// The chapter under the title, and whether this page is bookmarked.
- (void)refreshBar {
    self.bar.subtitle = [RDLibraryQuery titleForSpineIndex:self.anchor.spineIndex
                                                   entries:self.package.toc];
    RDTextPageView *page = [self bookmarkPage];
    BOOL marked = page && [self bookmarksOnPage:page].count > 0;
    [self.bookmarkButton
        setImage:marked ? [[RDLibraryIcons bookmarkFilled]
                              imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal]
                        : [RDLibraryIcons bookmark]
        forState:UIControlStateNormal];
}

- (void)setBarShown:(BOOL)shown {
    [self.bar setShown:shown animated:YES];
    if (!shown)
        return;
    // The tap zones at the two edges, made visible for a moment.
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

// ---- taps, contents, rotation ----

- (void)handleTap:(UITapGestureRecognizer *)tap {
    // A tap first puts away a selection or a menu.
    if (self.currentPage.selection.length || self.menuHighlight) {
        [self clearSelection];
        return;
    }
    CGPoint onPage = [tap locationInView:self.currentPage];
    NSArray<RDHighlight *> *notes = [self.currentPage notesAtPoint:onPage];
    if (notes.count == 1) {
        [self showCalloutForNote:notes.firstObject onPage:self.currentPage];
        return;
    }
    if (notes.count > 1) {
        [self chooseAmongNotes:notes];
        return;
    }
    RDHighlight *highlight = [self.currentPage highlightAtPoint:onPage];
    if (highlight) {
        self.menuHighlight = highlight;
        NSRange range = [self.currentPage rangeOfHighlight:highlight];
        [self showMenuForRange:range.location end:NSMaxRange(range)];
        return;
    }
    CGFloat x = [tap locationInView:self.view].x, width = self.view.bounds.size.width;
    if (x < width * kTurnZone)
        [self turnForward:NO];
    else if (x > width * (1 - kTurnZone))
        [self turnForward:YES];
    else if (!self.highlighting) // the bar stays while highlighting: its button stops it
        [self setBarShown:!self.bar.shown];
}

// ---- selecting text ----

/// While text is selected the pages must not turn under the finger.
- (void)setPageTurningEnabled:(BOOL)enabled {
    for (UIGestureRecognizer *recognizer in self.pager.gestureRecognizers)
        if (![recognizer isKindOfClass:[UITapGestureRecognizer class]])
            recognizer.enabled = enabled;
    // A sliding pager swipes with its own scroll view instead.
    for (UIView *view in self.pager.view.subviews)
        if ([view isKindOfClass:[UIScrollView class]])
            [(UIScrollView *)view setScrollEnabled:enabled];
    self.scroller.scrollEnabled = enabled;
}

- (void)handlePress:(UILongPressGestureRecognizer *)press {
    RDTextPageView *page = self.currentPage;
    CGPoint point = [press locationInView:page];
    switch (press.state) {
    case UIGestureRecognizerStateBegan: {
        [self clearSelection];
        NSUInteger index = [page characterIndexAtPoint:point nearest:NO];
        if (index == NSNotFound)
            return;
        self.selectionStartWord = [page.chapter.flow wordRangeAtIndex:index];
        page.selectionColor = nil; // a selection, not the highlighter
        page.selection = self.selectionStartWord;
        [self setPageTurningEnabled:NO];
        break;
    }
    case UIGestureRecognizerStateChanged: {
        if (!page.selection.length)
            return;
        NSUInteger index = [page characterIndexAtPoint:point nearest:YES];
        if (index != NSNotFound)
            page.selection =
                NSUnionRange(self.selectionStartWord, [page.chapter.flow wordRangeAtIndex:index]);
        break;
    }
    case UIGestureRecognizerStateEnded:
        if (page.selection.length) {
            [self showMenuForRange:page.selection.location end:NSMaxRange(page.selection)];
            [self showHandles];
        }
        break;
    default:
        break;
    }
}

- (void)showMenuForRange:(NSUInteger)start end:(NSUInteger)end {
    RDTextPageView *page = self.currentPage;
    CGRect box = [page rectForCharacterRange:NSMakeRange(start, end - start)];
    if (CGRectIsNull(box))
        return;
    [self showSelectionMenuAt:[page convertRect:box toView:self.view]];
}

- (void)clearSelection {
    self.currentPage.selection = NSMakeRange(0, 0);
    self.touchedPage.selection = NSMakeRange(0, 0); // may have scrolled off

    self.menuHighlight = nil;
    [self.menu dismiss];
    [self.handles hide];
    [self setPageTurningEnabled:!self.highlighting];
}

// ---- highlighter mode ----

static NSArray *HighlightColorNames(void) {
    return @[ @"Yellow", @"Green", @"Blue", @"Pink", @"Orange" ];
}

/// Off: pick a colour, then highlighting starts in it. On: stops.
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
    NSArray *names = HighlightColorNames();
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

- (void)startHighlightingInColor:(NSUInteger)color {
    [self clearSelection];
    self.highlighting = YES;
    self.highlighterColor = color;
    self.highlighterPan.enabled = YES;
    [self setPageTurningEnabled:NO];
    // The button fills with the highlight colour, so the bar shows what colour is on.
    [self.bar setTool:self.highlighterButton
          activeColor:[[RDTextPageView highlightColor:color] colorWithAlphaComponent:1]];
}

- (void)stopHighlighting {
    self.highlighting = NO;
    self.highlighterPan.enabled = NO;
    [self.bar setTool:self.highlighterButton activeColor:nil];
    [self clearSelection];
}

/// Dragging over text in highlighter mode: whole words from where the finger went down to where it
/// is, saved as a highlight when the finger lifts.
- (void)handleHighlighterPan:(UIPanGestureRecognizer *)pan {
    RDTextPageView *page = self.currentPage;
    switch (pan.state) {
    case UIGestureRecognizerStateBegan: {
        // Where the finger went down, not where the pan was recognised a little later.
        CGPoint start = [pan locationInView:page];
        CGPoint moved = [pan translationInView:page];
        start = CGPointMake(start.x - moved.x, start.y - moved.y);
        NSUInteger index = [page characterIndexAtPoint:start nearest:NO];
        if (index == NSNotFound)
            return;
        self.selectionStartWord = [page.chapter.flow wordRangeAtIndex:index];
        page.selectionColor = [RDTextPageView highlightColor:self.highlighterColor];
        page.selection = self.selectionStartWord;
        break;
    }
    case UIGestureRecognizerStateChanged: {
        if (!page.selection.length)
            return;
        NSUInteger index = [page characterIndexAtPoint:[pan locationInView:page] nearest:YES];
        if (index != NSNotFound)
            page.selection =
                NSUnionRange(self.selectionStartWord, [page.chapter.flow wordRangeAtIndex:index]);
        break;
    }
    case UIGestureRecognizerStateEnded:
        if (page.selection.length) {
            [self addHighlightFromSelectionInColor:self.highlighterColor];
            [self highlightsChanged];
        }
        break;
    default:
        [self clearSelection];
        break;
    }
}

- (NSString *)selectedText {
    RDTextPageView *page = self.currentPage;
    return [page.chapter.flow.string substringWithRange:page.selection];
}

- (void)copy:(id)sender {
    [UIPasteboard generalPasteboard].string = self.selectedText;
    [self clearSelection];
}

- (void)defineSelection:(id)sender {
    RDTextPageView *page = self.currentPage;
    UIReferenceLibraryViewController *dictionary =
        [[UIReferenceLibraryViewController alloc] initWithTerm:self.selectedText];
    dictionary.modalPresentationStyle = UIModalPresentationPopover;
    dictionary.popoverPresentationController.sourceView = page;
    dictionary.popoverPresentationController.sourceRect =
        [page rectForCharacterRange:page.selection];
    [self clearSelection];
    [self presentViewController:dictionary animated:YES completion:nil];
}

/// Saves the selection as a highlight and returns it.
- (RDHighlight *)addHighlightFromSelectionInColor:(NSUInteger)color {
    RDTextPageView *page = self.currentPage;
    RDTextFlow *flow = page.chapter.flow;
    return [self.store
        addHighlightInSpine:page.chapterIndex
                      start:[flow sourceOffsetAtIndex:page.selection.location]
                        end:[flow sourceOffsetAtIndex:NSMaxRange(page.selection) - 1] + 1
                      quote:self.selectedText
                 colorIndex:color];
}

- (void)highlightSelection:(id)sender {
    [self addHighlightFromSelectionInColor:self.lastColor];
    [self highlightsChanged];
}

- (void)editNote:(id)sender {
    RDHighlight *highlight = self.menuHighlight;
    if (!highlight) {
        // Writing a note on a selection highlights it first.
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
    RDNoteViewController *editor = [[RDNoteViewController alloc]
        initWithQuote:highlight.quote
                 note:highlight.note ?: @""
               onSave:^(NSString *text) {
                   [weakSelf.store setNote:text forHighlightWithIdentifier:identifier];
                   [weakSelf highlightsChanged];
               }];
    UINavigationController *navigation =
        [[UINavigationController alloc] initWithRootViewController:editor];
    navigation.modalPresentationStyle = UIModalPresentationFormSheet;
    [self presentViewController:navigation animated:YES completion:nil];
}

/// A note shows in a bubble by its margin icon, with an Edit button for the editor.
- (void)showCalloutForNote:(RDHighlight *)note onPage:(RDTextPageView *)page {
    __weak typeof(self) weakSelf = self;
    RDReaderTheme *theme = self.settings.theme;
    [self.callout dismiss];
    self.callout = [RDNoteCallout showInView:self.view
                                      anchor:[page convertRect:[page iconRectForNotes:@[ note ]]
                                                        toView:self.view]
                                       title:[RDLibraryQuery excerptOfText:note.quote maxLength:70]
                                        text:note.note
                                       paper:[RDLibraryTheme colorFromHex:theme.paperRGB]
                                         ink:[RDLibraryTheme colorFromHex:theme.inkRGB]
                                      accent:[RDLibraryTheme colorFromHex:theme.accentRGB]
                                      onEdit:^{
                                          [weakSelf openNoteForHighlight:note];
                                      }];
}

/// Several notes share one margin icon: pick which to open.
- (void)chooseAmongNotes:(NSArray<RDHighlight *> *)notes {
    UIAlertController *sheet =
        [UIAlertController alertControllerWithTitle:nil
                                            message:nil
                                     preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    for (RDHighlight *note in notes) {
        NSString *title = note.note.length > 60
                              ? [[note.note substringToIndex:60] stringByAppendingString:@"…"]
                              : note.note;
        [sheet addAction:[UIAlertAction actionWithTitle:title
                                                  style:UIAlertActionStyleDefault
                                                handler:^(UIAlertAction *action) {
                                                    [weakSelf openNoteForHighlight:note];
                                                }]];
    }
    RDTextPageView *page = self.currentPage;
    sheet.popoverPresentationController.sourceView = page;
    sheet.popoverPresentationController.sourceRect = [page rectForHighlight:notes.firstObject];
    [self presentViewController:sheet animated:YES completion:nil];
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
    [self refreshBar];
    NSError *error = nil;
    if (![self.store save:&error])
        NSLog(@"RD could not save annotations: %@", error);
    RDTextPageView *current = self.currentPage;
    NSArray *pages = self.scroller ? self.scrollPages.allValues : (current ? @[ current ] : @[]);
    for (RDTextPageView *page in pages) {
        page.highlights = [self.store highlightsInSpine:page.chapterIndex];
        page.bookmarked = !self.scroller && [self bookmarksOnPage:page].count > 0;
    }
    [self updateScrollRibbon];
    [self clearSelection];
}

// ---- bookmarks and the list ----

- (NSArray<RDBookmark *> *)bookmarksOnPage:(RDTextPageView *)page {
    RDTextFlow *flow = page.chapter.flow;
    NSRange characters = [page.chapter characterRangeOfPage:page.page];
    return [self.store bookmarksInSpine:page.chapterIndex
                                   from:[flow sourceOffsetAtIndex:characters.location]
                                     to:[flow sourceOffsetAtIndex:NSMaxRange(characters)]];
}

/// Marks the page, or unmarks it if it is marked.
- (void)toggleBookmark {
    RDTextPageView *page = self.bookmarkPage;
    if (!page)
        return;
    NSArray *marks = [self bookmarksOnPage:page];
    if (marks.count) {
        for (RDBookmark *mark in marks)
            [self.store removeBookmarkWithIdentifier:mark.identifier];
    } else {
        NSUInteger start = [page.chapter characterRangeOfPage:page.page].location;
        [self.store
            addBookmarkAtLocation:[RDLocation locationWithSpineIndex:page.chapterIndex
                                                              offset:[page.chapter.flow
                                                                         sourceOffsetAtIndex:start]]
                            label:nil];
    }
    [self highlightsChanged];
}

- (void)showAnnotations {
    __weak typeof(self) weakSelf = self;
    RDAnnotationsViewController *list = [[RDAnnotationsViewController alloc]
        initWithAnnotations:self.store.annotationsInReadingOrder
        contents:self.package.toc
        onSelect:^(RDLocation *location) {
            [weakSelf goToLocation:location];
        }
        onDelete:^(id annotation) {
            if ([annotation isKindOfClass:[RDBookmark class]])
                [weakSelf.store removeBookmarkWithIdentifier:[annotation identifier]];
            else
                [weakSelf.store removeHighlightWithIdentifier:[annotation identifier]];
            [weakSelf highlightsChanged];
        }];
    [list useTheme:self.settings.theme];
    UINavigationController *navigation = RDThemedSheet(list, self.settings.theme);
    [self presentViewController:navigation animated:YES completion:nil];
}

- (void)goToLocation:(RDLocation *)location {
    if (location.spineIndex >= self.package.spine.count)
        return;
    if (!self.highlighting) // its off button lives on the bar
        [self setBarShown:NO];
    self.anchor = location;
    [self showAnchorAnimated:NO];
    [self saveNow];
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer
       shouldReceiveTouch:(UITouch *)touch {
    // In the scroll, the page a touch lands on is the one it acts on; a selection keeps its page
    // until it is put away.
    if (self.scroller && !self.touchedPage.selection.length && !self.menuHighlight) {
        UIView *hit = [self.scroller hitTest:[touch locationInView:self.scroller] withEvent:nil];
        self.touchedPage = [hit isKindOfClass:[RDTextPageView class]] ? (RDTextPageView *)hit : nil;
    }
    return YES;
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer
    shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)other {
    return NO;
}

- (void)showContents {
    __weak typeof(self) weakSelf = self;
    RDContentsViewController *contents =
        [[RDContentsViewController alloc] initWithEntries:self.package.toc
                                        currentSpineIndex:self.anchor.spineIndex
                                                 onSelect:^(RDEPUBTOCEntry *entry) {
                                                     [weakSelf goToEntry:entry];
                                                 }];
    // It closes itself (Done, or after a pick), so it is shown as a sheet, not pushed.
    [contents useTheme:self.settings.theme];
    UINavigationController *navigation = RDThemedSheet(contents, self.settings.theme);
    [self presentViewController:navigation animated:YES completion:nil];
}

- (void)showSettings:(UIButton *)button {
    [self.panel dismiss];
    __weak typeof(self) weakSelf = self;
    UIButton *aa = button;
    self.panel = [RDSettingsPanel showInView:self.view
        anchor:[self.view convertRect:button.bounds fromView:button]
        settings:self.settings
        fixedLayout:NO
        onChange:^(RDReaderSettings *changed) {
            [weakSelf applySettings:changed];
        }
        onClose:^{
            [weakSelf.bar setTool:aa activeColor:nil];
        }];
    [self.bar setTool:button
          activeColor:[RDLibraryTheme colorFromHex:self.settings.theme.accentRGB]];
}

- (void)applySettings:(RDReaderSettings *)settings {
    BOOL relayout = ![settings.layoutKey isEqualToString:self.settings.layoutKey];
    BOOL newTurn = settings.pageTurn != self.settings.pageTurn;
    self.settings = settings;
    [self colourBar];
    [[NSUserDefaults standardUserDefaults] setObject:settings.dictionaryRepresentation
                                              forKey:kSettingsKey];
    if (newTurn) {
        [self buildPager];
        [self showAnchorAnimated:NO];
    }
    if (!relayout)
        return; // brightness or page turn only
    // Pages laid out for the old look are useless. Anything already queued finishes first (the
    // queue is serial), so nothing stale survives this.
    dispatch_sync(self.queue, ^{
        [self.chapters removeAllObjects];
        [self.chapterOrder removeAllObjects];
    });
    // The anchor does not move, so A+ then A- comes back to the same page.
    [self showAnchorAnimated:NO];
}

- (void)goToEntry:(RDEPUBTOCEntry *)entry {
    if (!self.highlighting) // its off button lives on the bar
        [self setBarShown:NO];
    if (entry.spineIndex == NSNotFound || entry.spineIndex >= self.package.spine.count)
        return;
    NSUInteger offset = 0;
    if (entry.fragment) {
        RDTextFlow *flow = [self chapterAtIndex:entry.spineIndex].flow;
        NSNumber *index = flow.anchors[entry.fragment];
        offset = index ? [flow sourceOffsetAtIndex:index.unsignedIntegerValue] : 0;
    }
    self.anchor = [RDLocation locationWithSpineIndex:entry.spineIndex offset:offset];
    [self showAnchorAnimated:NO];
    [self saveNow];
}

- (void)viewWillTransitionToSize:(CGSize)size
       withTransitionCoordinator:(id<UIViewControllerTransitionCoordinator>)coordinator {
    [super viewWillTransitionToSize:size withTransitionCoordinator:coordinator];
    [self.callout dismiss];
    [self.menu dismiss];
    [self.panel dismiss];
    [coordinator
        animateAlongsideTransition:nil
                        completion:^(id<UIViewControllerTransitionCoordinatorContext> context) {
                            // The anchor does not move: the same text stays on screen.
                            if (self.opened)
                                [self showAnchorAnimated:NO];
                        }];
}

// ---- saving ----

/// The spine positions of the contents' top-level entries, for "Chapter 7 of 14".
- (NSArray<NSNumber *> *)topLevelEntries {
    NSMutableArray *spines = [NSMutableArray array];
    for (RDEPUBTOCEntry *entry in self.package.toc)
        if (entry.level == 0 && entry.spineIndex != NSNotFound)
            [spines addObject:@(entry.spineIndex)];
    return spines;
}

- (void)saveNow {
    if (!self.opened)
        return;
    [self refreshBar];
    self.store.position = self.anchor;
    NSError *error = nil;
    if (![self.store save:&error])
        NSLog(@"RD could not save the reading position: %@", error);
    [self.library recordReadingOfBook:self.book
                             progress:[self.bookProgress fractionAtLocation:self.anchor]
                                place:[RDLibraryQuery placeForSpineIndex:self.anchor.spineIndex
                                                       entrySpineIndexes:self.topLevelEntries]
                                   at:[[NSDate date] timeIntervalSince1970]];
    if (![self.library save:&error])
        NSLog(@"RD could not save the library: %@", error);
}

@end

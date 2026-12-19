#import "RDNativeReaderViewController.h"
#import "RDAnnotationStore.h"
#import "RDAnnotationsViewController.h"
#import "RDChapterHTML.h"
#import "RDContentsViewController.h"
#import "RDEPUBPackage.h"
#import "RDLocation.h"
#import "RDNoteViewController.h"
#import "RDReaderSettings.h"
#import "RDSettingsViewController.h"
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
@property (nonatomic, strong) UIBarButtonItem *highlighterButton;
/// Where the reader is: changed only when the reader turns a page, never by a relayout.
@property (nonatomic, strong) RDLocation *anchor;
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
    self.ownGestures = @[ tap, press, self.highlighterPan ];
    [self buildPager];
    [UIMenuController sharedMenuController].menuItems = @[
        [[UIMenuItem alloc] initWithTitle:@"Highlight" action:@selector(highlightSelection:)],
        [[UIMenuItem alloc] initWithTitle:@"Colour" action:@selector(chooseColour:)],
        [[UIMenuItem alloc] initWithTitle:@"Note" action:@selector(editNote:)],
        [[UIMenuItem alloc] initWithTitle:@"Define" action:@selector(defineSelection:)],
        [[UIMenuItem alloc] initWithTitle:@"Remove" action:@selector(removeHighlight:)]
    ];

    self.highlighterButton = [[UIBarButtonItem alloc] initWithTitle:@"Highlighter"
                                                              style:UIBarButtonItemStylePlain
                                                             target:self
                                                             action:@selector(highlighterTapped:)];
    self.navigationItem.rightBarButtonItems = @[
        [[UIBarButtonItem alloc] initWithTitle:@"Aa"
                                         style:UIBarButtonItemStylePlain
                                        target:self
                                        action:@selector(showSettings:)],
        [[UIBarButtonItem alloc] initWithTitle:@"Contents"
                                         style:UIBarButtonItemStylePlain
                                        target:self
                                        action:@selector(showContents)],
        self.highlighterButton,
        [[UIBarButtonItem alloc] initWithTitle:@"Bookmark"
                                         style:UIBarButtonItemStylePlain
                                        target:self
                                        action:@selector(toggleBookmark)],
        [[UIBarButtonItem alloc] initWithTitle:@"Notes"
                                         style:UIBarButtonItemStylePlain
                                        target:self
                                        action:@selector(showAnnotations)]
    ];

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
    if (self.opened && self.pager.viewControllers.count == 0)
        [self showAnchorAnimated:NO];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [self.navigationController setNavigationBarHidden:NO animated:animated];
    [UIScreen mainScreen].brightness = self.originalBrightness;
    [self saveNow];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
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
    RDTextPageView *view =
        [[RDTextPageView alloc] initWithFrame:self.view.bounds
                                      chapter:chapter
                                 chapterIndex:chapterIndex
                                         page:page
                                   textOrigin:CGPointMake(self.settings.margin, kTopMargin)
                                       footer:[NSString stringWithFormat:@"%.0f%%", fraction * 100]
                                  footerColor:[UIColor colorWithWhite:0.5 alpha:1]];
    view.highlights = [self.store highlightsInSpine:chapterIndex];
    view.bookmarked = [self bookmarksOnPage:view].count > 0;
    controller.view = view;
    return controller;
}

/// A pager for the chosen page turn, replacing any old one. Curl pages are double-sided so the
/// curl shows our own back (theme paper) instead of iOS's white; slides need no back.
- (void)buildPager {
    if (self.pager) {
        [self.pager willMoveToParentViewController:nil];
        [self.pager.view removeFromSuperview];
        [self.pager removeFromParentViewController];
    }
    RDPageTurn turn = self.settings.pageTurn;
    self.pager = [[UIPageViewController alloc]
        initWithTransitionStyle:turn == RDPageTurnCurl ? UIPageViewControllerTransitionStylePageCurl
                                                       : UIPageViewControllerTransitionStyleScroll
          navigationOrientation:turn == RDPageTurnSlideVertical
                                    ? UIPageViewControllerNavigationOrientationVertical
                                    : UIPageViewControllerNavigationOrientationHorizontal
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
    self.turning = NO;
    if (self.highlighting || self.currentPage.selection.length)
        [self setPageTurningEnabled:NO];
}

- (RDTextPageView *)currentPage {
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
    RDTextPageView *page = self.currentPage;
    if (!page)
        return; // never record a made-up place
    NSUInteger start = [page.chapter characterRangeOfPage:page.page].location;
    self.anchor = [RDLocation locationWithSpineIndex:page.chapterIndex
                                              offset:[page.chapter.flow sourceOffsetAtIndex:start]];
    [self prepareNeighboursOf:page.chapterIndex];
    [self saveNow];
}

/// Shows the page holding the anchor, for the current size (after opening or rotating).
- (void)showAnchorAnimated:(BOOL)animated {
    CFTimeInterval start = CACurrentMediaTime();
    RDTextChapter *chapter = [self chapterAtIndex:self.anchor.spineIndex];
    NSUInteger page =
        [chapter pageForCharacterIndex:[chapter.flow indexAtSourceOffset:self.anchor.offset]];
    UIViewController *front = [self pageControllerForChapter:self.anchor.spineIndex page:page];
    [self.pager setViewControllers:@[ front ]
                         direction:UIPageViewControllerNavigationDirectionForward
                          animated:animated
                        completion:nil];
    NSLog(@"RD native: showed chapter %lu page %lu in %.0f ms",
          (unsigned long)self.anchor.spineIndex, (unsigned long)page,
          (CACurrentMediaTime() - start) * 1000);
    [self prepareNeighboursOf:self.anchor.spineIndex];
}

- (void)turnForward:(BOOL)forward {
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
        [self openNoteForHighlight:notes.firstObject];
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
        [self.navigationController
            setNavigationBarHidden:!self.navigationController.navigationBarHidden
                          animated:YES];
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
        if (page.selection.length)
            [self showMenuForRange:page.selection.location end:NSMaxRange(page.selection)];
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
    [self becomeFirstResponder];
    UIMenuController *menu = [UIMenuController sharedMenuController];
    [menu setTargetRect:box inView:page];
    [menu setMenuVisible:YES animated:YES];
}

- (void)clearSelection {
    self.currentPage.selection = NSMakeRange(0, 0);
    self.menuHighlight = nil;
    [[UIMenuController sharedMenuController] setMenuVisible:NO animated:YES];
    [self setPageTurningEnabled:!self.highlighting];
}

// ---- highlighter mode ----

static NSArray *HighlightColorNames(void) {
    return @[ @"Yellow", @"Green", @"Blue", @"Pink", @"Orange" ];
}

/// Off: pick a colour, then highlighting starts in it. On: stops.
- (void)highlighterTapped:(UIBarButtonItem *)button {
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
    sheet.popoverPresentationController.barButtonItem = button;
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)startHighlightingInColor:(NSUInteger)color {
    [self clearSelection];
    self.highlighting = YES;
    self.highlighterColor = color;
    self.highlighterPan.enabled = YES;
    [self setPageTurningEnabled:NO];
    self.highlighterButton.title = @"Highlighter ✓";
    // The highlight colour, darkened enough to read on the bar.
    CGFloat r, g, b, a;
    [[RDTextPageView highlightColor:color] getRed:&r green:&g blue:&b alpha:&a];
    self.highlighterButton.tintColor = [UIColor colorWithRed:r * 0.7
                                                       green:g * 0.7
                                                        blue:b * 0.7
                                                       alpha:1];
}

- (void)stopHighlighting {
    self.highlighting = NO;
    self.highlighterPan.enabled = NO;
    self.highlighterButton.title = @"Highlighter";
    self.highlighterButton.tintColor = nil;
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

- (BOOL)canBecomeFirstResponder {
    return YES;
}

- (BOOL)canPerformAction:(SEL)action withSender:(id)sender {
    BOOL selected = self.currentPage.selection.length > 0;
    if (action == @selector(copy:) || action == @selector(highlightSelection:) ||
        action == @selector(defineSelection:))
        return selected;
    if (action == @selector(removeHighlight:) || action == @selector(chooseColour:))
        return self.menuHighlight != nil;
    if (action == @selector(editNote:))
        return selected || self.menuHighlight != nil;
    return NO;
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
    [self addHighlightFromSelectionInColor:0];
    [self highlightsChanged];
}

- (void)editNote:(id)sender {
    RDHighlight *highlight = self.menuHighlight;
    if (!highlight) {
        // Writing a note on a selection highlights it first.
        highlight = [self addHighlightFromSelectionInColor:0];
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

- (void)chooseColour:(id)sender {
    RDHighlight *highlight = self.menuHighlight;
    RDTextPageView *page = self.currentPage;
    [self clearSelection];
    UIAlertController *sheet =
        [UIAlertController alertControllerWithTitle:nil
                                            message:nil
                                     preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    NSArray *names = HighlightColorNames();
    for (NSUInteger i = 0; i < names.count; i++) {
        NSString *title =
            i == highlight.colorIndex ? [names[i] stringByAppendingString:@" ✓"] : names[i];
        [sheet addAction:[UIAlertAction
                             actionWithTitle:title
                                       style:UIAlertActionStyleDefault
                                     handler:^(UIAlertAction *action) {
                                         [weakSelf.store setColorIndex:i
                                             forHighlightWithIdentifier:highlight.identifier];
                                         [weakSelf highlightsChanged];
                                     }]];
    }
    sheet.popoverPresentationController.sourceView = page;
    sheet.popoverPresentationController.sourceRect = [page rectForHighlight:highlight];
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)removeHighlight:(id)sender {
    [self.store removeHighlightWithIdentifier:self.menuHighlight.identifier];
    [self highlightsChanged];
}

- (void)highlightsChanged {
    NSError *error = nil;
    if (![self.store save:&error])
        NSLog(@"RD could not save annotations: %@", error);
    RDTextPageView *page = self.currentPage;
    page.highlights = [self.store highlightsInSpine:page.chapterIndex];
    page.bookmarked = [self bookmarksOnPage:page].count > 0;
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
    RDTextPageView *page = self.currentPage;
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
    UINavigationController *navigation =
        [[UINavigationController alloc] initWithRootViewController:list];
    navigation.modalPresentationStyle = UIModalPresentationFormSheet;
    [self presentViewController:navigation animated:YES completion:nil];
}

- (void)goToLocation:(RDLocation *)location {
    if (location.spineIndex >= self.package.spine.count)
        return;
    if (!self.highlighting) // its off button lives on the bar
        [self.navigationController setNavigationBarHidden:YES animated:YES];
    self.anchor = location;
    [self showAnchorAnimated:NO];
    [self saveNow];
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
    UINavigationController *navigation =
        [[UINavigationController alloc] initWithRootViewController:contents];
    navigation.modalPresentationStyle = UIModalPresentationFormSheet;
    [self presentViewController:navigation animated:YES completion:nil];
}

- (void)showSettings:(UIBarButtonItem *)button {
    __weak typeof(self) weakSelf = self;
    RDSettingsViewController *settings =
        [[RDSettingsViewController alloc] initWithSettings:self.settings
                                                  onChange:^(RDReaderSettings *changed) {
                                                      [weakSelf applySettings:changed];
                                                  }];
    UINavigationController *navigation =
        [[UINavigationController alloc] initWithRootViewController:settings];
    // A popover, so the page can be seen changing behind it.
    navigation.modalPresentationStyle = UIModalPresentationPopover;
    navigation.popoverPresentationController.barButtonItem = button;
    [self presentViewController:navigation animated:YES completion:nil];
}

- (void)applySettings:(RDReaderSettings *)settings {
    BOOL relayout = ![settings.layoutKey isEqualToString:self.settings.layoutKey];
    BOOL newTurn = settings.pageTurn != self.settings.pageTurn;
    self.settings = settings;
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
        [self.navigationController setNavigationBarHidden:YES animated:YES];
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
    [coordinator
        animateAlongsideTransition:nil
                        completion:^(id<UIViewControllerTransitionCoordinatorContext> context) {
                            // The anchor does not move: the same text stays on screen.
                            if (self.opened)
                                [self showAnchorAnimated:NO];
                        }];
}

// ---- saving ----

- (void)saveNow {
    if (!self.opened)
        return;
    self.store.position = self.anchor;
    NSError *error = nil;
    if (![self.store save:&error])
        NSLog(@"RD could not save the reading position: %@", error);
    [self.library recordReadingOfBook:self.book
                             progress:[self.bookProgress fractionAtLocation:self.anchor]
                                   at:[[NSDate date] timeIntervalSince1970]];
    if (![self.library save:&error])
        NSLog(@"RD could not save the library: %@", error);
}

@end

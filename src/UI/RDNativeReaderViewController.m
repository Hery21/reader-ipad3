#import "RDNativeReaderViewController.h"
#import "RDAnnotationStore.h"
#import "RDChapterHTML.h"
#import "RDContentsViewController.h"
#import "RDEPUBPackage.h"
#import "RDLocation.h"
#import "RDReaderSettings.h"
#import "RDSettingsViewController.h"
#import "RDTextPageView.h"
#import "RDZipArchive.h"
#import <QuartzCore/QuartzCore.h>

static NSString *const kSettingsKey = @"RDReaderSettings";
static const CGFloat kTopMargin = 48, kBottomMargin = 48;
/// Laid-out chapters kept: the current one and its neighbours, plus one spare.
static const NSUInteger kChaptersKept = 4;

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
@property (nonatomic) CGFloat originalBrightness;
@property (nonatomic) BOOL opened;
@property (nonatomic) BOOL turning;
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
    self.pager = [[UIPageViewController alloc]
        initWithTransitionStyle:UIPageViewControllerTransitionStylePageCurl
          navigationOrientation:UIPageViewControllerNavigationOrientationHorizontal
                        options:nil];
    self.pager.doubleSided = YES;
    self.pager.dataSource = self;
    self.pager.delegate = self;
    [self addChildViewController:self.pager];
    self.pager.view.frame = self.view.bounds;
    self.pager.view.autoresizingMask =
        UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:self.pager.view];
    [self.pager didMoveToParentViewController:self];
    // Our own tap decides: left third back, right third forward, middle shows the bar. The pager's
    // edge taps would compete with it; its swipes stay.
    for (UIGestureRecognizer *recognizer in self.pager.gestureRecognizers)
        if ([recognizer isKindOfClass:[UITapGestureRecognizer class]])
            recognizer.enabled = NO;
    UITapGestureRecognizer *tap =
        [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleTap:)];
    tap.delegate = self;
    [self.pager.view addGestureRecognizer:tap];

    self.navigationItem.rightBarButtonItems = @[
        [[UIBarButtonItem alloc] initWithTitle:@"Aa"
                                         style:UIBarButtonItemStylePlain
                                        target:self
                                        action:@selector(showSettings:)],
        [[UIBarButtonItem alloc] initWithTitle:@"Contents"
                                         style:UIBarButtonItemStylePlain
                                        target:self
                                        action:@selector(showContents)]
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
    controller.view =
        [[RDTextPageView alloc] initWithFrame:self.view.bounds
                                      chapter:chapter
                                 chapterIndex:chapterIndex
                                         page:page
                                   textOrigin:CGPointMake(self.settings.margin, kTopMargin)
                                       footer:[NSString stringWithFormat:@"%.0f%%", fraction * 100]
                                  footerColor:[UIColor colorWithWhite:0.5 alpha:1]];
    return controller;
}

- (RDTextPageView *)currentPage {
    return (RDTextPageView *)self.pager.viewControllers.firstObject.view;
}

// Pages are double-sided so the curl shows our own back (theme paper) instead of iOS's white:
// the pager walks front, back, front, back... when the app sets a page itself it passes only the
// front (iOS 9 refuses two for a spine at the edge).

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
    return previous ? [self backOf:previous] : nil;
}

- (UIViewController *)pageViewController:(UIPageViewController *)pageViewController
       viewControllerAfterViewController:(UIViewController *)viewController {
    if ([viewController.view isKindOfClass:[RDTextPageBackView class]])
        return [self frontAfter:[(RDTextPageBackView *)viewController.view front]];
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
    [self.pager setViewControllers:@[ next ]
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
    CGFloat x = [tap locationInView:self.view].x, width = self.view.bounds.size.width;
    if (x < width / 3)
        [self turnForward:NO];
    else if (x > width * 2 / 3)
        [self turnForward:YES];
    else
        [self.navigationController
            setNavigationBarHidden:!self.navigationController.navigationBarHidden
                          animated:YES];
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
    self.settings = settings;
    [[NSUserDefaults standardUserDefaults] setObject:settings.dictionaryRepresentation
                                              forKey:kSettingsKey];
    if (!relayout)
        return; // brightness only, already applied by the panel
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

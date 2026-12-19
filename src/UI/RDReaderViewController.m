#import "RDReaderViewController.h"
#import "RDAnnotationStore.h"
#import "RDChapterHTML.h"
#import "RDContentsViewController.h"
#import "RDEPUBPackage.h"
#import "RDLocation.h"
#import "RDPageKey.h"
#import "RDPageRenderer.h"
#import "RDPageStore.h"
#import "RDReaderSettings.h"
#import "RDZipArchive.h"

static NSString *const kSettingsKey = @"RDReaderSettings";

static UIColor *ColorFromHex(NSString *hex) {
    unsigned value = 0;
    [[NSScanner scannerWithString:[hex substringFromIndex:1]] scanHexInt:&value];
    return [UIColor colorWithRed:((value >> 16) & 0xFF) / 255.0
                           green:((value >> 8) & 0xFF) / 255.0
                            blue:(value & 0xFF) / 255.0
                           alpha:1];
}

static NSString *JSONString(id object) {
    NSData *data = [NSJSONSerialization dataWithJSONObject:object options:0 error:NULL];
    return [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
}

/// A string as a JavaScript string literal.
static NSString *JSLiteral(NSString *string) {
    NSString *array = JSONString(@[ string ]);
    return [array substringWithRange:NSMakeRange(1, array.length - 2)];
}

@interface RDReaderViewController () <RDPageRendererSource>
@property (nonatomic, strong) RDLibrary *library;
@property (nonatomic, strong) RDBook *book;
@property (nonatomic, strong) RDBookCache *cache;
@property (nonatomic, strong) RDEPUBPackage *package;
@property (nonatomic, copy) NSString *bookDirectory;
@property (nonatomic, strong) RDAnnotationStore *store;
@property (nonatomic, strong) RDReaderSettings *settings;
@property (nonatomic, strong) RDBookProgress *bookProgress;
@property (nonatomic, strong) UIWebView *webView;
@property (nonatomic, strong) UILabel *progressLabel;
@property (nonatomic) NSUInteger chapterIndex;
@property (nonatomic) NSUInteger currentOffset;
@property (nonatomic) NSInteger screens;
@property (nonatomic) NSInteger generation;
@property (nonatomic, copy)
    NSDictionary *pendingStart; // offset / atEnd / fragment for the chapter being loaded
@property (nonatomic, copy) NSString *pendingFragment;
@property (nonatomic, strong) NSTimer *saveTimer;
@property (nonatomic) BOOL opened;
@property (nonatomic) CGFloat originalBrightness;
@property (nonatomic, strong) RDPageStore *pageStore;
@property (nonatomic, strong) RDPageRenderer *renderer;
@property (nonatomic) CFTimeInterval pageShownAt;
@property (nonatomic, strong) NSTimer *overlayRefreshTimer;
@property (nonatomic, strong) UIImageView *arrivalCover;
@property (nonatomic) BOOL pageFolderTidied;
@property (nonatomic, strong)
    NSMutableDictionary *overlays; // screen number -> picture view laid over the live page
@property (nonatomic, strong) NSTimer *overlayTimer;
@property (nonatomic) CFTimeInterval rotationStarted;
@end

@implementation RDReaderViewController

- (instancetype)initWithLibrary:(RDLibrary *)library
                           book:(RDBook *)book
                          cache:(RDBookCache *)cache {
    if ((self = [super init])) {
        _library = library;
        _book = book;
        _cache = cache;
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
    if (!self.bookDirectory) {
        *problem = [NSString
            stringWithFormat:@"This book could not be opened.\n\n%@",
                             error.localizedDescription ?: @"The file is missing or damaged."];
        return NO;
    }
    NSMutableArray *lengths = [NSMutableArray array];
    for (RDEPUBItem *item in self.package.spine) {
        NSData *data = [NSData
            dataWithContentsOfFile:[self.bookDirectory stringByAppendingPathComponent:item.path]];
        [lengths
            addObject:[NSNumber numberWithUnsignedInteger:
                                    [RDChapterHTML textLengthOfChapterData:data ?: [NSData data]]]];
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

- (void)viewDidLoad {
    [super viewDidLoad];
    self.settings = [RDReaderSettings settingsFromDictionary:[[NSUserDefaults standardUserDefaults]
                                                                 dictionaryForKey:kSettingsKey]];
    self.originalBrightness = [UIScreen mainScreen].brightness;
    NSString *caches =
        NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject;
    self.pageStore =
        [[RDPageStore alloc] initWithRootPath:[caches stringByAppendingPathComponent:@"Pages"]];

    self.webView = [[UIWebView alloc] initWithFrame:self.view.bounds];
    self.webView.delegate = self;
    self.webView.scalesPageToFit = NO;
    self.webView.opaque = YES;
    self.webView.alpha = 0;
    [self.view addSubview:self.webView];
    [self.webView.scrollView.panGestureRecognizer addTarget:self
                                                     action:@selector(userTouchedPage:)];
    self.renderer = [[RDPageRenderer alloc] initWithSource:self
                                                 container:self.view
                                                     below:self.webView];

    self.progressLabel = [UILabel new];
    self.progressLabel.font = [UIFont systemFontOfSize:12];
    self.progressLabel.textAlignment = NSTextAlignmentCenter;
    self.progressLabel.userInteractionEnabled = NO;
    [self.view addSubview:self.progressLabel];

    self.navigationItem.rightBarButtonItems =
        @[ [[UIBarButtonItem alloc] initWithTitle:@"Contents"
                                            style:UIBarButtonItemStylePlain
                                           target:self
                                           action:@selector(showContents)] ];
    [self applyThemeToChrome];

    NSString *problem = nil;
    if (![self openBookReportingTo:&problem]) {
        [self showProblem:problem];
        return;
    }
    RDLocation *saved = self.store.position;
    NSUInteger index = saved && saved.spineIndex < self.package.spine.count ? saved.spineIndex : 0;
    NSUInteger offset = saved && saved.spineIndex == index ? saved.offset : 0;
    self.opened = YES;
    [self loadChapter:index offset:offset atEnd:NO fragment:nil];

    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    [center addObserver:self
               selector:@selector(saveNow)
                   name:UIApplicationWillResignActiveNotification
                 object:nil];
    [center addObserver:self
               selector:@selector(saveNow)
                   name:UIApplicationDidEnterBackgroundNotification
                 object:nil];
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

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.navigationController setNavigationBarHidden:YES animated:animated];
    if (self.settings.brightness >= 0)
        [UIScreen mainScreen].brightness = self.settings.brightness;
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [self saveNow];
    [UIScreen mainScreen].brightness = self.originalBrightness;
}

- (void)dealloc {
    [self.renderer stop];
    [self.overlayTimer invalidate];
    [self.saveTimer invalidate];
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    self.webView.delegate = nil;
}

// ---- appearance ----

- (void)applyThemeToChrome {
    RDReaderTheme *theme = self.settings.theme;
    UIColor *background = ColorFromHex(theme.background), *text = ColorFromHex(theme.text);
    self.view.backgroundColor = background;
    self.webView.backgroundColor = background;
    self.webView.scrollView.backgroundColor = background;
    self.progressLabel.textColor = [text colorWithAlphaComponent:0.6];
    self.progressLabel.backgroundColor = [UIColor clearColor];
}

- (void)configureScrolling {
    UIScrollView *scroll = self.webView.scrollView;
    BOOL paged = self.settings.paged;
    scroll.pagingEnabled = paged;
    scroll.bounces = !paged;
    scroll.alwaysBounceHorizontal = NO;
    scroll.directionalLockEnabled = YES;
    scroll.showsHorizontalScrollIndicator = NO;
    scroll.showsVerticalScrollIndicator = !paged;
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    self.webView.frame = self.view.bounds;
    [self.renderer setFrame:self.webView.frame];
    self.progressLabel.frame =
        CGRectMake(0, self.view.bounds.size.height - 20, self.view.bounds.size.width, 16);
}

- (void)viewWillTransitionToSize:(CGSize)size
       withTransitionCoordinator:(id<UIViewControllerTransitionCoordinator>)coordinator {
    [super viewWillTransitionToSize:size withTransitionCoordinator:coordinator];
    if (!self.opened)
        return;
    [self resetSnapshots];
    self.rotationStarted = CACurrentMediaTime();
    NSLog(@"RD rotating to %.0fx%.0f", size.width, size.height);
    self.webView.alpha = 0; // no half-laid-out page while turning
    self.webView.frame = CGRectMake(
        0, 0, size.width, size.height); // resize now, so the page can lay out at the new size
    [coordinator
        animateAlongsideTransition:nil
                        completion:^(id<UIViewControllerTransitionCoordinatorContext> context) {
                            [self relayout];
                        }];
}

// ---- talking to the page ----

- (NSString *)js:(NSString *)code {
    return [self.webView stringByEvaluatingJavaScriptFromString:code];
}

- (NSDictionary *)pageConfigWithOffset:(NSUInteger)offset atEnd:(BOOL)atEnd {
    return @{
        @"paged" : [NSNumber numberWithBool:self.settings.paged],
        @"margin" : [NSNumber numberWithDouble:self.settings.margin],
        @"offset" : [NSNumber numberWithUnsignedInteger:offset],
        @"atEnd" : [NSNumber numberWithBool:atEnd],
        @"gen" : [NSNumber numberWithInteger:self.generation],
        @"width" : [NSNumber numberWithDouble:self.webView.bounds.size.width],
        @"height" : [NSNumber numberWithDouble:self.webView.bounds.size.height],
    };
}

/// The prepared HTML for a chapter, and the folder its files are in.
- (NSString *)htmlForChapterIndex:(NSUInteger)index baseURL:(NSURL **)baseURL {
    RDEPUBItem *item = self.package.spine[index];
    NSData *data = [NSData
        dataWithContentsOfFile:[self.bookDirectory stringByAppendingPathComponent:item.path]];
    NSMutableArray *scripts = [NSMutableArray array];
    for (NSString *name in @[ @"anchor", @"layout", @"position", @"reader" ]) {
        [scripts
            addObject:[[NSBundle mainBundle] URLForResource:name withExtension:@"js"].absoluteString
                          ?: @""];
    }
    NSString *folder = [[self.bookDirectory stringByAppendingPathComponent:item.path]
        stringByDeletingLastPathComponent];
    *baseURL = [NSURL fileURLWithPath:folder isDirectory:YES];
    return [RDChapterHTML htmlFromChapterData:data ?: [NSData data]
                                          css:self.settings.css
                                  scriptNames:scripts];
}

- (void)loadChapter:(NSUInteger)index
             offset:(NSUInteger)offset
              atEnd:(BOOL)atEnd
           fragment:(NSString *)fragment {
    self.chapterIndex = index;
    self.currentOffset = offset;
    self.generation++;
    [self resetSnapshots];
    self.pendingStart = @{
        @"offset" : [NSNumber numberWithUnsignedInteger:offset],
        @"atEnd" : [NSNumber numberWithBool:atEnd]
    };
    self.pendingFragment = fragment;
    self.webView.alpha = 0;
    [self configureScrolling];
    NSURL *base = nil;
    NSString *html = [self htmlForChapterIndex:index baseURL:&base];
    [self.webView loadHTMLString:html baseURL:base];
}

- (void)webViewDidFinishLoad:(UIWebView *)webView {
    if (!self.pendingStart)
        return;
    NSDictionary *start = self.pendingStart;
    self.pendingStart = nil;
    NSDictionary *config = [self pageConfigWithOffset:[start[@"offset"] unsignedIntegerValue]
                                                atEnd:[start[@"atEnd"] boolValue]];
    [self js:[NSString stringWithFormat:@"Reader.start(%@)", JSONString(config)]];
}

/// Same chapter, new settings or a new shape of screen: the page keeps its text position.
- (void)relayout {
    if (!self.opened || self.pendingStart)
        return;
    [self resetSnapshots];
    [self configureScrolling];
    [self js:[NSString stringWithFormat:@"Reader.relayout(%@)",
                                        JSONString([self pageConfigWithOffset:self.currentOffset
                                                                        atEnd:NO])]];
}

- (BOOL)webView:(UIWebView *)webView
    shouldStartLoadWithRequest:(NSURLRequest *)request
                navigationType:(UIWebViewNavigationType)navigationType {
    NSURL *url = request.URL;
    if ([url.scheme isEqualToString:@"reader"]) {
        NSString *json = [url.query stringByRemovingPercentEncoding];
        NSDictionary *info =
            json ? [NSJSONSerialization
                       JSONObjectWithData:[json dataUsingEncoding:NSUTF8StringEncoding]
                                  options:0
                                    error:NULL]
                 : nil;
        if ([info isKindOfClass:[NSDictionary class]] &&
            [info[@"gen"] integerValue] == self.generation)
            [self handleMessage:url.host info:info];
        return NO;
    }
    if (navigationType == UIWebViewNavigationTypeLinkClicked) {
        [self followLink:url];
        return NO;
    }
    return YES;
}

- (void)handleMessage:(NSString *)kind info:(NSDictionary *)info {
    NSLog(@"RD page says %@ %@", kind, JSONString(info));
    if ([kind isEqualToString:@"ready"]) {
        if (self.rotationStarted > 0)
            NSLog(@"RD rotation took %.0f ms until the page was ready",
                  (CACurrentMediaTime() - self.rotationStarted) * 1000);
        self.rotationStarted = 0;
        self.screens = [info[@"screens"] integerValue];
        self.currentOffset = [info[@"offset"] unsignedIntegerValue];
        if (self.pendingFragment) {
            [self js:[NSString stringWithFormat:@"Reader.goToFragment(%@)",
                                                JSLiteral(self.pendingFragment)]];
            self.pendingFragment = nil;
        }
        [self updateProgressLabel];
        [self scheduleArrivalCoverRemoval];
        [UIView animateWithDuration:0.12
                         animations:^{
                             self.webView.alpha = 1;
                         }];
        [self noteReadingPosition];
    } else if ([kind isEqualToString:@"moved"]) {
        self.currentOffset = [info[@"offset"] unsignedIntegerValue];
        self.screens = [info[@"screens"] integerValue];
        [self updateProgressLabel];
        [self scheduleSave];
        [self refreshOverlays];
        [self noteReadingPosition];
    } else if ([kind isEqualToString:@"advance"]) {
        [self advance:[info[@"direction"] isEqualToString:@"next"] ? 1 : -1];
    } else if ([kind isEqualToString:@"tap"]) {
        NSString *zone = info[@"zone"];
        if ([zone isEqualToString:@"next"])
            [self turnBy:1];
        else if ([zone isEqualToString:@"previous"])
            [self turnBy:-1];
        else
            [self toggleChrome];
    }
}

// ---- moving around ----

/// Go to the next (+1) or previous (-1) chapter, or stay put at either end of the book.
- (void)advance:(NSInteger)direction {
    NSInteger target = (NSInteger)self.chapterIndex + direction;
    if (target < 0 || target >= (NSInteger)self.package.spine.count) {
        [self relayout]; // back onto the real first/last page
        return;
    }
    UIImage *picture = [self pictureForChapter:target page:direction > 0 ? 0 : RDPageLast];
    NSLog(@"RD moving to chapter %ld: %@", (long)target,
          picture ? @"showing its saved picture" : @"no saved picture yet");
    [self showArrivalCover:picture];
    [self loadChapter:(NSUInteger)target offset:0 atEnd:direction < 0 fragment:nil];
}

- (void)turnBy:(NSInteger)direction {
    UIScrollView *scroll = self.webView.scrollView;
    if (self.settings.paged) {
        CGFloat width = scroll.bounds.size.width;
        NSInteger screen = lround(scroll.contentOffset.x / width);
        NSInteger target = MAX(0, MIN(self.screens - 1, screen + direction));
        [scroll setContentOffset:CGPointMake(target * width, 0) animated:YES];
        return;
    }
    CGFloat page = scroll.bounds.size.height - 60;
    CGFloat maxY = MAX(0, scroll.contentSize.height - scroll.bounds.size.height);
    CGFloat y = scroll.contentOffset.y + direction * page;
    if (direction > 0 && scroll.contentOffset.y >= maxY - 2)
        [self advance:1];
    else if (direction < 0 && scroll.contentOffset.y <= 2)
        [self advance:-1];
    else
        [scroll setContentOffset:CGPointMake(0, MAX(0, MIN(maxY, y))) animated:YES];
}

- (void)toggleChrome {
    BOOL hidden = self.navigationController.navigationBarHidden;
    [self.navigationController setNavigationBarHidden:!hidden animated:YES];
}

- (void)followLink:(NSURL *)url {
    if (!url.isFileURL)
        return; // links to the web are ignored: this is an offline reader
    NSString *path = url.path;
    if (![path hasPrefix:self.bookDirectory])
        return;
    NSString *relative = [[path substringFromIndex:self.bookDirectory.length]
        stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"/"]];
    for (NSUInteger i = 0; i < self.package.spine.count; i++) {
        if (![[self.package.spine[i] path] isEqualToString:relative])
            continue;
        if (i == self.chapterIndex) {
            if (url.fragment.length)
                [self js:[NSString
                             stringWithFormat:@"Reader.goToFragment(%@)", JSLiteral(url.fragment)]];
        } else {
            [self loadChapter:i offset:0 atEnd:NO fragment:url.fragment];
        }
        return;
    }
}

- (void)showContents {
    __weak RDReaderViewController *weakSelf = self;
    RDContentsViewController *contents = [[RDContentsViewController alloc]
          initWithEntries:self.package.toc
        currentSpineIndex:self.chapterIndex
                 onSelect:^(RDEPUBTOCEntry *entry) {
                     [weakSelf loadChapter:entry.spineIndex
                                    offset:0
                                     atEnd:NO
                                  fragment:entry.fragment];
                     [weakSelf.navigationController setNavigationBarHidden:YES animated:YES];
                 }];
    UINavigationController *navigation =
        [[UINavigationController alloc] initWithRootViewController:contents];
    navigation.modalPresentationStyle = UIModalPresentationFormSheet;
    [self presentViewController:navigation animated:YES completion:nil];
}

// ---- keeping pictures of the pages ----
// The iPad 3 paints a page only when it scrolls into view and forgets it again. So the app keeps a
// picture of every page (RDPageStore: memory and disk, filed by book, layout, screen size, chapter
// and page). A second web view hidden behind this one (RDPageRenderer) draws the whole book in the
// background, checking each picture is a finished page. Pictures are laid over the screens either
// side of the one being read, and the empty screen at the end of a chapter shows the next chapter's
// first page (or the previous chapter's last page before it), so a swipe, even into another
// chapter, shows a finished page at once while the live page paints underneath.

- (void)resetSnapshots {
    [self.renderer pause];
    [self.renderer stop]; // its pictures were for a layout that is going away; it starts again at
                          // the next page event
    [self.overlayTimer invalidate];
    self.overlayTimer = nil;
    [self.overlayRefreshTimer invalidate];
    self.overlayRefreshTimer = nil;
    for (UIView *overlay in self.overlays.allValues)
        [overlay removeFromSuperview];
    self.overlays = [NSMutableDictionary dictionary];
}

- (NSString *)layoutKey {
    return [self.settings layoutKey];
}

- (NSString *)pageKeyForChapter:(NSUInteger)chapter page:(NSInteger)page {
    CGSize size = self.webView.bounds.size;
    return [RDPageKey pathForBook:self.book.identifier
                           layout:[self layoutKey]
                            width:size.width
                           height:size.height
                          chapter:chapter
                             page:page];
}

/// The saved picture of a page of this chapter (page 0...) or of the neighbouring chapters
/// (RDPageLast / 0), if any.
- (UIImage *)pictureForChapter:(NSInteger)chapter page:(NSInteger)page {
    if (chapter < 0 || chapter >= (NSInteger)self.package.spine.count)
        return nil;
    return [self.pageStore imageForKey:[self pageKeyForChapter:(NSUInteger)chapter page:page]];
}

/// The picture for a screen of the strip: a real page of this chapter, or an end screen showing the
/// neighbour.
- (UIImage *)pictureForScreen:(NSInteger)screen {
    if (screen <= 0)
        return [self pictureForChapter:(NSInteger)self.chapterIndex - 1 page:RDPageLast];
    if (screen >= self.screens - 1)
        return [self pictureForChapter:(NSInteger)self.chapterIndex + 1 page:0];
    return [self pictureForChapter:(NSInteger)self.chapterIndex page:screen - 1];
}

/// Keeps a picture of the page being read, if it has been showing long enough to be fully painted
/// and no picture exists.
- (void)cacheCurrentScreen {
    UIScrollView *scroll = self.webView.scrollView;
    NSInteger screen = lround(scroll.contentOffset.x / MAX(1, scroll.bounds.size.width));
    if (!self.settings.paged || self.pendingStart || self.webView.alpha < 1 || screen < 1 ||
        screen > self.screens - 2)
        return;
    NSString *key = [self pageKeyForChapter:self.chapterIndex page:screen - 1];
    if ([self.pageStore hasImageForKey:key])
        return;
    UIImage *image = [RDPageStore captureView:self.webView];
    if ([RDPageStore checkPicture:image background:ColorFromHex(self.settings.theme.background)] !=
        RDPaintResultPainted)
        return;
    [self.pageStore storeImage:image forKey:key];
    if (screen == self.screens - 2)
        [self.pageStore storeImage:image
                            forKey:[self pageKeyForChapter:self.chapterIndex page:RDPageLast]];
}

/// Pictures over the screens either side of the current one.
- (void)refreshOverlays {
    UIScrollView *scroll = self.webView.scrollView;
    CGFloat width = scroll.bounds.size.width, height = scroll.bounds.size.height;
    if (!self.settings.paged || self.pendingStart || width <= 0)
        return;
    NSInteger current = lround(scroll.contentOffset.x / width);
    for (NSNumber *key in [self.overlays.allKeys copy]) {
        if (labs(key.integerValue - current) > 1) {
            [self.overlays[key] removeFromSuperview];
            [self.overlays removeObjectForKey:key];
        }
    }
    for (NSInteger screen = current - 1; screen <= current + 1; screen += 2) {
        UIImage *image = self.overlays[@(screen)] ? nil : [self pictureForScreen:screen];
        if (!image)
            continue;
        UIImageView *picture = [[UIImageView alloc] initWithImage:image];
        picture.frame = CGRectMake(screen * width, 0, width, height);
        picture.userInteractionEnabled = NO; // taps and selection still reach the live page
        [scroll addSubview:picture];
        self.overlays[@(screen)] = picture;
    }
}

/// Whether the live page, under any pictures laid over it, has finished painting.
- (BOOL)livePageLooksPainted {
    if (self.webView.alpha < 1 || self.pendingStart)
        return NO;
    for (UIView *overlay in self.overlays.allValues)
        overlay.hidden = YES; // photograph the page itself, not our pictures of it
    UIImage *image = [RDPageStore captureView:self.webView];
    for (UIView *overlay in self.overlays.allValues)
        overlay.hidden = NO;
    return [RDPageStore
               checkPicture:image
                 background:ColorFromHex(self.settings.theme.background)] == RDPaintResultPainted;
}

/// Runs `action` once the live page has painted (or after about two and a half seconds, for a page
/// that really is empty).
- (void)afterLivePagePaints:(void (^)(void))action
                 generation:(NSInteger)generation
               attemptsLeft:(NSInteger)attempts {
    if (generation != self.generation)
        return;
    if ([self livePageLooksPainted] || attempts <= 0)
        return action();
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.2 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
                       [self afterLivePagePaints:action
                                      generation:generation
                                    attemptsLeft:attempts - 1];
                   });
}

/// Once the current page has painted for real, take any picture off it.
- (void)scheduleDropOfCurrentOverlay {
    __weak RDReaderViewController *weakSelf = self;
    [self
        afterLivePagePaints:^{
            [weakSelf dropCurrentOverlay];
        }
                 generation:self.generation
               attemptsLeft:12];
}

- (void)dropCurrentOverlay {
    UIScrollView *scroll = self.webView.scrollView;
    NSNumber *key = @(lround(scroll.contentOffset.x / MAX(1, scroll.bounds.size.width)));
    [self.overlays[key] removeFromSuperview];
    [self.overlays removeObjectForKey:key];
}

/// While a new chapter loads, its picture (if we have one) stands in for it, so crossing a chapter
/// boundary shows the page you are turning to straight away.
- (void)showArrivalCover:(UIImage *)picture {
    [self.arrivalCover removeFromSuperview];
    self.arrivalCover = nil;
    if (!picture)
        return;
    self.arrivalCover = [[UIImageView alloc] initWithImage:picture];
    self.arrivalCover.frame = self.webView.frame;
    [self.view insertSubview:self.arrivalCover aboveSubview:self.webView];
}

- (void)scheduleArrivalCoverRemoval {
    if (!self.arrivalCover)
        return;
    UIView *cover = self.arrivalCover;
    __weak RDReaderViewController *weakSelf = self;
    [self
        afterLivePagePaints:^{
            RDReaderViewController *strongSelf = weakSelf;
            if (!strongSelf || strongSelf.arrivalCover != cover)
                return;
            [UIView animateWithDuration:0.15
                animations:^{
                    cover.alpha = 0;
                }
                completion:^(BOOL finished) {
                    [cover removeFromSuperview];
                    if (strongSelf.arrivalCover == cover)
                        strongSelf.arrivalCover = nil;
                }];
        }
                 generation:self.generation
               attemptsLeft:12];
}

/// A page has just come to rest on screen: the background drawing starts (or carries on) from here
/// once the reader has been still for a moment.
- (void)noteReadingPosition {
    self.pageShownAt = CACurrentMediaTime();
    [self scheduleDropOfCurrentOverlay];
    if (self.settings.paged) {
        UIScrollView *scroll = self.webView.scrollView;
        NSInteger screen = lround(scroll.contentOffset.x / MAX(1, scroll.bounds.size.width));
        [self.renderer focusOnChapter:self.chapterIndex page:MAX(0, screen - 1)];
        [self.renderer resumeAfter:1.2];
    }
}

- (void)userTouchedPage:(UIPanGestureRecognizer *)pan {
    if (pan.state == UIGestureRecognizerStateBegan) {
        [self.renderer pause];
        if (CACurrentMediaTime() - self.pageShownAt > 0.6)
            [self cacheCurrentScreen]; // about to leave a page that has been painted: keep it
    } else if (pan.state == UIGestureRecognizerStateEnded ||
               pan.state == UIGestureRecognizerStateCancelled) {
        if (!self.pendingStart)
            [self.renderer resumeAfter:1.5]; // a new page, if there is one, will say so itself
    }
}

/// A picture saved for a chapter next to this one may be one we can show: look again, but not for
/// every single page.
- (void)rendererDidSavePictureForChapter:(NSUInteger)chapter {
    if (labs((long)chapter - (long)self.chapterIndex) > 1 || self.overlayRefreshTimer)
        return;
    self.overlayRefreshTimer =
        [NSTimer scheduledTimerWithTimeInterval:0.4
                                         target:self
                                       selector:@selector(refreshOverlaysFromTimer)
                                       userInfo:nil
                                        repeats:NO];
}

- (void)refreshOverlaysFromTimer {
    self.overlayRefreshTimer = nil;
    [self refreshOverlays];
}

// ---- what the background renderer asks of this reader ----

- (NSUInteger)rendererChapterCount {
    return self.package.spine.count;
}

- (NSString *)rendererHTMLForChapter:(NSUInteger)chapter baseURL:(NSURL **)baseURL {
    return [self htmlForChapterIndex:chapter baseURL:baseURL];
}

- (NSDictionary *)rendererPageConfigWithGeneration:(NSInteger)generation {
    NSMutableDictionary *config = [[self pageConfigWithOffset:0 atEnd:NO] mutableCopy];
    config[@"gen"] = @(generation);
    return config;
}

- (NSString *)rendererKeyForChapter:(NSUInteger)chapter page:(NSInteger)page {
    return [self pageKeyForChapter:chapter page:page];
}

- (UIColor *)rendererBackgroundColor {
    return ColorFromHex(self.settings.theme.background);
}

- (RDPageStore *)rendererStore {
    return self.pageStore;
}

// ---- progress and saving ----

- (RDLocation *)currentLocation {
    return [RDLocation locationWithSpineIndex:self.chapterIndex offset:self.currentOffset];
}

- (double)bookFraction {
    return [self.bookProgress fractionAtLocation:[self currentLocation]];
}

- (void)updateProgressLabel {
    NSString *chapter = nil;
    for (RDEPUBTOCEntry *entry in self.package.toc) {
        if (entry.spineIndex == self.chapterIndex ||
            (entry.spineIndex != NSNotFound && entry.spineIndex <= self.chapterIndex))
            chapter = entry.title;
        if (entry.spineIndex > self.chapterIndex && entry.spineIndex != NSNotFound)
            break;
    }
    self.progressLabel.text = [NSString
        stringWithFormat:@"%.0f%%%@", [self bookFraction] * 100,
                         chapter.length ? [@"   ·   " stringByAppendingString:chapter] : @""];
}

- (void)scheduleSave {
    [self.saveTimer invalidate];
    self.saveTimer = [NSTimer scheduledTimerWithTimeInterval:2
                                                      target:self
                                                    selector:@selector(saveNow)
                                                    userInfo:nil
                                                     repeats:NO];
}

- (void)saveNow {
    [self.saveTimer invalidate];
    self.saveTimer = nil;
    if (!self.opened)
        return;
    [self.store setPosition:[self currentLocation]];
    NSError *error = nil;
    if (![self.store save:&error])
        NSLog(@"RD could not save the reading position: %@", error);
    [self.library recordReadingOfBook:self.book
                             progress:[self bookFraction]
                                   at:[[NSDate date] timeIntervalSince1970]];
    if (![self.library save:&error])
        NSLog(@"RD could not save the library: %@", error);
}

@end

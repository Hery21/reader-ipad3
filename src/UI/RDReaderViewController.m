#import "RDReaderViewController.h"
#import "RDAnnotationStore.h"
#import "RDChapterHTML.h"
#import "RDContentsViewController.h"
#import "RDEPUBPackage.h"
#import "RDLocation.h"
#import "RDPageKey.h"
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

@interface RDReaderViewController ()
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
@property (nonatomic, strong) NSTimer *prewarmTimer;
@property (nonatomic, strong) UIView *prewarmCover;
@property (nonatomic)
    NSInteger prewarmStep; // 0 = next page not yet warmed, 1 = previous page, 2 = done
@property (nonatomic) NSInteger prewarmScreen; // the screen being read when warming began
@property (nonatomic, strong) RDPageStore *pageStore;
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
    [self.prewarmTimer invalidate];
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

- (void)loadChapter:(NSUInteger)index
             offset:(NSUInteger)offset
              atEnd:(BOOL)atEnd
           fragment:(NSString *)fragment {
    RDEPUBItem *item = self.package.spine[index];
    NSData *data = [NSData
        dataWithContentsOfFile:[self.bookDirectory stringByAppendingPathComponent:item.path]];
    NSMutableArray *scripts = [NSMutableArray array];
    for (NSString *name in @[ @"anchor", @"layout", @"position", @"reader" ]) {
        [scripts
            addObject:[[NSBundle mainBundle] URLForResource:name withExtension:@"js"].absoluteString
                          ?: @""];
    }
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
    NSString *html = [RDChapterHTML htmlFromChapterData:data ?: [NSData data]
                                                    css:self.settings.css
                                            scriptNames:scripts];
    NSString *folder = [[self.bookDirectory stringByAppendingPathComponent:item.path]
        stringByDeletingLastPathComponent];
    [self.webView loadHTMLString:html baseURL:[NSURL fileURLWithPath:folder isDirectory:YES]];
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
        [self schedulePrewarm];
    } else if ([kind isEqualToString:@"moved"]) {
        self.currentOffset = [info[@"offset"] unsignedIntegerValue];
        self.screens = [info[@"screens"] integerValue];
        [self updateProgressLabel];
        [self scheduleSave];
        [self refreshOverlays];
        [self schedulePrewarm];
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
// The iPad 3 paints a page only when it scrolls into view and forgets it again, so every swipe
// showed a blank page that filled in slowly. So the app keeps a picture of every page it has seen,
// in memory and on disk (RDPageStore), filed by book, layout, screen size, chapter and page.
// Pictures are laid over the pages either side of the one being read, and the empty screen at the
// end of a chapter shows the next chapter's first page (or the previous chapter's last page before
// it), so a swipe, even into another chapter, shows a finished page at once while the live page
// paints underneath. To get the neighbours painted at all, the app rests on a page, then briefly
// jumps to the next and previous page behind a snapshot of the current one, takes their pictures,
// and returns.

- (void)resetSnapshots {
    [self cancelPrewarm]; // also undoes a jump to a neighbouring page that is already under way
    [self.prewarmTimer invalidate];
    self.prewarmTimer = nil;
    [self.overlayTimer invalidate];
    self.overlayTimer = nil;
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

/// A picture of what the web view shows now, filed as `screen` of this chapter (and as the last
/// page if it is).
- (void)cacheScreen:(NSInteger)screen {
    if (screen < 1 || screen > self.screens - 2)
        return;
    NSString *key = [self pageKeyForChapter:self.chapterIndex page:screen - 1];
    BOOL isLast = screen == self.screens - 2;
    NSString *lastKey = [self pageKeyForChapter:self.chapterIndex page:RDPageLast];
    if ([self.pageStore hasImageForKey:key] && (!isLast || [self.pageStore hasImageForKey:lastKey]))
        return;
    if (!self.pageFolderTidied) { // a different layout's pictures are of no use: keep the disk use
                                  // bounded
        self.pageFolderTidied = YES;
        CGSize size = self.webView.bounds.size;
        NSString *layoutFolder = [RDPageKey layoutFolderForBook:self.book.identifier
                                                         layout:[self layoutKey]
                                                          width:size.width
                                                         height:size.height];
        [self.pageStore
            removeOtherLayoutsInBookFolder:[layoutFolder stringByDeletingLastPathComponent]
                                   keeping:layoutFolder];
    }
    CGSize size = self.webView.bounds.size;
    UIGraphicsBeginImageContextWithOptions(size, YES, 0);
    [self.webView drawViewHierarchyInRect:CGRectMake(0, 0, size.width, size.height)
                       afterScreenUpdates:NO];
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    [self.pageStore storeImage:image forKey:key];
    if (isLast)
        [self.pageStore storeImage:image forKey:lastKey];
}

/// Pictures over the screens either side of the current one, taken away again from the current one
/// once it has had time to paint for real.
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
    [self.overlayTimer invalidate];
    self.overlayTimer = [NSTimer scheduledTimerWithTimeInterval:0.7
                                                         target:self
                                                       selector:@selector(dropCurrentOverlay)
                                                       userInfo:nil
                                                        repeats:NO];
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
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
                       if (self.arrivalCover != cover)
                           return;
                       [UIView animateWithDuration:0.15
                           animations:^{
                               cover.alpha = 0;
                           }
                           completion:^(BOOL finished) {
                               [cover removeFromSuperview];
                               if (self.arrivalCover == cover)
                                   self.arrivalCover = nil;
                           }];
                   });
}

- (void)userTouchedPage:(UIPanGestureRecognizer *)pan {
    if (pan.state == UIGestureRecognizerStateBegan)
        [self cancelPrewarm];
}

- (void)cancelPrewarm {
    [self.prewarmTimer invalidate];
    self.prewarmTimer = nil;
    if (!self.prewarmCover)
        return;
    UIScrollView *scroll = self.webView.scrollView;
    [scroll setContentOffset:CGPointMake(self.prewarmScreen * scroll.bounds.size.width, 0)
                    animated:NO];
    [self js:@"Reader.hold(false)"];
    [self.prewarmCover removeFromSuperview];
    self.prewarmCover = nil;
}

- (void)schedulePrewarm {
    [self cancelPrewarm];
    self.prewarmStep = 0;
    if (!self.settings.paged)
        return;
    self.prewarmTimer = [NSTimer scheduledTimerWithTimeInterval:0.6
                                                         target:self
                                                       selector:@selector(prewarmNeighbour)
                                                       userInfo:nil
                                                        repeats:NO];
}

- (void)prewarmNeighbour {
    self.prewarmTimer = nil;
    UIScrollView *scroll = self.webView.scrollView;
    CGFloat width = scroll.bounds.size.width;
    if (!self.settings.paged || scroll.isDragging || scroll.isDecelerating || width <= 0 ||
        self.pendingStart)
        return;
    NSInteger current = lround(scroll.contentOffset.x / width);
    [self cacheScreen:current]; // the page being read is painted: keep a picture of it too
    NSInteger target = current + (self.prewarmStep == 0 ? 1 : -1);
    if (target < 1 || target > self.screens - 2 ||
        [self pictureForScreen:target]) { // an empty end screen, or already kept
        self.prewarmStep++;
        if (self.prewarmStep < 2)
            [self prewarmNeighbour];
        else
            [self refreshOverlays];
        return;
    }
    self.prewarmScreen = current;
    self.prewarmCover = [self.webView snapshotViewAfterScreenUpdates:NO];
    self.prewarmCover.frame = self.webView.frame;
    [self.view insertSubview:self.prewarmCover aboveSubview:self.webView];
    [self js:@"Reader.hold(true)"];
    CFTimeInterval started = CACurrentMediaTime();
    [scroll setContentOffset:CGPointMake(target * width, 0) animated:NO];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
                       if (!self.prewarmCover)
                           return; // cancelled
                       [self cacheScreen:target];
                       [scroll setContentOffset:CGPointMake(current * width, 0) animated:NO];
                       [self js:@"Reader.hold(false)"];
                       [self.prewarmCover removeFromSuperview];
                       self.prewarmCover = nil;
                       NSLog(@"RD pictured screen %ld (from %ld) in %.0f ms", (long)target,
                             (long)current, (CACurrentMediaTime() - started) * 1000);
                       self.prewarmStep++;
                       if (self.prewarmStep < 2)
                           self.prewarmTimer =
                               [NSTimer scheduledTimerWithTimeInterval:0.15
                                                                target:self
                                                              selector:@selector(prewarmNeighbour)
                                                              userInfo:nil
                                                               repeats:NO];
                       else
                           [self refreshOverlays];
                   });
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

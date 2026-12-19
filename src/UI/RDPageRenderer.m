#import "RDPageRenderer.h"
#import "RDPageKey.h"

static const NSTimeInterval kPaintWait =
    0.45; // how long the iPad is given to paint a page before it is photographed
static const NSInteger kPaintAttempts = 3;

@interface RDPageRenderer ()
@property (nonatomic, weak) id<RDPageRendererSource> source;
@property (nonatomic, strong) UIWebView *webView;
@property (nonatomic) NSInteger generation;
@property (nonatomic) NSInteger token; // bumped to cancel steps already scheduled
@property (nonatomic) BOOL paused, stopped;
@property (nonatomic) NSInteger focusChapter, focusPage;
@property (nonatomic, strong) NSMutableIndexSet *finished; // chapters done in this layout
// the chapter being drawn
@property (nonatomic) BOOL working, loaded, started;
@property (nonatomic) NSInteger chapter;
@property (nonatomic) NSInteger pageCount;
@property (nonatomic, strong) NSMutableArray *queue; // page numbers still to draw
@property (nonatomic) NSInteger attempts;
@property (nonatomic) BOOL waiting; // the page is scrolled to and being given time to paint
@property (nonatomic) CFTimeInterval chapterStarted;
@end

@implementation RDPageRenderer

- (instancetype)initWithSource:(id<RDPageRendererSource>)source
                     container:(UIView *)container
                         below:(UIView *)view {
    if ((self = [super init])) {
        _source = source;
        _webView = [[UIWebView alloc] initWithFrame:view.frame];
        _webView.delegate = self;
        _webView.scalesPageToFit = NO;
        _webView.opaque = YES;
        _webView.userInteractionEnabled = NO;
        _webView.scrollView.pagingEnabled = YES;
        _webView.scrollView.bounces = NO;
        _finished = [NSMutableIndexSet indexSet];
        _stopped = YES;
        [container insertSubview:_webView belowSubview:view];
    }
    return self;
}

- (void)dealloc {
    _webView.delegate = nil;
}

- (void)setFrame:(CGRect)frame {
    self.webView.frame = frame;
}

// ---- control ----

- (void)focusOnChapter:(NSUInteger)chapter page:(NSInteger)page {
    BOOL moved = labs((long)chapter - (long)self.focusChapter) > 2;
    self.focusChapter = (NSInteger)chapter;
    self.focusPage = page;
    if (self.stopped) {
        self.stopped = NO; // work begins at the next resumeAfter:
        self.working = NO;
    } else if (moved && self.working && labs(self.chapter - self.focusChapter) > 2) {
        self.working = NO; // the reader jumped far away: start again near them
        self.waiting = NO;
        self.token++;
    }
}

- (void)pause {
    self.paused = YES;
    self.token++; // a step already scheduled does nothing
    self.waiting = NO;
}

- (void)resumeAfter:(NSTimeInterval)delay {
    self.paused = NO;
    self.waiting = NO;
    self.token++; // replaces any step already scheduled, so there is only ever one
    if (!self.stopped)
        [self scheduleStep:delay];
}

- (void)stop {
    self.stopped = YES;
    self.working = NO;
    self.loaded = NO;
    self.waiting = NO;
    self.generation++;
    self.token++;
    [self.finished removeAllIndexes];
    [self.webView stopLoading];
    // Every web view in the app shares one web thread, so a page left laid out here would still
    // cost the reader's own page time whenever the view is resized. Replace it with an empty one.
    [self.webView loadHTMLString:@"" baseURL:nil];
}

- (void)scheduleStep:(NSTimeInterval)delay {
    NSInteger token = self.token;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
                       if (token == self.token)
                           [self step];
                   });
}

// ---- the work ----

- (BOOL)isChapterDone:(NSInteger)chapter {
    if ([self.finished containsIndex:(NSUInteger)chapter])
        return YES;
    NSString *marker = [self.source rendererKeyForChapter:(NSUInteger)chapter page:RDPageDone];
    return [[self.source rendererStore] hasImageForKey:marker];
}

/// The unfinished chapter nearest the reader: the chapter itself, then the next, then the one
/// before, and so on.
- (NSInteger)nextChapter {
    NSInteger count = (NSInteger)[self.source rendererChapterCount];
    for (NSInteger distance = 0; distance < count; distance++) {
        for (NSInteger sign = 0; sign < (distance == 0 ? 1 : 2); sign++) {
            NSInteger chapter = self.focusChapter + (sign == 0 ? distance : -distance);
            if (chapter >= 0 && chapter < count && ![self isChapterDone:chapter])
                return chapter;
        }
    }
    return -1;
}

- (void)step {
    if (self.paused || self.stopped || self.waiting)
        return;
    if (!self.working)
        return [self beginChapter];
    if (!self.loaded)
        return; // waiting for the page to say it is laid out
    [self drawNextPage];
}

- (void)beginChapter {
    NSInteger chapter = [self nextChapter];
    if (chapter < 0)
        return; // the whole book is drawn
    self.chapter = chapter;
    self.working = YES;
    self.loaded = NO;
    self.started = NO;
    self.queue = nil;
    self.generation++;
    self.chapterStarted = CACurrentMediaTime();
    NSURL *base = nil;
    NSString *html = [self.source rendererHTMLForChapter:(NSUInteger)chapter baseURL:&base];
    [self.webView loadHTMLString:html baseURL:base];
}

- (void)webViewDidFinishLoad:(UIWebView *)webView {
    if (!self.working || self.loaded)
        return;
    NSDictionary *config = [self.source rendererPageConfigWithGeneration:self.generation];
    NSData *json = [NSJSONSerialization dataWithJSONObject:config options:0 error:NULL];
    [webView stringByEvaluatingJavaScriptFromString:
                 [NSString stringWithFormat:@"Reader.start(%@)",
                                            [[NSString alloc] initWithData:json
                                                                  encoding:NSUTF8StringEncoding]]];
}

- (BOOL)webView:(UIWebView *)webView
    shouldStartLoadWithRequest:(NSURLRequest *)request
                navigationType:(UIWebViewNavigationType)navigationType {
    NSURL *url = request.URL;
    if (![url.scheme isEqualToString:@"reader"])
        return navigationType != UIWebViewNavigationTypeLinkClicked;
    NSString *json = [url.query stringByRemovingPercentEncoding];
    NSDictionary *info =
        json ? [NSJSONSerialization JSONObjectWithData:[json dataUsingEncoding:NSUTF8StringEncoding]
                                               options:0
                                                 error:NULL]
             : nil;
    if ([url.host isEqualToString:@"ready"] && [info isKindOfClass:[NSDictionary class]] &&
        [info[@"gen"] integerValue] == self.generation && self.working && !self.loaded) {
        [self pageLaidOut:[info[@"screens"] integerValue]];
    }
    return NO;
}

/// The chapter is laid out: queue its pages, those nearest the reader first when it is the chapter
/// being read.
- (void)pageLaidOut:(NSInteger)screens {
    self.loaded = YES;
    self.pageCount = MAX(0, screens - 2);
    NSMutableArray *pages = [NSMutableArray array];
    for (NSInteger page = 0; page < self.pageCount; page++)
        [pages addObject:@(page)];
    NSInteger center = self.chapter == self.focusChapter
                           ? self.focusPage
                           : (self.chapter > self.focusChapter ? 0 : self.pageCount - 1);
    [pages sortUsingComparator:^NSComparisonResult(NSNumber *a, NSNumber *b) {
        long da = labs(a.integerValue - center), db = labs(b.integerValue - center);
        return da < db ? NSOrderedAscending : (da > db ? NSOrderedDescending : NSOrderedSame);
    }];
    self.queue = pages;
    self.attempts = 0;
    NSLog(@"RD renderer: chapter %ld laid out in %.0f ms, %ld pages", (long)self.chapter,
          (CACurrentMediaTime() - self.chapterStarted) * 1000, (long)self.pageCount);
    [self scheduleStep:0.05];
}

- (void)drawNextPage {
    while (self.queue.count) {
        NSInteger page = [self.queue.firstObject integerValue];
        if (![[self.source rendererStore]
                hasImageForKey:[self.source rendererKeyForChapter:(NSUInteger)self.chapter
                                                             page:page]])
            break;
        [self.queue removeObjectAtIndex:0]; // saved by an earlier visit
        self.attempts = 0;
    }
    if (!self.queue.count)
        return [self finishChapter];
    NSInteger page = [self.queue.firstObject integerValue];
    CGFloat width = self.webView.bounds.size.width;
    [self.webView.scrollView setContentOffset:CGPointMake((page + 1) * width, 0) animated:NO];
    self.waiting = YES;
    NSInteger token = self.token, generation = self.generation;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kPaintWait * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
                       if (token != self.token || generation != self.generation)
                           return;
                       self.waiting = NO;
                       [self photographPage:page];
                   });
}

- (void)photographPage:(NSInteger)page {
    CFTimeInterval started = CACurrentMediaTime();
    UIImage *picture = [RDPageStore captureView:self.webView];
    RDPaintResult result = [RDPageStore checkPicture:picture
                                          background:[self.source rendererBackgroundColor]];
    BOOL lastTry = self.attempts + 1 >= kPaintAttempts;
    if (result == RDPaintResultPainted ||
        (result == RDPaintResultBlank &&
         lastTry)) { // a page still blank after three tries really is
        RDPageStore *store = [self.source rendererStore];
        [store storeImage:picture
                   forKey:[self.source rendererKeyForChapter:(NSUInteger)self.chapter page:page]];
        if (page == self.pageCount - 1)
            [store storeImage:picture
                       forKey:[self.source rendererKeyForChapter:(NSUInteger)self.chapter
                                                            page:RDPageLast]];
        NSLog(@"RD renderer: chapter %ld page %ld %@ (%.0f ms to photograph, attempt %ld)",
              (long)self.chapter, (long)page,
              result == RDPaintResultPainted ? @"saved" : @"saved blank",
              (CACurrentMediaTime() - started) * 1000, (long)self.attempts + 1);
        [self.queue removeObject:@(page)];
        self.attempts = 0;
        [self.source rendererDidSavePictureForChapter:(NSUInteger)self.chapter];
    } else if (lastTry) {
        NSLog(@"RD renderer: chapter %ld page %ld never painted properly (%@), skipped",
              (long)self.chapter, (long)page,
              result == RDPaintResultBlank ? @"blank" : @"bad margins");
        [self.queue removeObject:@(page)];
        self.attempts = 0;
    } else {
        self.attempts++; // not painted yet: give it longer
        [self scheduleStep:0.1];
        return;
    }
    [self scheduleStep:0.05];
}

- (void)finishChapter {
    BOOL complete = YES;
    for (NSInteger page = 0; page < self.pageCount && complete; page++)
        complete = [[self.source rendererStore]
            hasImageForKey:[self.source rendererKeyForChapter:(NSUInteger)self.chapter page:page]];
    if (complete)
        [[self.source rendererStore]
            storeMarkerForKey:[self.source rendererKeyForChapter:(NSUInteger)self.chapter
                                                            page:RDPageDone]];
    [self.finished
        addIndex:(NSUInteger)self.chapter]; // either way, do not come back to it in this layout
    NSLog(@"RD renderer: chapter %ld finished (%@) in %.0f ms", (long)self.chapter,
          complete ? @"all pages saved" : @"some pages skipped",
          (CACurrentMediaTime() - self.chapterStarted) * 1000);
    self.working = NO;
    [self scheduleStep:0.1];
}

@end

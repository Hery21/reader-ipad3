// Spike D: can the iPad 3 scroll a big PDF? Tiled page views, only the visible pages +-1 alive.
// Throwaway and untested by design; it reports speed and memory, nothing more.
#import <UIKit/UIKit.h>
#import <mach/mach.h>

static double ResidentMB(void) {
    struct mach_task_basic_info info;
    mach_msg_type_number_t count = MACH_TASK_BASIC_INFO_COUNT;
    if (task_info(mach_task_self(), MACH_TASK_BASIC_INFO, (task_info_t)&info, &count) != KERN_SUCCESS) return -1;
    return info.resident_size / 1048576.0;
}

@interface SpikePageView : UIView
@property(nonatomic) CGPDFPageRef page;
@end

@implementation SpikePageView
+ (Class)layerClass { return [CATiledLayer class]; }
- (instancetype)initWithFrame:(CGRect)frame page:(CGPDFPageRef)page {
    if ((self = [super initWithFrame:frame])) {
        self.page = CGPDFPageRetain(page); // a page keeps its document alive; tiles draw on other threads
        self.backgroundColor = [UIColor whiteColor];
        CATiledLayer *layer = (CATiledLayer *)self.layer;
        layer.tileSize = CGSizeMake(512, 512);
        layer.levelsOfDetail = 1;
        layer.levelsOfDetailBias = 0;
    }
    return self;
}
- (void)dealloc { CGPDFPageRelease(_page); }
- (void)drawRect:(CGRect)rect {
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGContextSetRGBFillColor(ctx, 1, 1, 1, 1);
    CGContextFillRect(ctx, rect);
    CGContextTranslateCTM(ctx, 0, self.bounds.size.height);
    CGContextScaleCTM(ctx, 1, -1);
    CGContextConcatCTM(ctx, CGPDFPageGetDrawingTransform(self.page, kCGPDFCropBox, self.bounds, 0, true));
    CGContextDrawPDFPage(ctx, self.page);
}
@end

static UIImage *RenderPage(CGPDFPageRef page, CGFloat w, CGFloat h, CGFloat scale) {
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(w, h), YES, scale);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGContextSetRGBFillColor(ctx, 1, 1, 1, 1);
    CGContextFillRect(ctx, CGRectMake(0, 0, w, h));
    CGContextTranslateCTM(ctx, 0, h);
    CGContextScaleCTM(ctx, 1, -1);
    CGContextConcatCTM(ctx, CGPDFPageGetDrawingTransform(page, kCGPDFCropBox, CGRectMake(0, 0, w, h), 0, true));
    CGContextDrawPDFPage(ctx, page);
    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

@interface SpikePDFController : UIViewController <UIScrollViewDelegate>
@property(nonatomic, strong) UIScrollView *scroll;
@property(nonatomic, strong) UILabel *status;
@property(nonatomic, strong) NSMutableDictionary *pageViews;
@property(nonatomic, copy) NSArray *files;
@property(nonatomic) NSInteger fileIndex;
@property(nonatomic) CGPDFDocumentRef doc;
@property(nonatomic) size_t pageCount;
@property(nonatomic) CGFloat rowHeight, pageHeight, laidOutWidth;
@property(nonatomic, strong) CADisplayLink *link;
@property(nonatomic, strong) NSMutableArray *stamps;
@property(nonatomic) CFTimeInterval autoStart;
@property(nonatomic) double startMB, peakMB, openMs;
@property(nonatomic) NSInteger warnings;
@property(nonatomic) BOOL suiteMode, suiteStarted;
@property(nonatomic, strong) NSMutableArray *jobs;
// Bitmap mode: whole pages drawn once, off the main thread, into a small cache.
@property(nonatomic) BOOL useBitmaps;
@property(nonatomic) CGFloat renderScale;
@property(nonatomic, strong) NSCache *images, *lowImages;
@property(nonatomic) NSInteger generation;
@property(nonatomic, strong) NSMutableSet *pending;
@property(nonatomic, strong) NSMutableArray *renderTimes;
@property(nonatomic, strong) dispatch_queue_t renderQueue;
@property(nonatomic) NSInteger visibleFirst, visibleLast;
@property(nonatomic) NSInteger blankTicks;
@end

@implementation SpikePDFController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor darkGrayColor];
    self.pageViews = [NSMutableDictionary dictionary];
    self.renderScale = [UIScreen mainScreen].scale;
    self.images = [NSCache new];
    self.images.totalCostLimit = 90 * 1024 * 1024;
    self.lowImages = [NSCache new];
    self.pending = [NSMutableSet set];
    self.renderTimes = [NSMutableArray array];
    self.renderQueue = dispatch_queue_create("spike.render", DISPATCH_QUEUE_SERIAL);
    self.scroll = [UIScrollView new];
    self.scroll.delegate = self;
    [self.view addSubview:self.scroll];

    UIToolbar *bar = [UIToolbar new];
    bar.tag = 1;
    UIBarButtonItem *flex = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemFlexibleSpace target:nil action:nil];
    NSArray *titles = @[ @"Close", @"Next PDF", @"Page 200", @"Auto-scroll", @"Tiled/Bitmap", @"2x/1x" ];
    NSArray *sels = @[ @"closeTapped", @"nextTapped", @"jumpTapped", @"autoTapped", @"modeTapped", @"scaleTapped" ];
    NSMutableArray *items = [NSMutableArray array];
    for (NSUInteger i = 0; i < titles.count; i++) {
        [items addObjectsFromArray:@[ [[UIBarButtonItem alloc] initWithTitle:titles[i] style:UIBarButtonItemStylePlain target:self action:NSSelectorFromString(sels[i])], flex ]];
    }
    bar.items = items;
    [self.view addSubview:bar];

    self.status = [UILabel new];
    self.status.numberOfLines = 0;
    self.status.font = [UIFont fontWithName:@"Courier" size:12];
    self.status.textColor = [UIColor whiteColor];
    self.status.backgroundColor = [UIColor colorWithWhite:0.1 alpha:1];
    [self.view addSubview:self.status];

    NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    NSMutableArray *found = [NSMutableArray array];
    for (NSString *name in [[NSFileManager defaultManager] contentsOfDirectoryAtPath:docs error:nil]) {
        if ([name.pathExtension.lowercaseString isEqualToString:@"pdf"]) [found addObject:[docs stringByAppendingPathComponent:name]];
    }
    // afcclient --documents is refused for this fake-signed app, so sample PDFs ride in the bundle.
    [found addObjectsFromArray:[[NSBundle mainBundle] pathsForResourcesOfType:@"pdf" inDirectory:nil]];
    self.files = [found sortedArrayUsingSelector:@selector(compare:)];
    [self say:self.files.count ? @"loading..." : @"No PDFs in the app (put them in samples/ and redeploy)"];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if (self.suiteMode && !self.suiteStarted) { self.suiteStarted = YES; [self runSuite]; }
}

// Automated run: every PDF at 1x and 2x. Time to the first image and to the sharp page after a jump
// to page 200, then a slow auto-scroll for blank frames and memory.
- (void)runSuite {
    self.useBitmaps = YES;
    self.jobs = [NSMutableArray array];
    for (NSUInteger f = 0; f < self.files.count; f++) for (NSNumber *scale in @[ @1, @2 ]) [self.jobs addObject:@[ @(f), scale ]];
    [self nextJob];
}

- (void)nextJob {
    if (!self.jobs.count) {
        NSLog(@"SPIKE {\"suite\":\"pdf\",\"done\":true}");
        [self dismissViewControllerAnimated:NO completion:nil];
        return;
    }
    NSArray *job = self.jobs.firstObject;
    [self.jobs removeObjectAtIndex:0];
    self.fileIndex = [job[0] integerValue];
    self.renderScale = [job[1] doubleValue];
    [self openFile:self.fileIndex];
    NSInteger target = MIN(199, (NSInteger)self.pageCount - 1);
    self.scroll.contentOffset = CGPointMake(0, target * self.rowHeight);
    [self pollTarget:target start:CACurrentMediaTime() firstImage:-1];
}

- (void)pollTarget:(NSInteger)target start:(CFTimeInterval)t0 firstImage:(double)first {
    double now = (CACurrentMediaTime() - t0) * 1000;
    UIImageView *v = (UIImageView *)self.pageViews[@(target)];
    BOOL haveImage = [v isKindOfClass:[UIImageView class]] && v.image != nil;
    BOOL sharp = [self.images objectForKey:@(target)] != nil;
    if (haveImage && first < 0) first = now;
    if (sharp || now > 10000) {
        NSLog(@"SPIKE {\"suite\":\"pdf\",\"check\":\"jump to page %ld\",\"file\":\"%@\",\"scale\":%.0f,\"firstImageMs\":%.0f,\"sharpMs\":%.0f,\"timedOut\":%d}",
              (long)target + 1, [self.files[self.fileIndex % self.files.count] lastPathComponent], self.renderScale, first, now, !sharp);
        [self autoTapped];
        return;
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.05 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [self pollTarget:target start:t0 firstImage:first]; });
}

- (void)viewDidLayoutSubviews {
    CGRect b = self.view.bounds;
    CGFloat statusH = 90;
    [self.view viewWithTag:1].frame = CGRectMake(0, 20, b.size.width, 44);
    self.scroll.frame = CGRectMake(0, 64, b.size.width, b.size.height - 64 - statusH);
    self.status.frame = CGRectMake(0, b.size.height - statusH, b.size.width, statusH);
    if (self.files.count && !self.doc) [self openFile:self.fileIndex];
    else if (self.doc && self.laidOutWidth != self.scroll.bounds.size.width) [self layoutDocument];
}

- (void)dealloc { if (_doc) CGPDFDocumentRelease(_doc); }
- (void)say:(NSString *)t { NSLog(@"SPIKE %@", t); self.status.text = t; }
- (void)didReceiveMemoryWarning { self.warnings++; NSLog(@"SPIKE memory warning #%ld at %.0f MB", (long)self.warnings, ResidentMB()); [super didReceiveMemoryWarning]; }

- (void)openFile:(NSInteger)index {
    self.generation++; // results of jobs started for the old document are ignored
    [self.images removeAllObjects];
    [self.lowImages removeAllObjects];
    [self.pending removeAllObjects];
    [self.renderTimes removeAllObjects];
    for (UIView *v in self.pageViews.allValues) [v removeFromSuperview];
    [self.pageViews removeAllObjects];
    if (self.doc) { CGPDFDocumentRelease(self.doc); self.doc = NULL; }
    NSString *path = self.files[index % self.files.count];
    self.startMB = ResidentMB();
    CFTimeInterval t0 = CACurrentMediaTime();
    self.doc = CGPDFDocumentCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:path]);
    self.pageCount = self.doc ? CGPDFDocumentGetNumberOfPages(self.doc) : 0;
    self.openMs = (CACurrentMediaTime() - t0) * 1000;
    if (!self.pageCount) { [self say:@"could not open PDF"]; return; }
    [self layoutDocument];
    [self say:[NSString stringWithFormat:@"{\"test\":\"D open\",\"file\":\"%@\",\"pages\":%zu,\"openMs\":%.0f,\"residentMB\":%.0f}",
        path.lastPathComponent, self.pageCount, self.openMs, ResidentMB()]];
}

// shortcut: assumes every page has the first page's shape; the real reader sizes pages individually.
- (void)layoutDocument {
    for (UIView *v in self.pageViews.allValues) [v removeFromSuperview];
    [self.pageViews removeAllObjects];
    CGFloat width = self.scroll.bounds.size.width;
    self.laidOutWidth = width;
    CGRect box = CGPDFPageGetBoxRect(CGPDFDocumentGetPage(self.doc, 1), kCGPDFCropBox);
    self.pageHeight = width * box.size.height / box.size.width;
    self.rowHeight = self.pageHeight + 8;
    self.scroll.contentSize = CGSizeMake(width, self.rowHeight * self.pageCount);
    [self layoutPages];
}

- (void)layoutPages {
    if (!self.rowHeight) return;
    CGFloat y = self.scroll.contentOffset.y;
    NSInteger first = MAX(0, (NSInteger)floor(y / self.rowHeight) - 1);
    NSInteger last = MIN((NSInteger)self.pageCount - 1, (NSInteger)floor((y + self.scroll.bounds.size.height) / self.rowHeight) + 1);
    for (NSNumber *key in [self.pageViews.allKeys copy]) {
        if (key.integerValue < first || key.integerValue > last) {
            [self.pageViews[key] removeFromSuperview];
            [self.pageViews removeObjectForKey:key];
        }
    }
    for (NSInteger i = first; i <= last; i++) {
        if (self.pageViews[@(i)]) continue;
        CGRect frame = CGRectMake(0, i * self.rowHeight, self.laidOutWidth, self.pageHeight);
        UIView *v;
        if (self.useBitmaps) {
            UIImageView *iv = [[UIImageView alloc] initWithFrame:frame];
            iv.backgroundColor = [UIColor whiteColor];
            iv.image = [self.images objectForKey:@(i)] ?: [self.lowImages objectForKey:@(i)];
            v = iv;
        } else {
            v = [[SpikePageView alloc] initWithFrame:frame page:CGPDFDocumentGetPage(self.doc, i + 1)];
        }
        [self.scroll addSubview:v];
        self.pageViews[@(i)] = v;
    }
    self.visibleFirst = first;
    self.visibleLast = last;
    if (self.useBitmaps) {
        for (NSInteger i = MAX(0, first); i <= MIN((NSInteger)self.pageCount - 1, last + 1); i++) [self requestBitmap:i];
    }
}

- (void)requestBitmap:(NSInteger)i {
    if ([self.images objectForKey:@(i)] || [self.pending containsObject:@(i)]) return;
    [self.pending addObject:@(i)];
    NSInteger generation = self.generation;
    CGPDFPageRef page = CGPDFPageRetain(CGPDFDocumentGetPage(self.doc, i + 1)); // on this thread, before the doc can go
    CGFloat w = self.laidOutWidth, h = self.pageHeight, scale = self.renderScale;
    dispatch_async(self.renderQueue, ^{
        if (generation != self.generation || i < self.visibleFirst - 1 || i > self.visibleLast + 2) { // stale or scrolled past
            CGPDFPageRelease(page);
            dispatch_async(dispatch_get_main_queue(), ^{ if (generation == self.generation) [self.pending removeObject:@(i)]; });
            return;
        }
        CFTimeInterval t0 = CACurrentMediaTime();
        UIImage *low = [self.lowImages objectForKey:@(i)] ?: RenderPage(page, w, h, scale * 0.25);
        double lowMs = (CACurrentMediaTime() - t0) * 1000;
        dispatch_async(dispatch_get_main_queue(), ^{
            if (generation != self.generation) return;
            [self.lowImages setObject:low forKey:@(i) cost:(NSUInteger)(w * h * scale * scale * 0.25 * 0.25 * 4)];
            UIView *v = self.pageViews[@(i)];
            if ([v isKindOfClass:[UIImageView class]] && !((UIImageView *)v).image) ((UIImageView *)v).image = low;
        });
        CFTimeInterval t1 = CACurrentMediaTime();
        UIImage *img = RenderPage(page, w, h, scale);
        double ms = (CACurrentMediaTime() - t1) * 1000;
        CGPDFPageRelease(page);
        dispatch_async(dispatch_get_main_queue(), ^{
            if (generation != self.generation) return;
            [self.pending removeObject:@(i)];
            [self.images setObject:img forKey:@(i) cost:(NSUInteger)(w * h * scale * scale * 4)];
            [self.renderTimes addObject:@[ @(lowMs), @(ms) ]];
            UIView *v = self.pageViews[@(i)];
            if ([v isKindOfClass:[UIImageView class]]) ((UIImageView *)v).image = img;
            if (self.renderTimes.count % 10 == 0) {
                double lowSum = 0, fullSum = 0, worst = 0;
                for (NSArray *pair in self.renderTimes) { lowSum += [pair[0] doubleValue]; fullSum += [pair[1] doubleValue]; worst = MAX(worst, [pair[1] doubleValue]); }
                NSUInteger n = self.renderTimes.count;
                NSLog(@"SPIKE {\"test\":\"D page render\",\"scale\":%.0f,\"pagesRendered\":%lu,\"lowResAvgMs\":%.0f,\"fullAvgMs\":%.0f,\"fullWorstMs\":%.0f}",
                      scale, (unsigned long)n, lowSum / n, fullSum / n, worst);
            }
        });
    });
}

- (void)scrollViewDidScroll:(UIScrollView *)s { [self layoutPages]; }

- (void)closeTapped { [self.link invalidate]; [self dismissViewControllerAnimated:YES completion:nil]; }
- (void)resetRendering {
    self.generation++;
    [self.images removeAllObjects];
    [self.lowImages removeAllObjects];
    [self.pending removeAllObjects];
    [self.renderTimes removeAllObjects];
    [self layoutDocument];
}
- (void)modeTapped {
    self.useBitmaps = !self.useBitmaps;
    [self resetRendering];
    [self say:self.useBitmaps ? @"mode: bitmap pages" : @"mode: tiled layer"];
}
- (void)scaleTapped {
    self.renderScale = self.renderScale > 1.5 ? 1 : [UIScreen mainScreen].scale;
    [self resetRendering];
    [self say:[NSString stringWithFormat:@"render scale %.0fx", self.renderScale]];
}
- (void)nextTapped {
    if (self.files.count > 1) { self.fileIndex++; [self openFile:self.fileIndex]; self.scroll.contentOffset = CGPointZero; }
}
- (void)jumpTapped {
    self.scroll.contentOffset = CGPointMake(0, MIN(199, (NSInteger)self.pageCount - 1) * self.rowHeight);
    [self say:[NSString stringWithFormat:@"jumped; resident %.0f MB", ResidentMB()]];
}

// Scroll at half a page a second for up to 20 s; record main-thread frame gaps and peak memory.
- (void)stopAuto:(NSString *)why {
    [self.link invalidate];
    self.link = nil;
    NSLog(@"SPIKE auto-scroll stopped: %@", why);
}
- (void)scrollViewWillBeginDragging:(UIScrollView *)s { if (self.link) [self stopAuto:@"touched"]; }
- (void)autoTapped {
    if (self.link) { [self stopAuto:@"button"]; [self say:@"stopped"]; return; }
    if (!self.pageCount) return;
    self.stamps = [NSMutableArray array];
    self.warnings = 0;
    self.startMB = ResidentMB();
    self.peakMB = self.startMB;
    self.blankTicks = 0;
    self.scroll.contentOffset = CGPointZero;
    self.autoStart = CACurrentMediaTime();
    self.link = [CADisplayLink displayLinkWithTarget:self selector:@selector(autoTick:)];
    [self.link addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
}

- (void)autoTick:(CADisplayLink *)l {
    [self.stamps addObject:@(l.timestamp * 1000)];
    CFTimeInterval t = CACurrentMediaTime() - self.autoStart;
    CGFloat y = t * self.rowHeight * 0.5; // a page every 2 seconds
    CGFloat maxY = self.scroll.contentSize.height - self.scroll.bounds.size.height;
    self.peakMB = MAX(self.peakMB, ResidentMB());
    if (self.useBitmaps) {
        CGFloat top = self.scroll.contentOffset.y, bottom = top + self.scroll.bounds.size.height;
        for (NSNumber *key in self.pageViews) {
            UIView *v = self.pageViews[key];
            if (CGRectGetMaxY(v.frame) > top && v.frame.origin.y < bottom && [v isKindOfClass:[UIImageView class]] && !((UIImageView *)v).image) { self.blankTicks++; break; }
        }
    }
    if (t > 20 || y >= maxY) {
        [self.link invalidate];
        self.link = nil;
        NSMutableArray *gaps = [NSMutableArray array];
        for (NSUInteger i = 1; i < self.stamps.count; i++) [gaps addObject:@([self.stamps[i] doubleValue] - [self.stamps[i - 1] doubleValue])];
        [gaps sortUsingSelector:@selector(compare:)];
        NSUInteger over = 0;
        for (NSNumber *g in gaps) if (g.doubleValue > 34) over++;
        [self say:[NSString stringWithFormat:@"{\"test\":\"D scroll\",\"pagesPassed\":%.0f,\"frames\":%lu,\"medianMs\":%.0f,\"p95Ms\":%.0f,\"maxMs\":%.0f,\"over34ms\":%lu,\"startMB\":%.0f,\"peakMB\":%.0f,\"memWarnings\":%ld,\"mode\":\"%@\",\"scale\":%.0f,\"blankFrames\":%ld,\"file\":\"%@\"}",
            y / self.rowHeight, (unsigned long)gaps.count, [gaps[gaps.count / 2] doubleValue], [gaps[(NSUInteger)(gaps.count * 0.95)] doubleValue],
            [gaps.lastObject doubleValue], (unsigned long)over, self.startMB, self.peakMB, (long)self.warnings, self.useBitmaps ? @"bitmap" : @"tiled", self.renderScale, (long)self.blankTicks,
            [self.files[self.fileIndex % self.files.count] lastPathComponent]]];
        if (self.suiteMode) dispatch_async(dispatch_get_main_queue(), ^{ [self nextJob]; });
        return;
    }
    self.scroll.contentOffset = CGPointMake(0, y);
}
@end

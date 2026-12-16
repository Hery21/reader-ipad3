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
        self.page = page;
        self.backgroundColor = [UIColor whiteColor];
        CATiledLayer *layer = (CATiledLayer *)self.layer;
        layer.tileSize = CGSizeMake(512, 512);
        layer.levelsOfDetail = 1;
        layer.levelsOfDetailBias = 0;
    }
    return self;
}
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
@end

@implementation SpikePDFController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor darkGrayColor];
    self.pageViews = [NSMutableDictionary dictionary];
    self.scroll = [UIScrollView new];
    self.scroll.delegate = self;
    [self.view addSubview:self.scroll];

    UIToolbar *bar = [UIToolbar new];
    bar.tag = 1;
    UIBarButtonItem *flex = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemFlexibleSpace target:nil action:nil];
    NSArray *titles = @[ @"Close", @"Next PDF", @"Page 200", @"Auto-scroll test" ];
    NSArray *sels = @[ @"closeTapped", @"nextTapped", @"jumpTapped", @"autoTapped" ];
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
        SpikePageView *v = [[SpikePageView alloc] initWithFrame:frame page:CGPDFDocumentGetPage(self.doc, i + 1)];
        [self.scroll addSubview:v];
        self.pageViews[@(i)] = v;
    }
}

- (void)scrollViewDidScroll:(UIScrollView *)s { [self layoutPages]; }

- (void)closeTapped { [self.link invalidate]; [self dismissViewControllerAnimated:YES completion:nil]; }
- (void)nextTapped {
    if (self.files.count > 1) { self.fileIndex++; [self openFile:self.fileIndex]; self.scroll.contentOffset = CGPointZero; }
}
- (void)jumpTapped {
    self.scroll.contentOffset = CGPointMake(0, MIN(199, (NSInteger)self.pageCount - 1) * self.rowHeight);
    [self say:[NSString stringWithFormat:@"jumped; resident %.0f MB", ResidentMB()]];
}

// Scroll at two pages a second for up to 20 s; record main-thread frame gaps and peak memory.
- (void)autoTapped {
    if (!self.pageCount || self.link) return;
    self.stamps = [NSMutableArray array];
    self.warnings = 0;
    self.startMB = ResidentMB();
    self.peakMB = self.startMB;
    self.scroll.contentOffset = CGPointZero;
    self.autoStart = CACurrentMediaTime();
    self.link = [CADisplayLink displayLinkWithTarget:self selector:@selector(autoTick:)];
    [self.link addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
}

- (void)autoTick:(CADisplayLink *)l {
    [self.stamps addObject:@(l.timestamp * 1000)];
    CFTimeInterval t = CACurrentMediaTime() - self.autoStart;
    CGFloat y = t * self.rowHeight * 2;
    CGFloat maxY = self.scroll.contentSize.height - self.scroll.bounds.size.height;
    self.peakMB = MAX(self.peakMB, ResidentMB());
    if (t > 20 || y >= maxY) {
        [self.link invalidate];
        self.link = nil;
        NSMutableArray *gaps = [NSMutableArray array];
        for (NSUInteger i = 1; i < self.stamps.count; i++) [gaps addObject:@([self.stamps[i] doubleValue] - [self.stamps[i - 1] doubleValue])];
        [gaps sortUsingSelector:@selector(compare:)];
        NSUInteger over = 0;
        for (NSNumber *g in gaps) if (g.doubleValue > 34) over++;
        [self say:[NSString stringWithFormat:@"{\"test\":\"D scroll\",\"pagesPassed\":%.0f,\"frames\":%lu,\"medianMs\":%.0f,\"p95Ms\":%.0f,\"maxMs\":%.0f,\"over34ms\":%lu,\"startMB\":%.0f,\"peakMB\":%.0f,\"memWarnings\":%ld}",
            y / self.rowHeight, (unsigned long)gaps.count, [gaps[gaps.count / 2] doubleValue], [gaps[(NSUInteger)(gaps.count * 0.95)] doubleValue],
            [gaps.lastObject doubleValue], (unsigned long)over, self.startMB, self.peakMB, (long)self.warnings]];
        return;
    }
    self.scroll.contentOffset = CGPointMake(0, y);
}
@end

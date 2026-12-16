// Throwaway spike app for design.md section 5. Not shipped, not unit tested: it exists to answer
// "does this work on the iPad 3?" for paged layout, the selection menu and re-anchoring.
#import <UIKit/UIKit.h>

@interface SpikeWebView : UIWebView
@property(nonatomic, copy) void (^onMenu)(NSString *action);
@end

@implementation SpikeWebView
- (BOOL)hasSelection {
    return [self stringByEvaluatingJavaScriptFromString:@"String(window.getSelection())"].length > 0;
}
- (BOOL)canPerformAction:(SEL)action withSender:(id)sender {
    BOOL ours = action == @selector(spikeHighlight:) || action == @selector(spikeNote:);
    BOOL can = ours ? [self hasSelection] : [super canPerformAction:action withSender:sender];
    NSLog(@"SPIKE menu %@ %@ -> %d", ours ? @"ours" : @"system", NSStringFromSelector(action), can);
    return can;
}
- (void)spikeHighlight:(id)sender { self.onMenu(@"highlight"); }
- (void)spikeNote:(id)sender { self.onMenu(@"note"); }
@end

@interface SpikePDFController : UIViewController
@property(nonatomic) BOOL suiteMode; // run the automated PDF checks, then dismiss
@end

@interface SpikeController : UIViewController <UIWebViewDelegate>
@property(nonatomic, strong) UIToolbar *bar;
@property(nonatomic, strong) SpikeWebView *web;
@property(nonatomic, strong) UILabel *status;
@property(nonatomic, strong) NSMutableArray *stamps;
@property(nonatomic, strong) CADisplayLink *link;
@property(nonatomic, strong) NSTimer *turnTimer;
@property(nonatomic) NSInteger turnIndex, turnCount;
@property(nonatomic) BOOL resumeAfterTurns;
@end

@implementation SpikeController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor whiteColor];
    self.bar = [UIToolbar new];
    UIBarButtonItem *flex = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemFlexibleSpace target:nil action:nil];
    NSArray *titles = @[ @"Scroll", @"CSS paged", @"Native paged", @"A-", @"A+", @"Turns", @"PDF", @"Run all" ];
    NSArray *actions = @[ @"scroll", @"paged", @"native", @"smaller", @"larger", @"turns", @"pdf", @"suite" ];
    NSMutableArray *items = [NSMutableArray array];
    for (NSUInteger i = 0; i < titles.count; i++) {
        UIBarButtonItem *b = [[UIBarButtonItem alloc] initWithTitle:titles[i] style:UIBarButtonItemStylePlain target:self action:NSSelectorFromString([actions[i] stringByAppendingString:@"Tapped"])];
        [items addObjectsFromArray:@[ b, flex ]];
    }
    self.bar.items = items;
    [self.view addSubview:self.bar];

    self.web = [SpikeWebView new];
    self.web.delegate = self;
    self.web.scalesPageToFit = NO;
    self.web.scrollView.bounces = NO;
    // Tiles the web view has not painted yet show whatever is behind it: make that the paper colour.
    self.web.opaque = YES;
    self.web.backgroundColor = [UIColor whiteColor];
    self.web.scrollView.backgroundColor = [UIColor whiteColor];
    // The grey bars that grew while swiping were the scroll indicators; a reader draws its own progress.
    self.web.scrollView.showsVerticalScrollIndicator = NO;
    self.web.scrollView.showsHorizontalScrollIndicator = NO;
    self.web.scrollView.directionalLockEnabled = YES;
    __weak SpikeController *weakSelf = self;
    self.web.onMenu = ^(NSString *action) {
        SpikeController *s = weakSelf;
        NSLog(@"SPIKE menu tapped: %@", action);
        if ([action isEqualToString:@"highlight"]) {
            [s js:@"Spike.highlightSelection()"];
        } else {
            NSString *sel = [s js:@"Spike.selection()"];
            [s say:[@"note on " stringByAppendingString:sel ?: @"(none)"]];
            [s js:@"Spike.highlightSelection()"];
        }
    };
    [self.view addSubview:self.web];

    self.status = [UILabel new];
    self.status.numberOfLines = 0;
    self.status.font = [UIFont fontWithName:@"Courier" size:12];
    self.status.textColor = [UIColor whiteColor];
    self.status.backgroundColor = [UIColor colorWithWhite:0.1 alpha:1];
    self.status.text = @"loading...";
    [self.view addSubview:self.status];

    [UIMenuController sharedMenuController].menuItems = @[
        [[UIMenuItem alloc] initWithTitle:@"Highlight" action:@selector(spikeHighlight:)],
        [[UIMenuItem alloc] initWithTitle:@"Note" action:@selector(spikeNote:)],
    ];
    [self probeMediaFolder];
    NSURL *url = [[NSBundle mainBundle] URLForResource:@"chapter" withExtension:@"html"];
    [self.web loadRequest:[NSURLRequest requestWithURL:url]];
}

- (void)viewDidLayoutSubviews {
    CGRect b = self.view.bounds;
    CGFloat top = 20, statusH = 120;
    self.bar.frame = CGRectMake(0, top, b.size.width, 44);
    self.web.frame = CGRectMake(0, top + 44, b.size.width, b.size.height - top - 44 - statusH);
    self.status.frame = CGRectMake(0, b.size.height - statusH, b.size.width, statusH);
}

- (void)viewWillTransitionToSize:(CGSize)size withTransitionCoordinator:(id<UIViewControllerTransitionCoordinator>)c {
    [super viewWillTransitionToSize:size withTransitionCoordinator:c];
    [c animateAlongsideTransition:nil completion:^(id ctx) { [self js:@"Spike.rotated()"]; }];
}

// Can the sandboxed app see files that afcclient puts in the iPad's media folder? (import route)
- (void)probeMediaFolder {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSError *err = nil;
    NSArray *list = [fm contentsOfDirectoryAtPath:@"/var/mobile/Media/Downloads" error:&err];
    NSData *data = [NSData dataWithContentsOfFile:@"/var/mobile/Media/Downloads/HelloPad.ipa"];
    NSError *werr = nil;
    BOOL wrote = [@"x" writeToFile:@"/var/mobile/Media/Downloads/spike-write-test.txt" atomically:YES encoding:NSUTF8StringEncoding error:&werr];
    NSLog(@"SPIKE {\"test\":\"media folder\",\"listed\":%lu,\"listError\":\"%@\",\"readBytes\":%lu,\"wrote\":%d,\"writeError\":\"%@\"}",
          (unsigned long)list.count, err.localizedDescription ?: @"", (unsigned long)data.length, wrote, werr.localizedDescription ?: @"");
}

- (NSString *)js:(NSString *)code { return [self.web stringByEvaluatingJavaScriptFromString:code]; }
- (void)say:(NSString *)text { NSLog(@"SPIKE %@", text); self.status.text = text; }

- (void)scrollTapped {
    self.web.scrollView.scrollEnabled = YES;
    self.web.scrollView.pagingEnabled = NO;
    [self js:@"Spike.setMode('scroll')"];
}

// Native paging: step the UIScrollView page by page and record main-thread frame gaps meanwhile.
- (void)runNativeTurns:(NSInteger)pages {
    self.turnCount = MIN(30, pages - 1);
    self.turnIndex = 0;
    self.stamps = [NSMutableArray array];
    [self.web.scrollView setContentOffset:CGPointZero animated:NO];
    self.link = [CADisplayLink displayLinkWithTarget:self selector:@selector(frameTick:)];
    [self.link addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
    self.turnTimer = [NSTimer scheduledTimerWithTimeInterval:0.45 target:self selector:@selector(nativeStep) userInfo:nil repeats:YES];
}

- (void)frameTick:(CADisplayLink *)link { [self.stamps addObject:@(link.timestamp * 1000)]; }

- (void)nativeStep {
    if (self.turnIndex >= self.turnCount) {
        [self.turnTimer invalidate];
        [self.link invalidate];
        NSMutableArray *gaps = [NSMutableArray array];
        for (NSUInteger i = 1; i < self.stamps.count; i++) {
            [gaps addObject:@([self.stamps[i] doubleValue] - [self.stamps[i - 1] doubleValue])];
        }
        [gaps sortUsingSelector:@selector(compare:)];
        NSUInteger over = 0;
        for (NSNumber *g in gaps) if (g.doubleValue > 34) over++;
        [self say:[NSString stringWithFormat:@"{\"test\":\"A native turns\",\"turns\":%ld,\"frames\":%lu,\"medianMs\":%.0f,\"p95Ms\":%.0f,\"maxMs\":%.0f,\"over34ms\":%lu}",
            (long)self.turnIndex, (unsigned long)gaps.count, [gaps[gaps.count / 2] doubleValue], [gaps[(NSUInteger)(gaps.count * 0.95)] doubleValue], [gaps.lastObject doubleValue], (unsigned long)over]];
        if (self.resumeAfterTurns) { self.resumeAfterTurns = NO; [self js:@"Spike.suiteResume()"]; }
        return;
    }
    self.turnIndex++;
    [self.web.scrollView setContentOffset:CGPointMake(self.turnIndex * self.web.bounds.size.width, 0) animated:YES];
}

- (void)pagedTapped {
    self.web.scrollView.scrollEnabled = NO;
    self.web.scrollView.pagingEnabled = NO;
    [self js:@"Spike.setMode('paged')"];
}

- (void)nativeTapped {
    self.web.scrollView.scrollEnabled = YES;
    self.web.scrollView.pagingEnabled = YES;
    [self js:@"Spike.setMode('native')"];
}

- (void)suiteTapped {
    [UIApplication sharedApplication].idleTimerDisabled = YES; // keep the iPad awake for the whole run
    [self say:@"suite running - do not touch the iPad"];
    [self js:@"Spike.runSuite()"];
}
- (void)resumeSuiteAfter:(double)seconds {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(seconds * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [self js:@"Spike.suiteResume()"]; });
}
// Commands from the automated suite in spike.js: do the native part, then tell the script to go on.
- (void)runSuiteCommand:(NSDictionary *)d {
    NSString *name = d[@"name"];
    if ([name isEqualToString:@"mode"]) {
        NSString *m = d[@"mode"];
        if ([m isEqualToString:@"scroll"]) [self scrollTapped]; else if ([m isEqualToString:@"paged"]) [self pagedTapped]; else [self nativeTapped];
        [self resumeSuiteAfter:0.8];
    } else if ([name isEqualToString:@"rotate"]) {
        UIInterfaceOrientation o = [d[@"to"] isEqualToString:@"landscape"] ? UIInterfaceOrientationLandscapeLeft : UIInterfaceOrientationPortrait;
        [[UIDevice currentDevice] setValue:@(o) forKey:@"orientation"];
        [UIViewController attemptRotationToDeviceOrientation];
        [self resumeSuiteAfter:1.5];
    } else if ([name isEqualToString:@"nativeTurns"]) {
        self.resumeAfterTurns = YES;
        [self runNativeTurns:[d[@"pages"] integerValue]];
    } else if ([name isEqualToString:@"pdfSuite"]) {
        SpikePDFController *pdf = [SpikePDFController new];
        pdf.suiteMode = YES;
        [self presentViewController:pdf animated:NO completion:nil];
    }
}

- (void)pdfTapped { [self presentViewController:[SpikePDFController new] animated:YES completion:nil]; }
- (void)smallerTapped { [self js:@"Spike.setFont(-2)"]; }
- (void)largerTapped { [self js:@"Spike.setFont(2)"]; }
- (void)turnsTapped { [self js:@"Spike.turnTest()"]; }

- (BOOL)webView:(UIWebView *)w shouldStartLoadWithRequest:(NSURLRequest *)r navigationType:(UIWebViewNavigationType)t {
    if ([r.URL.scheme isEqualToString:@"spike"]) {
        if ([r.URL.host isEqualToString:@"cmd"]) {
            NSString *json = [r.URL.query stringByRemovingPercentEncoding];
            [self runSuiteCommand:[NSJSONSerialization JSONObjectWithData:[json dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil]];
            return NO;
        }
        if ([r.URL.host isEqualToString:@"probe"]) {
            NSString *json = [r.URL.query stringByRemovingPercentEncoding];
            NSDictionary *d = [NSJSONSerialization JSONObjectWithData:[json dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil];
            if ([d[@"cleared"] boolValue]) {
                [[UIMenuController sharedMenuController] setMenuVisible:NO animated:NO];
                [self.web resignFirstResponder];
            }
            // Does the scroll view's size and offset settle on the page the script asked for?
            for (NSNumber *delay in @[ @0.05, @0.3, @0.8 ]) {
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay.doubleValue * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    CGFloat w = self.web.bounds.size.width;
                    NSLog(@"SPIKE {\"test\":\"probe +%@s\",\"wantPage\":%@,\"pages\":%@,\"scrollViewPages\":%.2f,\"scrollViewPage\":%.2f}",
                          delay, d[@"wantPage"], d[@"pages"], self.web.scrollView.contentSize.width / w, self.web.scrollView.contentOffset.x / w);
                });
            }
            return NO;
        }
        if ([r.URL.host isEqualToString:@"turnTo"]) {
            NSString *json = [r.URL.query stringByRemovingPercentEncoding];
            NSDictionary *d = [NSJSONSerialization JSONObjectWithData:[json dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil];
            [self.web.scrollView setContentOffset:CGPointMake([d[@"x"] doubleValue], 0) animated:YES];
            return NO;
        }
        if ([r.URL.host isEqualToString:@"nativeTurns"]) {
            NSString *json = [r.URL.query stringByRemovingPercentEncoding];
            NSDictionary *d = [NSJSONSerialization JSONObjectWithData:[json dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil];
            [self runNativeTurns:[d[@"pages"] integerValue]];
            return NO;
        }
        [self say:[r.URL.query stringByRemovingPercentEncoding] ?: @""];
        return NO;
    }
    return YES;
}
- (void)webViewDidFinishLoad:(UIWebView *)w { [self say:@"chapter loaded"]; }
@end

@interface SpikeAppDelegate : UIResponder <UIApplicationDelegate>
@property(nonatomic, strong) UIWindow *window;
@end
@implementation SpikeAppDelegate
- (BOOL)application:(UIApplication *)app didFinishLaunchingWithOptions:(NSDictionary *)opts {
    self.window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    self.window.rootViewController = [SpikeController new];
    [self.window makeKeyAndVisible];
    return YES;
}
@end

int main(int argc, char *argv[]) {
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil, NSStringFromClass([SpikeAppDelegate class]));
    }
}

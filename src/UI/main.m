#import <UIKit/UIKit.h>

// One screen: a UIWebView with sepia "paper", which is how the reader would show EPUB pages.
@interface RDAppDelegate : UIResponder <UIApplicationDelegate>
@property (nonatomic, strong) UIWindow *window;
@end

#ifdef RD_DEVICE_TESTS
#import "RDTest.h"

// Built with `make DEVICE_TESTS=1`: when /var/mobile/Media/451/run-tests exists at launch, run the
// Core tests on this device (Apple's Foundation, not the host's), log them as "RDTEST ..." lines
// and write test-results.txt.
static NSString *RunDeviceTestsIfRequested(void) {
    NSString *folder = @"/var/mobile/Media/451";
    NSString *trigger = [folder stringByAppendingPathComponent:@"run-tests"];
    if (![[NSFileManager defaultManager] fileExistsAtPath:trigger])
        return nil;
    [[NSFileManager defaultManager] removeItemAtPath:trigger error:NULL];
    int failed = 0;
    NSString *report = RDTestRunAll(&failed);
    for (NSString *line in [report componentsSeparatedByString:@"\n"])
        NSLog(@"RDTEST %@", line);
    NSString *summary =
        [NSString stringWithFormat:@"%@\nRESULT: %@\n", report, failed ? @"FAILED" : @"PASSED"];
    [summary writeToFile:[folder stringByAppendingPathComponent:@"test-results.txt"]
              atomically:YES
                encoding:NSUTF8StringEncoding
                   error:NULL];
    NSLog(@"RDTEST RESULT: %@", failed ? @"FAILED" : @"PASSED");
    return summary;
}
#endif

@implementation RDAppDelegate
- (BOOL)application:(UIApplication *)app didFinishLaunchingWithOptions:(NSDictionary *)opts {
    self.window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    UIViewController *vc = [UIViewController new];
    UIWebView *web = [[UIWebView alloc] initWithFrame:vc.view.bounds];
    web.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    NSString *html = [NSString
        stringWithFormat:
            @"<body style='background:#f4ecd8;color:#5b4636;font:24px Georgia;padding:40px'>"
            @"<h1>451</h1><p>Built on Linux with Theos for armv7.</p>"
            @"<p>Running iOS %@.</p></body>",
            [UIDevice currentDevice].systemVersion];
#ifdef RD_DEVICE_TESTS
    NSString *testReport = RunDeviceTestsIfRequested();
    if (testReport)
        html = [NSString
            stringWithFormat:@"<body style='font:14px Courier;padding:20px'><pre>%@</pre></body>",
                             testReport];
#endif
    [web loadHTMLString:html baseURL:nil];
    [vc.view addSubview:web];
    self.window.rootViewController = vc;
    [self.window makeKeyAndVisible];
    return YES;
}
@end

int main(int argc, char *argv[]) {
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil, NSStringFromClass([RDAppDelegate class]));
    }
}

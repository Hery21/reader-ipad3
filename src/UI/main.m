#import <UIKit/UIKit.h>

// One screen: a UIWebView with sepia "paper", which is how the reader would show EPUB pages.
@interface RDAppDelegate : UIResponder <UIApplicationDelegate>
@property (nonatomic, strong) UIWindow *window;
@end

@implementation RDAppDelegate
- (BOOL)application:(UIApplication *)app didFinishLaunchingWithOptions:(NSDictionary *)opts {
    self.window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    UIViewController *vc = [UIViewController new];
    UIWebView *web = [[UIWebView alloc] initWithFrame:vc.view.bounds];
    web.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    NSString *html = [NSString
        stringWithFormat:
            @"<body style='background:#f4ecd8;color:#5b4636;font:24px Georgia;padding:40px'>"
            @"<h1>Reader</h1><p>Built on Linux with Theos for armv7.</p>"
            @"<p>Running iOS %@.</p></body>",
            [UIDevice currentDevice].systemVersion];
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

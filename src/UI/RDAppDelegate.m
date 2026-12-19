#import "RDAppDelegate.h"
#import "RDInbox.h"
#import "RDLaunchLog.h"
#import "RDLibraryViewController.h"

// Books are dropped here over USB (afcclient put) and imported when the app starts or comes to the
// front.
static NSString *const kInboxPath = @"/var/mobile/Media/451/Inbox";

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

- (UIViewController *)messageControllerWithText:(NSString *)text {
    UIViewController *controller = [UIViewController new];
    UITextView *view = [[UITextView alloc] initWithFrame:controller.view.bounds];
    view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    view.editable = NO;
    view.font = [UIFont fontWithName:@"Courier" size:14];
    view.text = text;
    [controller.view addSubview:view];
    return controller;
}

- (BOOL)application:(UIApplication *)application
    didFinishLaunchingWithOptions:(NSDictionary *)options {
    RDLaunchLog(@"didFinishLaunching begins");
    self.window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    self.window.backgroundColor = [UIColor whiteColor];
    // shortcut: the retired web reader kept page pictures here; delete them. Remove this line in a
    // later version, once the iPad has run it.
    [[NSFileManager defaultManager]
        removeItemAtPath:[NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask,
                                                              YES)
                                 .firstObject stringByAppendingPathComponent:@"Pages"]
                   error:NULL];

#ifdef RD_DEVICE_TESTS
    NSString *testReport = RunDeviceTestsIfRequested();
    if (testReport) {
        self.window.rootViewController = [self messageControllerWithText:testReport];
        [self.window makeKeyAndVisible];
        return YES;
    }
#endif

    NSString *documents =
        NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    NSString *caches =
        NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject;
    [[NSFileManager defaultManager] createDirectoryAtPath:kInboxPath
                              withIntermediateDirectories:YES
                                               attributes:nil
                                                    error:NULL];
    self.cache = [RDBookCache cacheAtPath:[caches stringByAppendingPathComponent:@"Books"]];

    NSError *error = nil;
    self.library = [RDLibrary libraryAtPath:[documents stringByAppendingPathComponent:@"Library"]
                                      error:&error];
    if (!self.library) {
        self.window.rootViewController =
            [self messageControllerWithText:
                      [NSString stringWithFormat:@"The library could not be opened.\n\n%@",
                                                 error.localizedDescription]];
    } else {
        if (self.library.wasRecovered)
            NSLog(@"RD library.json was damaged and has been set aside as library.json.bad");
        RDLaunchLog(@"library opened");
        [self importInbox];
        RDLaunchLog(@"inbox checked");
        UINavigationController *navigation = [[UINavigationController alloc]
            initWithRootViewController:[[RDLibraryViewController alloc]
                                           initWithLibrary:self.library
                                                     cache:self.cache]];
        self.window.rootViewController = navigation;
    }
    [self.window makeKeyAndVisible];
    RDLaunchLog(@"didFinishLaunching ends");
    return YES;
}

- (NSUInteger)importInbox {
    NSUInteger added = 0;
    for (RDInboxResult *result in [RDInbox importFolderAtPath:kInboxPath
                                                  intoLibrary:self.library]) {
        NSLog(@"RD inbox %@: %@", result.fileName,
              result.book ? (result.isNew ? @"added" : @"already in the library")
                          : result.error.localizedDescription);
        if (result.book && result.isNew)
            added++;
    }
    return added;
}

/// "Open in..." from another app: iOS puts a copy in Documents/Inbox; import it and delete the
/// copy.
- (BOOL)application:(UIApplication *)app
            openURL:(NSURL *)url
            options:(NSDictionary<NSString *, id> *)options {
    if (!self.library || !url.isFileURL)
        return NO;
    NSError *error = nil;
    BOOL isNew = NO;
    RDBook *book = [self.library importBookAtPath:url.path isNew:&isNew error:&error];
    [[NSFileManager defaultManager] removeItemAtURL:url error:NULL];
    NSLog(@"RD open in %@: %@", url.lastPathComponent,
          book ? (isNew ? @"added" : @"already in the library") : error.localizedDescription);
    if (!book) {
        UIAlertController *alert =
            [UIAlertController alertControllerWithTitle:@"Could not add the book"
                                                message:error.localizedDescription
                                         preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"OK"
                                                  style:UIAlertActionStyleDefault
                                                handler:nil]];
        [self.window.rootViewController presentViewController:alert animated:YES completion:nil];
        return NO;
    }
    [[NSNotificationCenter defaultCenter] postNotificationName:@"RDLibraryChanged" object:nil];
    return YES;
}

- (void)applicationDidBecomeActive:(UIApplication *)application {
    if (!self.library)
        return;
    if ([self importInbox] > 0)
        [[NSNotificationCenter defaultCenter] postNotificationName:@"RDLibraryChanged" object:nil];
}

@end

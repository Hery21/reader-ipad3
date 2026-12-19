#import "RDAppDelegate.h"
#import "RDLaunchLog.h"
#import <UIKit/UIKit.h>

int main(int argc, char *argv[]) {
    @autoreleasepool {
        RDLaunchLog(@"main()");
        return UIApplicationMain(argc, argv, nil, NSStringFromClass([RDAppDelegate class]));
    }
}

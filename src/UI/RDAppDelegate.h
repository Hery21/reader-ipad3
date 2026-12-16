#import "RDBookCache.h"
#import "RDLibrary.h"
#import <UIKit/UIKit.h>

@interface RDAppDelegate : UIResponder <UIApplicationDelegate>
@property (nonatomic, strong) UIWindow *window;
@property (nonatomic, strong) RDLibrary *library;
@property (nonatomic, strong) RDBookCache *cache;
/// Imports whatever is waiting in the inbox folder; returns how many books were added.
- (NSUInteger)importInbox;
@end

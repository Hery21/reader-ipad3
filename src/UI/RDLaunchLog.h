#import <Foundation/Foundation.h>

/// Logs `what` with the milliseconds since this process started, to see where launch time goes
/// ("RD launch: ..." in the device log).
void RDLaunchLog(NSString *what);

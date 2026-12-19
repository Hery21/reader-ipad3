#import "RDLaunchLog.h"
#include <sys/sysctl.h>
#include <sys/time.h>
#include <unistd.h>

void RDLaunchLog(NSString *what) {
    struct kinfo_proc info;
    size_t size = sizeof info;
    int mib[4] = {CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()};
    double ms = -1;
    if (sysctl(mib, 4, &info, &size, NULL, 0) == 0) {
        struct timeval now;
        gettimeofday(&now, NULL);
        struct timeval start = info.kp_proc.p_un.__p_starttime;
        ms = (now.tv_sec - start.tv_sec) * 1000.0 + (now.tv_usec - start.tv_usec) / 1000.0;
    }
    NSLog(@"RD launch: %@ at %.0f ms", what, ms);
}

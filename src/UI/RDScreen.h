#import <UIKit/UIKit.h>

/// The one codebase serves the iPad 3 and a phone.

/// A phone-sized screen: tighter margins and smaller controls.
static inline BOOL RDCompact(void) {
    CGSize size = [UIScreen mainScreen].bounds.size;
    return MIN(size.width, size.height) < 600;
}

/// The status bar, notch and home-bar insets. The iPad build's SDK (9.3) has no safe area: there it
/// is the 20 pt status bar, whether or not the bar is showing at the moment.
static inline UIEdgeInsets RDSafeInsets(void) {
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 110000
    return [UIApplication sharedApplication].keyWindow.safeAreaInsets;
#else
    return UIEdgeInsetsMake(20, 0, 0, 0);
#endif
}

/// Status bar lettering for a page that is dark or light. (3 is "dark content", which the iPad's
/// SDK does not name; a newer iOS's "default" would follow the system's theme, not ours.)
static inline UIStatusBarStyle RDStatusStyle(BOOL darkPage) {
    if (darkPage)
        return UIStatusBarStyleLightContent;
    return RDCompact() ? (UIStatusBarStyle)3 : UIStatusBarStyleDefault;
}

static inline BOOL RDDarkRGB(NSUInteger rgb) {
    return 299 * (rgb >> 16 & 0xFF) + 587 * (rgb >> 8 & 0xFF) + 114 * (rgb & 0xFF) < 128000;
}

/// Stops a newer iOS adding the safe area to a scroll view whose offsets we work out ourselves.
static inline void RDNoAutomaticInsets(UIScrollView *scroll) {
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 110000
    scroll.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
#endif
}

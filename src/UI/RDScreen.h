#import <UIKit/UIKit.h>

/// The one codebase serves the iPad 3 and a phone. Both of these are NO/zero on the iPad.

/// A phone-sized screen: tighter margins and smaller controls.
static inline BOOL RDCompact(void) {
    CGSize size = [UIScreen mainScreen].bounds.size;
    return MIN(size.width, size.height) < 600;
}

/// The notch and home-bar insets. The iPad build's SDK (9.3) does not have them.
static inline UIEdgeInsets RDSafeInsets(void) {
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 110000
    return [UIApplication sharedApplication].keyWindow.safeAreaInsets;
#else
    return UIEdgeInsetsZero;
#endif
}

/// Stops a newer iOS adding the safe area to a scroll view whose offsets we work out ourselves.
static inline void RDNoAutomaticInsets(UIScrollView *scroll) {
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 110000
    scroll.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
#endif
}

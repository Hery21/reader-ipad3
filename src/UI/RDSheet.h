#import "RDReaderSettings.h"
#import <UIKit/UIKit.h>

/// A navigation controller for a sheet over the reader (Contents, Notes) dressed in the reading
/// theme: paper for the bar and the page of rows, a serif title in the ink, the accent for Done.
/// Shown as a form sheet. Use it as the root's `navigationController`.
UINavigationController *RDThemedSheet(UIViewController *root, RDReaderTheme *theme);

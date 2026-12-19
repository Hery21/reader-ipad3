#import "RDSheet.h"
#import "RDLibraryTheme.h"

UINavigationController *RDThemedSheet(UIViewController *root, RDReaderTheme *theme) {
    UIColor *paper = [RDLibraryTheme colorFromHex:theme.paperRGB];
    UIColor *ink = [RDLibraryTheme colorFromHex:theme.inkRGB];
    UINavigationController *navigation =
        [[UINavigationController alloc] initWithRootViewController:root];
    navigation.modalPresentationStyle = UIModalPresentationFormSheet;
    navigation.preferredContentSize = CGSizeMake(560, 620);
    UINavigationBar *bar = navigation.navigationBar;
    bar.translucent = NO;
    bar.barTintColor = paper;
    bar.tintColor = [RDLibraryTheme colorFromHex:theme.accentRGB];
    bar.titleTextAttributes = @{
        NSFontAttributeName : [UIFont fontWithName:@"Georgia-Bold" size:20],
        NSForegroundColorAttributeName : ink
    };
    bar.shadowImage = [[UIImage alloc] init]; // no line: the rows have their own
    [bar setBackgroundImage:nil forBarMetrics:UIBarMetricsDefault];
    return navigation;
}

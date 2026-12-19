#import "RDLibrary.h"
#import "RDLibraryTheme.h"
#import <UIKit/UIKit.h>

/// One book in the library's list view: a small cover, title, author, progress and when it was
/// read.
@interface RDBookRowCell : UICollectionViewCell
@property (nonatomic, readonly) UIImageView *coverView;
@property (nonatomic, copy) NSString *bookIdentifier;
+ (CGFloat)rowHeight;
- (void)configureWithBook:(RDBook *)book
                    theme:(RDLibraryTheme *)theme
                 lastRead:(NSString *)lastRead;
@end

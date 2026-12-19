#import "RDLibrary.h"
#import "RDLibraryTheme.h"
#import <UIKit/UIKit.h>

/// One book in the library grid: its cover, title and how far it has been read.
@interface RDBookCell : UICollectionViewCell
@property (nonatomic, readonly) UIImageView *coverView;
/// The book the cell shows, so a cover that finishes loading late can tell it still belongs here.
@property (nonatomic, copy) NSString *bookIdentifier;
/// Cell height for a cover `width` points wide.
+ (CGFloat)heightForWidth:(CGFloat)width;
- (void)configureWithBook:(RDBook *)book theme:(RDLibraryTheme *)theme;
@end

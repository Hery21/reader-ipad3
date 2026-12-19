#import <UIKit/UIKit.h>

/// One book in the library grid: its cover, title and how far it has been read.
@interface RDBookCell : UICollectionViewCell
@property (nonatomic, readonly) UIImageView *coverView;
@property (nonatomic, readonly) UILabel *titleLabel;
@property (nonatomic, readonly) UILabel *progressLabel;
/// The book the cell shows, so a cover that finishes loading late can tell it still belongs here.
@property (nonatomic, copy) NSString *bookIdentifier;
@end

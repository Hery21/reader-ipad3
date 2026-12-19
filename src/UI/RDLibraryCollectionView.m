#import "RDLibraryCollectionView.h"

@implementation RDLibraryCollectionView

- (instancetype)initWithFrame:(CGRect)frame collectionViewLayout:(UICollectionViewLayout *)layout {
    if ((self = [super initWithFrame:frame collectionViewLayout:layout]))
        self.delaysContentTouches = NO;
    return self;
}

- (BOOL)touchesShouldCancelInContentView:(UIView *)view {
    return YES;
}

- (BOOL)refusesAutomaticMove {
    return self.holdOffset && !self.dragging && !self.decelerating;
}

- (void)scrollRectToVisible:(CGRect)rect animated:(BOOL)animated {
    if (![self refusesAutomaticMove])
        [super scrollRectToVisible:rect animated:animated];
}

- (void)setContentOffset:(CGPoint)offset {
    if (![self refusesAutomaticMove])
        [super setContentOffset:offset];
}

- (void)setContentOffset:(CGPoint)offset animated:(BOOL)animated {
    if (![self refusesAutomaticMove])
        [super setContentOffset:offset animated:animated];
}

- (void)moveContentTo:(CGPoint)offset {
    [super setContentOffset:offset];
}

@end

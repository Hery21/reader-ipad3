#import "RDPDFPagesViewController.h"
#import "RDPDFRender.h"

static const CGFloat kThumbWidth = 120, kThumbHeight = 160;

@interface RDPDFPagesViewController ()
@property (nonatomic) CGPDFDocumentRef document;
@property (nonatomic, strong) dispatch_queue_t queue;
@property (nonatomic) NSUInteger currentPage;
@property (nonatomic, copy) NSIndexSet *bookmarked;
@property (nonatomic, copy) void (^onSelect)(NSUInteger);
@property (nonatomic, strong) NSCache *thumbnails; // page -> UIImage
@property (nonatomic, strong) NSMutableSet *requested;
@end

@implementation RDPDFPagesViewController

- (instancetype)initWithDocument:(CGPDFDocumentRef)document
                           queue:(dispatch_queue_t)queue
                     currentPage:(NSUInteger)currentPage
                      bookmarked:(NSIndexSet *)bookmarked
                        onSelect:(void (^)(NSUInteger))onSelect {
    UICollectionViewFlowLayout *layout = [[UICollectionViewFlowLayout alloc] init];
    layout.itemSize = CGSizeMake(kThumbWidth, kThumbHeight + 22);
    layout.sectionInset = UIEdgeInsetsMake(20, 20, 20, 20);
    layout.minimumInteritemSpacing = 16;
    layout.minimumLineSpacing = 20;
    if ((self = [super initWithCollectionViewLayout:layout])) {
        _document = CGPDFDocumentRetain(document);
        _queue = queue;
        _currentPage = currentPage;
        _bookmarked = [bookmarked copy];
        _onSelect = [onSelect copy];
        _thumbnails = [[NSCache alloc] init];
        _requested = [NSMutableSet set];
        self.title = @"Pages";
    }
    return self;
}

- (void)dealloc {
    CGPDFDocumentRelease(_document);
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.collectionView.backgroundColor = [UIColor colorWithWhite:0.92 alpha:1];
    [self.collectionView registerClass:[UICollectionViewCell class]
            forCellWithReuseIdentifier:@"page"];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.navigationController setNavigationBarHidden:NO animated:animated];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if (self.currentPage < (NSUInteger)[self collectionView:self.collectionView
                                     numberOfItemsInSection:0])
        [self.collectionView
            scrollToItemAtIndexPath:[NSIndexPath indexPathForItem:self.currentPage inSection:0]
                   atScrollPosition:UICollectionViewScrollPositionCenteredVertically
                           animated:NO];
}

- (NSInteger)collectionView:(UICollectionView *)collectionView
     numberOfItemsInSection:(NSInteger)section {
    return (NSInteger)CGPDFDocumentGetNumberOfPages(self.document);
}

- (BOOL)isShowingPage:(NSUInteger)page {
    for (NSIndexPath *path in self.collectionView.indexPathsForVisibleItems)
        if ((NSUInteger)path.item == page)
            return YES;
    return NO;
}

/// Draws a thumbnail in the background, unless the page has scrolled away by the time it is due.
- (void)requestThumbnail:(NSUInteger)page {
    if ([self.requested containsObject:@(page)])
        return;
    [self.requested addObject:@(page)];
    CGPDFDocumentRef document = CGPDFDocumentRetain(self.document);
    __weak typeof(self) weakSelf = self;
    dispatch_async(self.queue, ^{
        __block BOOL wanted = NO;
        dispatch_sync(dispatch_get_main_queue(), ^{
            wanted = [weakSelf isShowingPage:page];
            if (!wanted)
                [weakSelf.requested removeObject:@(page)];
        });
        UIImage *thumbnail = nil;
        if (wanted) {
            CGPDFPageRef pdfPage = CGPDFDocumentGetPage(document, page + 1);
            CGSize size = RDPDFPageSize(pdfPage);
            CGFloat scale =
                MIN(kThumbWidth / MAX(size.width, 1), kThumbHeight / MAX(size.height, 1));
            thumbnail = RDRenderPDFPage(
                pdfPage, CGSizeMake(floor(size.width * scale), floor(size.height * scale)), 0);
        }
        CGPDFDocumentRelease(document);
        if (!thumbnail)
            return;
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf.thumbnails setObject:thumbnail forKey:@(page)];
            [weakSelf.requested removeObject:@(page)];
            if ([weakSelf isShowingPage:page])
                [weakSelf.collectionView
                    reloadItemsAtIndexPaths:@[ [NSIndexPath indexPathForItem:page inSection:0] ]];
        });
    });
}

- (UICollectionViewCell *)collectionView:(UICollectionView *)collectionView
                  cellForItemAtIndexPath:(NSIndexPath *)indexPath {
    UICollectionViewCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"page"
                                                                           forIndexPath:indexPath];
    [cell.contentView.subviews makeObjectsPerformSelector:@selector(removeFromSuperview)];
    NSUInteger page = indexPath.item;
    UIImageView *thumb =
        [[UIImageView alloc] initWithFrame:CGRectMake(0, 0, kThumbWidth, kThumbHeight)];
    thumb.contentMode = UIViewContentModeScaleAspectFit;
    thumb.image = [self.thumbnails objectForKey:@(page)];
    if (!thumb.image) {
        thumb.backgroundColor = [UIColor whiteColor];
        [self requestThumbnail:page];
    }
    if (page == self.currentPage) {
        thumb.layer.borderColor = [UIColor colorWithRed:0.2 green:0.45 blue:0.9 alpha:1].CGColor;
        thumb.layer.borderWidth = 3;
    }
    [cell.contentView addSubview:thumb];
    UILabel *number =
        [[UILabel alloc] initWithFrame:CGRectMake(0, kThumbHeight + 2, kThumbWidth, 18)];
    number.text = [NSString stringWithFormat:@"%lu", (unsigned long)page + 1];
    number.font = [UIFont systemFontOfSize:12];
    number.textAlignment = NSTextAlignmentCenter;
    if ([self.bookmarked containsIndex:page]) {
        number.text = [number.text stringByAppendingString:@"  ■"];
        number.textColor = [UIColor colorWithRed:0.85 green:0.25 blue:0.25 alpha:1];
    }
    [cell.contentView addSubview:number];
    return cell;
}

- (void)collectionView:(UICollectionView *)collectionView
    didSelectItemAtIndexPath:(NSIndexPath *)indexPath {
    self.onSelect(indexPath.item);
}

@end

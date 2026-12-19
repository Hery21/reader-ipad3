#import "RDLibraryViewController.h"
#import "RDBookCell.h"
#import "RDNativeReaderViewController.h"
#import "RDPDFReaderViewController.h"

static NSString *const kSortKey = @"RDLibrarySort";
static const CGFloat kCoverWidth = 150;

@interface RDLibraryViewController () <UIGestureRecognizerDelegate>
@property (nonatomic, strong) RDLibrary *library;
@property (nonatomic, strong) RDBookCache *cache;
@property (nonatomic, copy) NSArray<RDBook *> *books;
@property (nonatomic, strong) UISegmentedControl *sortControl;
@property (nonatomic, strong) NSCache *covers; // book identifier -> UIImage sized for the grid
@property (nonatomic, strong) dispatch_queue_t coverQueue;
@property (nonatomic, strong) UILabel *emptyLabel;
@end

@implementation RDLibraryViewController

- (instancetype)initWithLibrary:(RDLibrary *)library cache:(RDBookCache *)cache {
    UICollectionViewFlowLayout *layout = [[UICollectionViewFlowLayout alloc] init];
    layout.itemSize = CGSizeMake(kCoverWidth, floor(kCoverWidth * 1.5) + 62);
    layout.sectionInset = UIEdgeInsetsMake(24, 24, 24, 24);
    layout.minimumInteritemSpacing = 20;
    layout.minimumLineSpacing = 28;
    if ((self = [super initWithCollectionViewLayout:layout])) {
        _library = library;
        _cache = cache;
        _covers = [[NSCache alloc] init];
        _coverQueue = dispatch_queue_create("dev.local.reader.covers", DISPATCH_QUEUE_SERIAL);
        self.title = @"451";
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.collectionView.backgroundColor = [UIColor whiteColor];
    self.collectionView.alwaysBounceVertical = YES;
    [self.collectionView registerClass:[RDBookCell class] forCellWithReuseIdentifier:@"book"];

    self.sortControl =
        [[UISegmentedControl alloc] initWithItems:@[ @"Recent", @"Title", @"Added" ]];
    self.sortControl.selectedSegmentIndex =
        [[NSUserDefaults standardUserDefaults] integerForKey:kSortKey];
    [self.sortControl addTarget:self
                         action:@selector(sortChanged)
               forControlEvents:UIControlEventValueChanged];
    self.navigationItem.titleView = self.sortControl;

    UILongPressGestureRecognizer *press =
        [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(handlePress:)];
    [self.collectionView addGestureRecognizer:press];

    self.emptyLabel = [[UILabel alloc] initWithFrame:CGRectInset(self.view.bounds, 40, 40)];
    self.emptyLabel.autoresizingMask =
        UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.emptyLabel.numberOfLines = 0;
    self.emptyLabel.textAlignment = NSTextAlignmentCenter;
    self.emptyLabel.textColor = [UIColor grayColor];
    self.emptyLabel.text =
        @"No books yet.\n\nOpen an .epub or .pdf in this app from another app, or "
        @"copy it to /451/Inbox on the iPad over USB (push-book.sh), then come "
        @"back here.";
    self.collectionView.backgroundView = self.emptyLabel;

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(reload)
                                                 name:@"RDLibraryChanged"
                                               object:nil];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.navigationController setNavigationBarHidden:NO animated:animated];
    [self reload];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)reload {
    self.books = [self.library booksSortedBy:(RDLibrarySort)self.sortControl.selectedSegmentIndex];
    self.emptyLabel.hidden = self.books.count > 0;
    [self.collectionView reloadData];
}

- (void)sortChanged {
    [[NSUserDefaults standardUserDefaults] setInteger:self.sortControl.selectedSegmentIndex
                                               forKey:kSortKey];
    [self reload];
}

// ---- covers ----

/// A stand-in cover for a book without one: its title on a quiet colour chosen from its id.
static UIImage *DrawnCover(RDBook *book, CGSize size) {
    static const CGFloat palette[][3] = {{0.45, 0.52, 0.60},
                                         {0.55, 0.45, 0.40},
                                         {0.40, 0.52, 0.45},
                                         {0.52, 0.42, 0.55},
                                         {0.60, 0.55, 0.40}};
    const CGFloat *c = palette[book.identifier.hash % 5];
    UIGraphicsBeginImageContextWithOptions(size, YES, 0);
    [[UIColor colorWithRed:c[0] green:c[1] blue:c[2] alpha:1] setFill];
    UIRectFill(CGRectMake(0, 0, size.width, size.height));
    NSMutableParagraphStyle *centred = [[NSMutableParagraphStyle alloc] init];
    centred.alignment = NSTextAlignmentCenter;
    NSString *text = book.author.length
                         ? [NSString stringWithFormat:@"%@\n\n%@", book.title, book.author]
                         : book.title;
    [text drawInRect:CGRectInset(CGRectMake(0, 0, size.width, size.height), 12, 24)
        withAttributes:@{
            NSFontAttributeName : [UIFont fontWithName:@"Georgia" size:16],
            NSForegroundColorAttributeName : [UIColor whiteColor],
            NSParagraphStyleAttributeName : centred
        }];
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

/// A PDF's cover: its first page, drawn about `size` points big. Nil if it cannot be read.
static UIImage *FirstPageOfPDF(NSString *path, CGSize size) {
    if (!path)
        return nil;
    CGPDFDocumentRef document =
        CGPDFDocumentCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:path]);
    CGPDFPageRef page =
        document && CGPDFDocumentIsUnlocked(document) ? CGPDFDocumentGetPage(document, 1) : NULL;
    UIImage *image = nil;
    if (page) {
        CGRect box = CGPDFPageGetBoxRect(page, kCGPDFCropBox);
        UIGraphicsBeginImageContextWithOptions(size, YES, 0);
        CGContextRef context = UIGraphicsGetCurrentContext();
        CGContextSetFillColorWithColor(context, [UIColor whiteColor].CGColor);
        CGContextFillRect(context, CGRectMake(0, 0, size.width, size.height));
        CGContextTranslateCTM(context, 0, size.height);
        CGContextScaleCTM(context, 1, -1);
        // Fills the cover's width; the page is shrunk (never grown) by the drawing transform.
        CGFloat scale = size.width / MAX(box.size.width, 1);
        CGContextScaleCTM(context, scale, scale);
        CGContextConcatCTM(context,
                           CGPDFPageGetDrawingTransform(
                               page, kCGPDFCropBox,
                               CGRectMake(0, 0, box.size.width, size.height / scale), 0, true));
        CGContextDrawPDFPage(context, page);
        image = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
    }
    CGPDFDocumentRelease(document);
    return image;
}

/// Reads and shrinks a cover off the main thread, so scrolling stays smooth.
- (void)loadCoverForBook:(RDBook *)book intoCell:(RDBookCell *)cell {
    UIImage *cached = [self.covers objectForKey:book.identifier];
    if (cached) {
        cell.coverView.image = cached;
        return;
    }
    NSString *path = [self.library coverPathForBook:book];
    NSString *pdfPath = book.format == RDBookFormatPDF ? [self.library filePathForBook:book] : nil;
    CGSize size = cell.coverView.bounds.size;
    __weak typeof(self) weakSelf = self;
    dispatch_async(self.coverQueue, ^{
        UIImage *image = path ? [UIImage imageWithContentsOfFile:path] : nil;
        if (!image && pdfPath)
            image = FirstPageOfPDF(pdfPath, size);
        UIImage *cover = nil;
        if (image) {
            UIGraphicsBeginImageContextWithOptions(size, YES, 0);
            CGFloat scale = MAX(size.width / image.size.width, size.height / image.size.height);
            CGSize drawn = CGSizeMake(image.size.width * scale, image.size.height * scale);
            [image
                drawInRect:CGRectMake((size.width - drawn.width) / 2,
                                      (size.height - drawn.height) / 2, drawn.width, drawn.height)];
            cover = UIGraphicsGetImageFromCurrentImageContext();
            UIGraphicsEndImageContext();
        } else {
            cover = DrawnCover(book, size);
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf.covers setObject:cover forKey:book.identifier];
            if ([cell.bookIdentifier isEqualToString:book.identifier])
                cell.coverView.image = cover;
        });
    });
}

// ---- the grid ----

- (NSInteger)collectionView:(UICollectionView *)collectionView
     numberOfItemsInSection:(NSInteger)section {
    return self.books.count;
}

- (UICollectionViewCell *)collectionView:(UICollectionView *)collectionView
                  cellForItemAtIndexPath:(NSIndexPath *)indexPath {
    RDBookCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"book"
                                                                 forIndexPath:indexPath];
    RDBook *book = self.books[indexPath.item];
    cell.bookIdentifier = book.identifier;
    cell.titleLabel.text = book.title;
    NSString *progress =
        book.progress > 0 ? [NSString stringWithFormat:@"%.0f%%", book.progress * 100] : @"New";
    cell.progressLabel.text =
        book.format == RDBookFormatPDF ? [progress stringByAppendingString:@" · PDF"] : progress;
    [self loadCoverForBook:book intoCell:cell];
    return cell;
}

- (void)collectionView:(UICollectionView *)collectionView
    didSelectItemAtIndexPath:(NSIndexPath *)indexPath {
    RDBook *book = self.books[indexPath.item];
    if (book.format == RDBookFormatPDF) {
        [self.navigationController
            pushViewController:[[RDPDFReaderViewController alloc] initWithLibrary:self.library
                                                                             book:book]
                      animated:YES];
        return;
    }
    [self.navigationController
        pushViewController:[[RDNativeReaderViewController alloc] initWithLibrary:self.library
                                                                            book:book
                                                                           cache:self.cache]
                  animated:YES];
}

// ---- deleting ----

- (void)handlePress:(UILongPressGestureRecognizer *)press {
    if (press.state != UIGestureRecognizerStateBegan)
        return;
    NSIndexPath *indexPath =
        [self.collectionView indexPathForItemAtPoint:[press locationInView:self.collectionView]];
    if (!indexPath)
        return;
    RDBook *book = self.books[indexPath.item];
    UIAlertController *sheet =
        [UIAlertController alertControllerWithTitle:book.title
                                            message:nil
                                     preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    [sheet addAction:[UIAlertAction actionWithTitle:@"Delete Book, Keep Notes"
                                              style:UIAlertActionStyleDestructive
                                            handler:^(UIAlertAction *action) {
                                                [weakSelf deleteBook:book annotations:NO];
                                            }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Delete Book and Its Notes"
                                              style:UIAlertActionStyleDestructive
                                            handler:^(UIAlertAction *action) {
                                                [weakSelf deleteBook:book annotations:YES];
                                            }]];
    UICollectionViewCell *cell = [self.collectionView cellForItemAtIndexPath:indexPath];
    sheet.popoverPresentationController.sourceView = cell;
    sheet.popoverPresentationController.sourceRect = cell.bounds;
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)deleteBook:(RDBook *)book annotations:(BOOL)annotations {
    NSError *error = nil;
    if (![self.library deleteBook:book deletingAnnotations:annotations error:&error]) {
        UIAlertController *alert =
            [UIAlertController alertControllerWithTitle:@"Could not delete the book"
                                                message:error.localizedDescription
                                         preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"OK"
                                                  style:UIAlertActionStyleDefault
                                                handler:nil]];
        [self presentViewController:alert animated:YES completion:nil];
        return;
    }
    [self.cache removeCacheForIdentifier:book.identifier];
    [self.covers removeObjectForKey:book.identifier];
    [self reload];
}

@end

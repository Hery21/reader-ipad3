#import "RDBookRowCell.h"
#import "RDLibraryIcons.h"
#import "RDLibraryQuery.h"

static const CGFloat kThumbWidth = 48, kThumbHeight = 72, kBarWidth = 200;

@interface RDBookRowCell ()
@property (nonatomic, strong) UIImageView *cornerMask;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *authorLabel;
@property (nonatomic, strong) UILabel *percentLabel;
@property (nonatomic, strong) UILabel *placeLabel;
@property (nonatomic, strong) UILabel *lastReadLabel;
@property (nonatomic, strong) UIView *barTrack;
@property (nonatomic, strong) UIView *barFill;
@property (nonatomic, strong) UIView *divider;
@property (nonatomic) double progress;
@end

@implementation RDBookRowCell

+ (CGFloat)rowHeight {
    return 88;
}

static UILabel *Label(UIView *parent, UIFont *font, NSTextAlignment alignment) {
    UILabel *label = [[UILabel alloc] init];
    label.font = font;
    label.textAlignment = alignment;
    [parent addSubview:label];
    return label;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        UIView *content = self.contentView;
        _coverView = [[UIImageView alloc] init];
        _coverView.layer.borderWidth = 0.5;
        _coverView.layer.cornerRadius = 4;
        [content addSubview:_coverView];
        _cornerMask = [[UIImageView alloc] initWithImage:[RDLibraryIcons cornerMaskWithRadius:4]];
        [_coverView addSubview:_cornerMask];
        _titleLabel = Label(content, [UIFont fontWithName:@"Georgia" size:18], NSTextAlignmentLeft);
        _authorLabel = Label(content, [UIFont systemFontOfSize:14], NSTextAlignmentLeft);
        _percentLabel = Label(content, [UIFont systemFontOfSize:12], NSTextAlignmentLeft);
        _placeLabel = Label(content, [UIFont systemFontOfSize:13], NSTextAlignmentRight);
        _lastReadLabel = Label(content, [UIFont systemFontOfSize:13], NSTextAlignmentRight);
        _barTrack = [[UIView alloc] init];
        _barTrack.layer.cornerRadius = 2;
        [content addSubview:_barTrack];
        _barFill = [[UIView alloc] init];
        _barFill.layer.cornerRadius = 2;
        [_barTrack addSubview:_barFill];
        _divider = [[UIView alloc] init];
        [content addSubview:_divider];
    }
    return self;
}

- (void)prepareForReuse {
    [super prepareForReuse];
    self.coverView.image = nil;
    self.bookIdentifier = nil;
}

- (void)configureWithBook:(RDBook *)book
                    theme:(RDLibraryTheme *)theme
                 lastRead:(NSString *)lastRead {
    self.bookIdentifier = book.identifier;
    self.coverView.layer.borderColor = theme.border.CGColor;
    self.cornerMask.tintColor = theme.background;
    self.titleLabel.text = book.title;
    self.titleLabel.textColor = theme.text;
    self.authorLabel.text = book.author;
    self.authorLabel.textColor = theme.secondary;
    self.placeLabel.text = book.place;
    self.placeLabel.textColor = theme.secondary;
    self.lastReadLabel.text = lastRead;
    self.lastReadLabel.textColor = theme.secondary;
    self.barTrack.backgroundColor = theme.border;
    self.barFill.backgroundColor = theme.accent;
    self.divider.backgroundColor = theme.border;
    self.percentLabel.textColor = theme.secondary;
    RDBookStatus status = [RDLibraryQuery statusOfBook:book];
    NSString *percent = status == RDBookStatusNew
                            ? @"New"
                            : (status == RDBookStatusFinished
                                   ? @"Finished"
                                   : [NSString stringWithFormat:@"%.0f%%", book.progress * 100]);
    self.percentLabel.text =
        book.format == RDBookFormatPDF ? [percent stringByAppendingString:@" · PDF"] : percent;
    self.progress = book.progress;
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = self.contentView.bounds.size.width,
            height = self.contentView.bounds.size.height;
    CGFloat textX = kThumbWidth + 16, rightWidth = 170;
    self.coverView.frame = CGRectMake(0, (height - kThumbHeight) / 2, kThumbWidth, kThumbHeight);
    self.cornerMask.frame = self.coverView.bounds;
    CGFloat textWidth = width - textX - rightWidth - 16;
    self.titleLabel.frame = CGRectMake(textX, 12, textWidth, 24);
    self.authorLabel.frame = CGRectMake(textX, 37, textWidth, 18);
    self.barTrack.frame = CGRectMake(textX, 66, kBarWidth, 4);
    self.barFill.frame = CGRectMake(0, 0, kBarWidth * MAX(0, MIN(1, self.progress)), 4);
    self.percentLabel.frame = CGRectMake(textX + kBarWidth + 10, 59, 110, 16);
    self.placeLabel.frame = CGRectMake(width - rightWidth, 26, rightWidth, 18);
    self.lastReadLabel.frame = CGRectMake(width - rightWidth, 46, rightWidth, 18);
    self.divider.frame = CGRectMake(textX, height - 0.5, width - textX, 0.5);
}

@end

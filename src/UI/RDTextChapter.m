#import "RDTextChapter.h"

static UIColor *ColorFromHex(NSString *hex) {
    unsigned value = 0;
    [[NSScanner scannerWithString:[hex substringFromIndex:1]] scanHexInt:&value];
    return [UIColor colorWithRed:((value >> 16) & 0xFF) / 255.0
                           green:((value >> 8) & 0xFF) / 255.0
                            blue:(value & 0xFF) / 255.0
                           alpha:1];
}

static CGFloat HeadingScale(NSUInteger level) {
    static const CGFloat scales[] = {1, 1.5, 1.3, 1.15, 1.05, 1, 0.9};
    return scales[MIN(level, (NSUInteger)6)];
}

@interface RDTextChapter ()
@property (nonatomic, strong) NSTextStorage *storage;
@property (nonatomic, strong) NSMutableArray<NSTextContainer *> *containers;
@property (nonatomic, strong) NSMutableDictionary *fonts; // "traits size" -> UIFont
@property (nonatomic, copy) NSString *family;
@end

@implementation RDTextChapter

- (instancetype)initWithFlow:(RDTextFlow *)flow
                    settings:(RDReaderSettings *)settings
                    textSize:(CGSize)textSize
                 chapterPath:(NSString *)chapterPath {
    if ((self = [super init])) {
        _flow = flow;
        _textSize = textSize;
        _backgroundColor = ColorFromHex(settings.theme.background);
        // shortcut: "Original" has no book CSS to follow (see RDTextFlow), so it means Georgia.
        _family = settings.fontIndex == 0 ? @"Georgia" : settings.font.name;
        _fonts = [NSMutableDictionary dictionary];
        _storage = [[NSTextStorage alloc]
            initWithAttributedString:[self attributedStringWithSettings:settings
                                                            chapterPath:chapterPath]];
        _layoutManager = [[NSLayoutManager alloc] init];
        [_storage addLayoutManager:_layoutManager];
        _containers = [NSMutableArray array];
        [self paginate];
    }
    return self;
}

// ---- building the text ----

- (UIFont *)fontWithTraits:(RDTextTraits)traits size:(CGFloat)size {
    NSString *key = [NSString stringWithFormat:@"%lu %.1f", (unsigned long)traits, size];
    UIFont *font = self.fonts[key];
    if (font)
        return font;
    NSString *family = (traits & RDTextTraitMonospace) ? @"Courier" : self.family;
    UIFontDescriptor *descriptor = [UIFontDescriptor
        fontDescriptorWithFontAttributes:@{UIFontDescriptorFamilyAttribute : family}];
    UIFontDescriptorSymbolicTraits symbolic = 0;
    if (traits & RDTextTraitBold)
        symbolic |= UIFontDescriptorTraitBold;
    if (traits & RDTextTraitItalic)
        symbolic |= UIFontDescriptorTraitItalic;
    UIFontDescriptor *styled =
        symbolic ? [descriptor fontDescriptorWithSymbolicTraits:symbolic] : descriptor;
    font = [UIFont fontWithDescriptor:styled ?: descriptor size:size]
               ?: [UIFont systemFontOfSize:size];
    self.fonts[key] = font;
    return font;
}

- (NSParagraphStyle *)paragraphStyleForRun:(RDTextRun *)run
                                  fontSize:(CGFloat)size
                               lineSpacing:(CGFloat)lineSpacing {
    NSMutableParagraphStyle *style = [[NSMutableParagraphStyle alloc] init];
    style.lineHeightMultiple = run.imageSource ? 1 : lineSpacing;
    style.paragraphSpacing = size * 0.5;
    style.hyphenationFactor = 0.9;
    style.alignment = NSTextAlignmentJustified;
    style.headIndent = style.firstLineHeadIndent = run.indent * size * 1.5;
    switch (run.block) {
    case RDTextBlockHeading:
        style.alignment = NSTextAlignmentNatural;
        style.hyphenationFactor = 0;
        style.paragraphSpacingBefore = size * 0.8;
        break;
    case RDTextBlockCentered:
        style.alignment = NSTextAlignmentCenter;
        break;
    case RDTextBlockPreformatted:
        style.alignment = NSTextAlignmentNatural;
        style.hyphenationFactor = 0;
        break;
    default:
        break;
    }
    if (run.imageSource)
        style.alignment = NSTextAlignmentCenter;
    return style;
}

/// The image at `source` (relative to the chapter), scaled down once to fit a page.
- (NSTextAttachment *)attachmentForSource:(NSString *)source chapterPath:(NSString *)chapterPath {
    NSTextAttachment *attachment = [[NSTextAttachment alloc] init];
    NSURL *base = [NSURL fileURLWithPath:chapterPath];
    NSURL *url = [NSURL URLWithString:source relativeToURL:base];
    UIImage *image = url.isFileURL ? [UIImage imageWithContentsOfFile:url.path] : nil;
    if (!image || image.size.width < 1 || image.size.height < 1) {
        attachment.bounds = CGRectZero;
        return attachment;
    }
    // Never taller than most of a page, or it could never fit on one.
    CGFloat scale = MIN(1, MIN(self.textSize.width / image.size.width,
                               self.textSize.height * 0.85 / image.size.height));
    CGSize size = CGSizeMake(floor(image.size.width * scale), floor(image.size.height * scale));
    UIGraphicsBeginImageContextWithOptions(size, NO, 0);
    [image drawInRect:CGRectMake(0, 0, size.width, size.height)];
    attachment.image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    attachment.bounds = CGRectMake(0, 0, size.width, size.height);
    return attachment;
}

- (NSAttributedString *)attributedStringWithSettings:(RDReaderSettings *)settings
                                         chapterPath:(NSString *)chapterPath {
    UIColor *textColor = ColorFromHex(settings.theme.text);
    UIColor *linkColor = ColorFromHex(settings.theme.link);
    CGFloat base = settings.fontSize;
    NSString *string = self.flow.string;
    NSMutableAttributedString *text = [[NSMutableAttributedString alloc] init];
    [text beginEditing];
    for (RDTextRun *run in self.flow.runs) {
        CGFloat size = base * HeadingScale(run.headingLevel);
        RDTextTraits traits = run.traits;
        if (run.block == RDTextBlockHeading)
            traits |= RDTextTraitBold;
        if (run.block == RDTextBlockPreformatted)
            traits |= RDTextTraitMonospace;
        NSMutableDictionary *attributes = [NSMutableDictionary dictionary];
        attributes[NSParagraphStyleAttributeName] =
            [self paragraphStyleForRun:run fontSize:size lineSpacing:settings.lineSpacing];
        if (traits & (RDTextTraitSuperscript | RDTextTraitSubscript)) {
            attributes[NSBaselineOffsetAttributeName] =
                @((traits & RDTextTraitSuperscript) ? size * 0.35 : -size * 0.2);
            size *= 0.7;
        }
        if (traits & RDTextTraitMonospace)
            size *= 0.9;
        attributes[NSFontAttributeName] = [self fontWithTraits:traits size:size];
        attributes[NSForegroundColorAttributeName] = run.href ? linkColor : textColor;
        if (traits & RDTextTraitUnderline)
            attributes[NSUnderlineStyleAttributeName] = @(NSUnderlineStyleSingle);
        if (traits & RDTextTraitStrike)
            attributes[NSStrikethroughStyleAttributeName] = @(NSUnderlineStyleSingle);
        if (run.imageSource)
            attributes[NSAttachmentAttributeName] = [self attachmentForSource:run.imageSource
                                                                  chapterPath:chapterPath];
        [text appendAttributedString:[[NSAttributedString alloc]
                                         initWithString:[string substringWithRange:run.range]
                                             attributes:attributes]];
    }
    [text endEditing];
    return text;
}

// ---- pages ----

- (void)paginate {
    NSUInteger glyphs = self.layoutManager.numberOfGlyphs;
    NSUInteger laidOut = 0, stalls = 0;
    do {
        NSTextContainer *container = [[NSTextContainer alloc] initWithSize:self.textSize];
        container.lineFragmentPadding = 0;
        [self.layoutManager addTextContainer:container];
        [self.containers addObject:container];
        NSUInteger end = NSMaxRange([self.layoutManager glyphRangeForTextContainer:container]);
        // Something that can never fit (it should not happen: images are capped) must not make
        // pages forever.
        stalls = end > laidOut ? 0 : stalls + 1;
        laidOut = MAX(laidOut, end);
    } while (laidOut < glyphs && stalls < 3);
}

- (NSUInteger)pageCount {
    return self.containers.count;
}

- (NSTextContainer *)containerForPage:(NSUInteger)page {
    return self.containers[MIN(page, self.containers.count - 1)];
}

- (NSRange)characterRangeOfPage:(NSUInteger)page {
    NSRange glyphs = [self.layoutManager glyphRangeForTextContainer:[self containerForPage:page]];
    return [self.layoutManager characterRangeForGlyphRange:glyphs actualGlyphRange:NULL];
}

- (NSUInteger)pageForCharacterIndex:(NSUInteger)index {
    if (index >= self.storage.length)
        return self.containers.count - 1;
    NSUInteger glyph = [self.layoutManager glyphIndexForCharacterAtIndex:index];
    NSTextContainer *container = [self.layoutManager textContainerForGlyphAtIndex:glyph
                                                                   effectiveRange:NULL];
    NSUInteger page = container ? [self.containers indexOfObjectIdenticalTo:container] : NSNotFound;
    return page == NSNotFound ? self.containers.count - 1 : page;
}

@end

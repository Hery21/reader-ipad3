#import "RDLibrary.h"
#import "RDEPUBPackage.h"
#import "RDJSONFile.h"
#import "RDJSONValues.h"
#import "RDSHA1.h"
#import "RDZipArchive.h"
#import <string.h>

NSString *const RDLibraryErrorDomain = @"RDLibraryErrorDomain";

static const NSInteger kFormatVersion = 1;

static NSError *LibraryError(RDLibraryError code, NSString *message) {
    return [NSError errorWithDomain:RDLibraryErrorDomain
                               code:code
                           userInfo:@{NSLocalizedDescriptionKey : message}];
}

static NSTimeInterval Now(void) {
    return [[NSDate date] timeIntervalSince1970];
}

static NSString *ExtensionForFormat(RDBookFormat format) {
    return format == RDBookFormatPDF ? @"pdf" : @"epub";
}

// ---- books ----

@interface RDBook ()
- (instancetype)initWithIdentifier:(NSString *)identifier
                             title:(NSString *)title
                            author:(nullable NSString *)author
                            format:(RDBookFormat)format
                             added:(NSTimeInterval)added
                          lastRead:(NSTimeInterval)lastRead
                          progress:(double)progress;
+ (nullable RDBook *)bookFromDictionary:(NSDictionary *)form;
- (NSDictionary *)dictionaryRepresentation;
@end

@implementation RDBook

@synthesize identifier = _identifier;
@synthesize title = _title;
@synthesize author = _author;
@synthesize format = _format;
@synthesize added = _added;
@synthesize lastRead = _lastRead;
@synthesize progress = _progress;

- (instancetype)initWithIdentifier:(NSString *)identifier
                             title:(NSString *)title
                            author:(NSString *)author
                            format:(RDBookFormat)format
                             added:(NSTimeInterval)added
                          lastRead:(NSTimeInterval)lastRead
                          progress:(double)progress {
    if ((self = [super init])) {
        _identifier = [identifier copy];
        _title = [title copy];
        _author = [author copy];
        _format = format;
        _added = added;
        _lastRead = lastRead;
        _progress = progress;
    }
    return self;
}

- (NSDictionary *)dictionaryRepresentation {
    NSMutableDictionary *form = [NSMutableDictionary
        dictionaryWithObjectsAndKeys:_identifier, @"id", _title, @"title",
                                     [NSNumber numberWithInteger:_format], @"format",
                                     [NSNumber numberWithDouble:_added], @"added",
                                     [NSNumber numberWithDouble:_lastRead], @"lastRead",
                                     [NSNumber numberWithDouble:_progress], @"progress", nil];
    if (_author)
        [form setObject:_author forKey:@"author"];
    return form;
}

+ (RDBook *)bookFromDictionary:(NSDictionary *)form {
    if (![form isKindOfClass:[NSDictionary class]])
        return nil;
    NSString *identifier = RDJSONReadString(form, @"id"), *title = RDJSONReadString(form, @"title");
    NSUInteger format;
    id added = [form objectForKey:@"added"], lastRead = [form objectForKey:@"lastRead"],
       progress = [form objectForKey:@"progress"], author = [form objectForKey:@"author"];
    if (!identifier.length || !title || !RDJSONReadCount(form, @"format", &format) ||
        format > RDBookFormatPDF)
        return nil;
    if (![added isKindOfClass:[NSNumber class]] || ![lastRead isKindOfClass:[NSNumber class]] ||
        ![progress isKindOfClass:[NSNumber class]])
        return nil;
    if (author && ![author isKindOfClass:[NSString class]])
        return nil;
    double fraction = [progress doubleValue];
    if (!(fraction >= 0 && fraction <= 1))
        return nil;
    return [[RDBook alloc] initWithIdentifier:identifier
                                        title:title
                                       author:author
                                       format:(RDBookFormat)format
                                        added:[added doubleValue]
                                     lastRead:[lastRead doubleValue]
                                     progress:fraction];
}

@end

// ---- the library ----

@implementation RDLibrary

@synthesize rootPath = _rootPath;
@synthesize wasRecovered = _wasRecovered;

- (NSString *)libraryFilePath {
    return [_rootPath stringByAppendingPathComponent:@"library.json"];
}

+ (RDLibrary *)libraryAtPath:(NSString *)rootPath error:(NSError **)error {
    RDLibrary *library = [[RDLibrary alloc] init];
    library->_rootPath = [rootPath copy];
    library->_books = [[NSMutableArray alloc] init];
    RDJSONFileStatus status;
    id object = [RDJSONFile readPath:[library libraryFilePath] status:&status];
    if (status == RDJSONFileMissing)
        return library;
    NSDictionary *form = [object isKindOfClass:[NSDictionary class]] ? object : nil;
    id books = [form objectForKey:@"books"];
    if (status != RDJSONFileRead ||
        ![[form objectForKey:@"version"] isKindOfClass:[NSNumber class]] ||
        ![books isKindOfClass:[NSArray class]]) {
        if (error)
            *error = LibraryError(RDLibraryErrorIO, @"library.json is not readable");
        return nil;
    }
    for (id bookForm in books) {
        RDBook *book = [RDBook bookFromDictionary:bookForm];
        if (!book) {
            if (error)
                *error = LibraryError(RDLibraryErrorIO, @"library.json holds a malformed book");
            return nil;
        }
        [library->_books addObject:book];
    }
    return library;
}

- (NSArray *)books {
    return [_books copy];
}

- (NSDictionary *)dictionaryRepresentation {
    NSMutableArray *books = [NSMutableArray array];
    for (RDBook *book in _books)
        [books addObject:[book dictionaryRepresentation]];
    return [NSDictionary dictionaryWithObjectsAndKeys:[NSNumber numberWithInteger:kFormatVersion],
                                                      @"version", books, @"books", nil];
}

- (BOOL)save {
    return [RDJSONFile writeObject:[self dictionaryRepresentation] toPath:[self libraryFilePath]];
}

// paths

- (NSString *)filePathForBook:(RDBook *)book {
    return [[_rootPath stringByAppendingPathComponent:@"Books"]
        stringByAppendingPathComponent:[book.identifier
                                           stringByAppendingPathExtension:ExtensionForFormat(
                                                                              book.format)]];
}

- (BOOL)isFilePresentForBook:(RDBook *)book {
    return [[NSFileManager defaultManager] fileExistsAtPath:[self filePathForBook:book]];
}

- (NSString *)coverPathForBook:(RDBook *)book {
    NSString *folder = [_rootPath stringByAppendingPathComponent:@"Covers"];
    for (NSString *name in [[NSFileManager defaultManager] contentsOfDirectoryAtPath:folder
                                                                               error:NULL]) {
        if ([[name stringByDeletingPathExtension] isEqualToString:book.identifier])
            return [folder stringByAppendingPathComponent:name];
    }
    return nil;
}

- (NSString *)annotationsPathForBook:(RDBook *)book {
    return [[_rootPath stringByAppendingPathComponent:@"Annotations"]
        stringByAppendingPathComponent:[book.identifier stringByAppendingPathExtension:@"json"]];
}

// import

/// Looks only at the first kilobyte: PDFs may start with a few bytes of junk before the header.
static BOOL LooksLikeAPDF(NSString *path) {
    FILE *file = fopen(path.fileSystemRepresentation, "rb");
    if (!file)
        return NO;
    char head[1024];
    size_t count = fread(head, 1, sizeof head, file);
    fclose(file);
    return count >= 5 && memmem(head, count, "%PDF-", 5) != NULL;
}

- (RDBook *)importBookAtPath:(NSString *)path isNew:(BOOL *)isNew error:(NSError **)error {
    NSString *extension = [path.pathExtension lowercaseString];
    RDBookFormat format;
    if ([extension isEqualToString:@"epub"])
        format = RDBookFormatEPUB;
    else if ([extension isEqualToString:@"pdf"])
        format = RDBookFormatPDF;
    else {
        if (error)
            *error = LibraryError(RDLibraryErrorUnsupportedFormat,
                                  @"Only EPUB and PDF files can be added");
        return nil;
    }
    NSError *hashError = nil;
    NSString *identifier = [RDSHA1 hexDigestOfFileAtPath:path error:&hashError];
    if (!identifier) {
        if (error)
            *error = LibraryError(RDLibraryErrorIO,
                                  [NSString stringWithFormat:@"Could not read %@", path]);
        return nil;
    }
    for (RDBook *book in _books) {
        if ([book.identifier isEqualToString:identifier]) {
            if (isNew)
                *isNew = NO;
            return book;
        }
    }

    NSString *title = [[path lastPathComponent] stringByDeletingPathExtension];
    NSString *author = nil;
    NSData *cover = nil;
    NSString *coverExtension = nil;
    if (format == RDBookFormatEPUB) {
        RDZipArchive *archive = [RDZipArchive archiveAtPath:path error:NULL];
        RDEPUBPackage *package =
            archive ? [RDEPUBPackage packageWithArchive:archive error:NULL] : nil;
        if (!package) {
            if (error)
                *error = LibraryError(RDLibraryErrorInvalidBook,
                                      [NSString stringWithFormat:@"%@ is not a readable EPUB",
                                                                 [path lastPathComponent]]);
            return nil;
        }
        if (package.title)
            title = package.title;
        author = package.author;
        if (package.coverPath) {
            cover = [archive dataForEntry:package.coverPath error:NULL];
            coverExtension = [package.coverPath.pathExtension lowercaseString];
        }
    } else if (!LooksLikeAPDF(path)) {
        if (error)
            *error = LibraryError(
                RDLibraryErrorInvalidBook,
                [NSString stringWithFormat:@"%@ is not a readable PDF", [path lastPathComponent]]);
        return nil;
    }

    RDBook *book = [[RDBook alloc] initWithIdentifier:identifier
                                                title:title
                                               author:author
                                               format:format
                                                added:Now()
                                             lastRead:0
                                             progress:0];
    NSFileManager *files = [NSFileManager defaultManager];
    NSString *destination = [self filePathForBook:book];
    NSString *coverPath = cover.length && coverExtension.length
                              ? [[[_rootPath stringByAppendingPathComponent:@"Covers"]
                                    stringByAppendingPathComponent:identifier]
                                    stringByAppendingPathExtension:coverExtension]
                              : nil;
    BOOL copied = [files createDirectoryAtPath:[destination stringByDeletingLastPathComponent]
                      withIntermediateDirectories:YES
                                       attributes:nil
                                            error:NULL] &&
                  [files copyItemAtPath:path toPath:destination error:NULL];
    BOOL coverWritten =
        copied &&
        (!coverPath || ([files createDirectoryAtPath:[coverPath stringByDeletingLastPathComponent]
                            withIntermediateDirectories:YES
                                             attributes:nil
                                                  error:NULL] &&
                        [cover writeToFile:coverPath atomically:YES]));
    BOOL saved = NO;
    if (coverWritten) {
        [_books addObject:book];
        saved = [self save];
        if (!saved)
            [_books removeObject:book];
    }
    if (!saved) { // leave nothing behind
        if (copied)
            [files removeItemAtPath:destination error:NULL];
        if (coverPath)
            [files removeItemAtPath:coverPath error:NULL];
        if (error)
            *error = LibraryError(RDLibraryErrorIO, @"Could not add the book to the library");
        return nil;
    }
    if (isNew)
        *isNew = YES;
    return book;
}

@end

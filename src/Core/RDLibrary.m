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
    NSString *file = [library libraryFilePath];
    RDJSONFileStatus status;
    id object = [RDJSONFile readPath:file status:&status];
    if (status == RDJSONFileMissing)
        return library;
    if (status == RDJSONFileUnreadable) {
        if (error)
            *error = LibraryError(RDLibraryErrorIO,
                                  [NSString stringWithFormat:@"Could not read %@", file]);
        return nil;
    }
    NSDictionary *form = [object isKindOfClass:[NSDictionary class]] ? object : nil;
    id version = [form objectForKey:@"version"];
    if ([version isKindOfClass:[NSNumber class]] && [version integerValue] > kFormatVersion) {
        if (error)
            *error = LibraryError(RDLibraryErrorUnsupportedVersion,
                                  @"The library was written by a newer version of the app");
        return nil;
    }
    id books = [form objectForKey:@"books"];
    BOOL ok = status == RDJSONFileRead && [version isKindOfClass:[NSNumber class]] &&
              [books isKindOfClass:[NSArray class]];
    for (id bookForm in ok ? books : nil) {
        RDBook *book = [RDBook bookFromDictionary:bookForm];
        if (!book) {
            ok = NO;
            break;
        }
        [library->_books addObject:book];
    }
    if (!ok) {
        // Never overwrite what we could not read: set it aside first.
        if (![RDJSONFile setAsideFileAtPath:file]) {
            if (error)
                *error = LibraryError(
                    RDLibraryErrorIO,
                    [NSString
                        stringWithFormat:@"Could not set aside the unreadable file %@", file]);
            return nil;
        }
        [library->_books removeAllObjects];
        library->_wasRecovered = YES;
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

- (BOOL)save:(NSError **)error {
    if ([self save])
        return YES;
    if (error)
        *error = LibraryError(RDLibraryErrorIO, @"Could not write the library list");
    return NO;
}

// ordering

static NSComparisonResult CompareNewestFirst(NSTimeInterval a, NSTimeInterval b) {
    return a > b ? NSOrderedAscending : (a < b ? NSOrderedDescending : NSOrderedSame);
}

static NSComparisonResult CompareByLastRead(RDBook *a, RDBook *b, void *context) {
    if ((a.lastRead > 0) != (b.lastRead > 0))
        return a.lastRead > 0 ? NSOrderedAscending : NSOrderedDescending;
    NSComparisonResult order =
        a.lastRead > 0 ? CompareNewestFirst(a.lastRead, b.lastRead) : NSOrderedSame;
    return order == NSOrderedSame ? CompareNewestFirst(a.added, b.added) : order;
}

static NSComparisonResult CompareByTitle(RDBook *a, RDBook *b, void *context) {
    NSComparisonResult order = [a.title caseInsensitiveCompare:b.title];
    return order == NSOrderedSame ? CompareNewestFirst(a.added, b.added) : order;
}

static NSComparisonResult CompareByDateAdded(RDBook *a, RDBook *b, void *context) {
    return CompareNewestFirst(a.added, b.added);
}

- (NSArray *)booksSortedBy:(RDLibrarySort)sort {
    NSComparisonResult (*compare)(id, id, void *) =
        sort == RDLibrarySortTitle
            ? CompareByTitle
            : (sort == RDLibrarySortDateAdded ? CompareByDateAdded : CompareByLastRead);
    return [_books sortedArrayUsingFunction:compare context:NULL];
}

- (RDBook *)bookInLibraryWithIdentifier:(NSString *)identifier {
    for (RDBook *book in _books) {
        if ([book.identifier isEqualToString:identifier])
            return book;
    }
    return nil;
}

// reading and deleting

- (RDBook *)recordReadingOfBook:(RDBook *)book progress:(double)progress at:(NSTimeInterval)time {
    RDBook *current = [self bookInLibraryWithIdentifier:book.identifier];
    if (!current)
        return nil;
    double fraction =
        progress != progress
            ? current.progress
            : (progress < 0 ? 0 : (progress > 1 ? 1 : progress)); // NaN keeps the old value
    RDBook *updated = [[RDBook alloc] initWithIdentifier:current.identifier
                                                   title:current.title
                                                  author:current.author
                                                  format:current.format
                                                   added:current.added
                                                lastRead:time
                                                progress:fraction];
    [_books replaceObjectAtIndex:[_books indexOfObjectIdenticalTo:current] withObject:updated];
    return updated;
}

- (BOOL)deleteBook:(RDBook *)book
    deletingAnnotations:(BOOL)deleteAnnotations
                  error:(NSError **)error {
    RDBook *current = [self bookInLibraryWithIdentifier:book.identifier];
    if (!current) {
        if (error)
            *error = LibraryError(RDLibraryErrorIO, @"That book is not in the library");
        return NO;
    }
    NSUInteger index = [_books indexOfObjectIdenticalTo:current];
    [_books removeObjectAtIndex:index];
    if (![self save]) { // the list comes first: a crash then leaves stray files, never a listed
                        // book without its file
        [_books insertObject:current atIndex:index];
        if (error)
            *error = LibraryError(RDLibraryErrorIO, @"Could not update the library list");
        return NO;
    }
    NSFileManager *files = [NSFileManager defaultManager];
    NSString *cover = [self coverPathForBook:current];
    [files removeItemAtPath:[self filePathForBook:current] error:NULL];
    if (cover)
        [files removeItemAtPath:cover error:NULL];
    if (deleteAnnotations)
        [files removeItemAtPath:[self annotationsPathForBook:current] error:NULL];
    return YES;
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

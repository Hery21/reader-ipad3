#import "RDEPUBFixture.h"
#import "RDLibrary.h"
#import "RDSHA1.h"
#import "RDTest.h"
#import <unistd.h>

static int gCounter = 0;

static NSString *FreshDirectory(NSString *label) {
    NSString *path = [NSTemporaryDirectory()
        stringByAppendingPathComponent:[NSString stringWithFormat:@"rd-library-%@-%d-%d", label,
                                                                  getpid(), gCounter++]];
    [[NSFileManager defaultManager] removeItemAtPath:path error:NULL];
    [[NSFileManager defaultManager] createDirectoryAtPath:path
                              withIntermediateDirectories:YES
                                               attributes:nil
                                                    error:NULL];
    return path;
}

/// Writes `data` into a fresh folder under `name` and returns the path.
static NSString *SourceFile(NSString *name, NSData *data) {
    NSString *path = [FreshDirectory(@"source") stringByAppendingPathComponent:name];
    [data writeToFile:path atomically:YES];
    return path;
}

static RDLibrary *NewLibrary(void) {
    return
        [RDLibrary libraryAtPath:[FreshDirectory(@"root") stringByAppendingPathComponent:@"Library"]
                           error:NULL];
}

static BOOL Exists(NSString *path) {
    return [[NSFileManager defaultManager] fileExistsAtPath:path];
}

static NSUInteger FileCount(NSString *directory) {
    return [[NSFileManager defaultManager] contentsOfDirectoryAtPath:directory error:NULL].count;
}

RDTest(aNewLibraryIsEmptyAndWritesNothingYet) {
    NSString *root = [FreshDirectory(@"root") stringByAppendingPathComponent:@"Library"];
    NSError *error = nil;
    RDLibrary *library = [RDLibrary libraryAtPath:root error:&error];
    RDAssertTrue(library != nil);
    RDAssertEqualInt(0, library.books.count);
    RDAssertTrue(!library.wasRecovered);
    RDAssertTrue(!Exists(root));
}

RDTest(importingAnEPUBCopiesItAndReadsItsDetails) {
    RDLibrary *library = NewLibrary();
    NSData *bytes = [RDEPUBFixture epubDataWithTitle:@"The Whale"
                                              author:@"Herman Melville"
                                               cover:nil];
    NSString *source = SourceFile(@"whale.epub", bytes);
    BOOL isNew = NO;
    NSError *error = nil;
    RDBook *book = [library importBookAtPath:source isNew:&isNew error:&error];
    RDAssertTrue(book != nil);
    RDAssertTrue(error == nil);
    RDAssertTrue(isNew);
    RDAssertEqualObjects(@"The Whale", book.title);
    RDAssertEqualObjects(@"Herman Melville", book.author);
    RDAssertEqualInt(RDBookFormatEPUB, book.format);
    RDAssertEqualObjects([RDSHA1 hexDigestOfData:bytes], book.identifier);
    RDAssertTrue(book.added > 0);
    RDAssertTrue(book.lastRead == 0);
    RDAssertTrue(book.progress == 0);
    RDAssertEqualObjects(bytes, [NSData dataWithContentsOfFile:[library filePathForBook:book]]);
    RDAssertTrue([library isFilePresentForBook:book]);
    RDAssertEqualObjects(bytes,
                         [NSData dataWithContentsOfFile:source]); // the original is left alone
    RDAssertEqualInt(1, library.books.count);
}

RDTest(importedBooksSurviveReopeningTheLibrary) {
    NSString *root = [FreshDirectory(@"root") stringByAppendingPathComponent:@"Library"];
    RDLibrary *library = [RDLibrary libraryAtPath:root error:NULL];
    RDBook *book =
        [library importBookAtPath:SourceFile(@"a.epub", [RDEPUBFixture epubDataWithTitle:@"Kept"
                                                                                  author:nil
                                                                                   cover:nil])
                            isNew:NULL
                            error:NULL];
    RDLibrary *reopened = [RDLibrary libraryAtPath:root error:NULL];
    RDAssertEqualInt(1, reopened.books.count);
    RDAssertEqualObjects(book.identifier, [[reopened.books objectAtIndex:0] identifier]);
    RDAssertEqualObjects(@"Kept", [[reopened.books objectAtIndex:0] title]);
    RDAssertTrue([[reopened.books objectAtIndex:0] author] == nil);
}

RDTest(anEPUBsCoverIsSavedNextToTheLibrary) {
    RDLibrary *library = NewLibrary();
    NSData *cover = [@"not really a jpeg" dataUsingEncoding:NSUTF8StringEncoding];
    RDBook *book =
        [library importBookAtPath:SourceFile(@"c.epub", [RDEPUBFixture epubDataWithTitle:@"Covered"
                                                                                  author:nil
                                                                                   cover:cover])
                            isNew:NULL
                            error:NULL];
    NSString *coverPath = [library coverPathForBook:book];
    RDAssertTrue(coverPath != nil);
    RDAssertTrue([coverPath hasSuffix:@".jpg"]);
    RDAssertEqualObjects(cover, [NSData dataWithContentsOfFile:coverPath]);
    RDBook *plain =
        [library importBookAtPath:SourceFile(@"p.epub", [RDEPUBFixture epubDataWithTitle:@"Plain"
                                                                                  author:nil
                                                                                   cover:nil])
                            isNew:NULL
                            error:NULL];
    RDAssertTrue([library coverPathForBook:plain] == nil);
}

RDTest(importingTheSameBookTwiceKeepsOneCopy) {
    RDLibrary *library = NewLibrary();
    NSData *bytes = [RDEPUBFixture epubDataWithTitle:@"Once" author:nil cover:nil];
    RDBook *first = [library importBookAtPath:SourceFile(@"one.epub", bytes) isNew:NULL error:NULL];
    BOOL isNew = YES;
    RDBook *second = [library importBookAtPath:SourceFile(@"renamed copy.epub", bytes)
                                         isNew:&isNew
                                         error:NULL];
    RDAssertTrue(!isNew);
    RDAssertEqualObjects(first.identifier, second.identifier);
    RDAssertEqualInt(1, library.books.count);
    RDAssertEqualInt(1, FileCount([library.rootPath stringByAppendingPathComponent:@"Books"]));
}

RDTest(importingAPDFUsesTheFileNameAsTheTitle) {
    RDLibrary *library = NewLibrary();
    RDBook *book =
        [library importBookAtPath:SourceFile(@"The Broken Buddha.pdf", [RDEPUBFixture pdfData])
                            isNew:NULL
                            error:NULL];
    RDAssertTrue(book != nil);
    RDAssertEqualObjects(@"The Broken Buddha", book.title);
    RDAssertEqualInt(RDBookFormatPDF, book.format);
    RDAssertTrue(book.author == nil);
    RDAssertTrue([[library filePathForBook:book] hasSuffix:@".pdf"]);
}

RDTest(extensionsAreMatchedIgnoringCase) {
    RDLibrary *library = NewLibrary();
    RDAssertTrue([library importBookAtPath:SourceFile(@"UPPER.EPUB",
                                                      [RDEPUBFixture epubDataWithTitle:@"Upper"
                                                                                author:nil
                                                                                 cover:nil])
                                     isNew:NULL
                                     error:NULL] != nil);
    RDAssertTrue([library importBookAtPath:SourceFile(@"Mixed.Pdf", [RDEPUBFixture pdfData])
                                     isNew:NULL
                                     error:NULL] != nil);
}

RDTest(anEPUBWithNoTitleFallsBackToTheFileName) {
    RDLibrary *library = NewLibrary();
    RDBook *book = [library
        importBookAtPath:SourceFile(@"untitled thing.epub", [RDEPUBFixture epubDataWithTitle:nil
                                                                                      author:nil
                                                                                       cover:nil])
                   isNew:NULL
                   error:NULL];
    RDAssertEqualObjects(@"untitled thing", book.title);
}

RDTest(filesThatAreNotBooksAreRefusedAndLeaveNothingBehind) {
    RDLibrary *library = NewLibrary();
    NSError *error = nil;
    RDAssertTrue([library
                     importBookAtPath:SourceFile(@"notes.txt",
                                                 [@"hello" dataUsingEncoding:NSUTF8StringEncoding])
                                isNew:NULL
                                error:&error] == nil);
    RDAssertEqualInt(RDLibraryErrorUnsupportedFormat, error.code);
    RDAssertTrue([library importBookAtPath:SourceFile(@"book.mobi", [RDEPUBFixture pdfData])
                                     isNew:NULL
                                     error:&error] == nil);
    RDAssertEqualInt(RDLibraryErrorUnsupportedFormat, error.code);
    RDAssertTrue(
        [library importBookAtPath:SourceFile(@"fake.pdf",
                                             [@"just text" dataUsingEncoding:NSUTF8StringEncoding])
                            isNew:NULL
                            error:&error] == nil);
    RDAssertEqualInt(RDLibraryErrorInvalidBook, error.code);
    RDAssertTrue(
        [library importBookAtPath:SourceFile(@"fake.epub",
                                             [@"not a zip" dataUsingEncoding:NSUTF8StringEncoding])
                            isNew:NULL
                            error:&error] == nil);
    RDAssertEqualInt(RDLibraryErrorInvalidBook, error.code);
    RDAssertTrue([library importBookAtPath:SourceFile(@"empty.epub", [RDEPUBFixture pdfData])
                                     isNew:NULL
                                     error:&error] == nil); // a PDF renamed .epub
    RDAssertEqualInt(RDLibraryErrorInvalidBook, error.code);
    RDAssertTrue([library importBookAtPath:@"/nonexistent/rd-missing.epub"
                                     isNew:NULL
                                     error:&error] == nil);
    RDAssertEqualInt(RDLibraryErrorIO, error.code);
    RDAssertEqualInt(0, library.books.count);
    RDAssertEqualInt(0, FileCount([library.rootPath stringByAppendingPathComponent:@"Books"]));
}

RDTest(aFailedLibrarySaveRollsTheImportBack) {
    RDLibrary *library = NewLibrary();
    // A folder where library.json should go makes the save fail after the file was copied.
    [[NSFileManager defaultManager]
              createDirectoryAtPath:[library.rootPath
                                        stringByAppendingPathComponent:@"library.json"]
        withIntermediateDirectories:YES
                         attributes:nil
                              error:NULL];
    NSData *cover = [@"cover bytes" dataUsingEncoding:NSUTF8StringEncoding];
    NSError *error = nil;
    RDAssertTrue([library
                     importBookAtPath:SourceFile(@"x.epub", [RDEPUBFixture epubDataWithTitle:@"X"
                                                                                      author:nil
                                                                                       cover:cover])
                                isNew:NULL
                                error:&error] == nil);
    RDAssertEqualInt(RDLibraryErrorIO, error.code);
    RDAssertEqualInt(0, library.books.count);
    RDAssertEqualInt(0, FileCount([library.rootPath stringByAppendingPathComponent:@"Books"]));
    RDAssertEqualInt(0, FileCount([library.rootPath stringByAppendingPathComponent:@"Covers"]));
}

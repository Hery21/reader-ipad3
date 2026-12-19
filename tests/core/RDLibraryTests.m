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

// ---- ordering ----

static RDBook *AddEPUB(RDLibrary *library, NSString *title) {
    return [library importBookAtPath:SourceFile([title stringByAppendingString:@".epub"],
                                                [RDEPUBFixture epubDataWithTitle:title
                                                                          author:nil
                                                                           cover:nil])
                               isNew:NULL
                               error:NULL];
}

static NSString *Titles(NSArray *books) {
    NSMutableArray *titles = [NSMutableArray array];
    for (RDBook *book in books)
        [titles addObject:book.title];
    return [titles componentsJoinedByString:@","];
}

RDTest(booksCanBeSortedByTitleIgnoringCase) {
    RDLibrary *library = NewLibrary();
    AddEPUB(library, @"cherry");
    AddEPUB(library, @"Banana");
    AddEPUB(library, @"apple");
    RDAssertEqualObjects(@"apple,Banana,cherry",
                         Titles([library booksSortedBy:RDLibrarySortTitle]));
}

RDTest(booksCanBeSortedByNewestAddedFirst) {
    RDLibrary *library = NewLibrary();
    AddEPUB(library, @"first");
    AddEPUB(library, @"second");
    AddEPUB(library, @"third");
    RDAssertEqualObjects(@"third,second,first",
                         Titles([library booksSortedBy:RDLibrarySortDateAdded]));
}

RDTest(booksReadRecentlyComeFirstThenUnreadOnesNewestFirst) {
    RDLibrary *library = NewLibrary();
    RDBook *a = AddEPUB(library, @"a");
    RDBook *b = AddEPUB(library, @"b");
    AddEPUB(library, @"c");
    AddEPUB(library, @"d");
    [library recordReadingOfBook:a progress:0.2 at:1000];
    [library recordReadingOfBook:b progress:0.5 at:2000];
    RDAssertEqualObjects(@"b,a,d,c", Titles([library booksSortedBy:RDLibrarySortLastRead]));
}

// ---- reading progress ----

RDTest(readingUpdatesProgressAndLastReadAndIsRemembered) {
    NSString *root = [FreshDirectory(@"root") stringByAppendingPathComponent:@"Library"];
    RDLibrary *library = [RDLibrary libraryAtPath:root error:NULL];
    RDBook *book = AddEPUB(library, @"Reading");
    RDBook *updated = [library recordReadingOfBook:book progress:0.42 at:5000];
    RDAssertTrue(updated.progress == 0.42);
    RDAssertTrue(updated.lastRead == 5000);
    RDAssertEqualObjects(book.identifier, updated.identifier);
    RDAssertEqualObjects(@"Reading", updated.title);
    RDAssertTrue(book.added == updated.added);
    RDAssertTrue(
        [library save:NULL]); // the app saves when a book is closed, not on every page turn
    RDBook *reopened = [[[RDLibrary libraryAtPath:root error:NULL] books] objectAtIndex:0];
    RDAssertTrue(reopened.progress == 0.42);
    RDAssertTrue(reopened.lastRead == 5000);
}

RDTest(progressIsClampedAndNonsenseKeepsTheOldValue) {
    RDLibrary *library = NewLibrary();
    RDBook *book = AddEPUB(library, @"Clamped");
    RDAssertTrue([library recordReadingOfBook:book progress:7 at:1].progress == 1);
    RDAssertTrue([library recordReadingOfBook:book progress:-3 at:2].progress == 0);
    [library recordReadingOfBook:book progress:0.5 at:3];
    RDBook *kept = [library recordReadingOfBook:book progress:NAN at:4];
    RDAssertTrue(kept.progress == 0.5);
    RDAssertTrue(kept.lastRead == 4);
}

RDTest(readingABookTheLibraryDoesNotHaveDoesNothing) {
    RDLibrary *library = NewLibrary();
    RDLibrary *other = NewLibrary();
    RDBook *stranger = AddEPUB(other, @"Stranger");
    RDAssertTrue([library recordReadingOfBook:stranger progress:0.5 at:1] == nil);
    RDAssertEqualInt(0, library.books.count);
}

// ---- deleting ----

RDTest(deletingABookRemovesItsFilesAndEntry) {
    NSString *root = [FreshDirectory(@"root") stringByAppendingPathComponent:@"Library"];
    RDLibrary *library = [RDLibrary libraryAtPath:root error:NULL];
    NSData *cover = [@"cover" dataUsingEncoding:NSUTF8StringEncoding];
    RDBook *book =
        [library importBookAtPath:SourceFile(@"d.epub", [RDEPUBFixture epubDataWithTitle:@"Doomed"
                                                                                  author:nil
                                                                                   cover:cover])
                            isNew:NULL
                            error:NULL];
    RDBook *keeper = AddEPUB(library, @"Keeper");
    NSString *file = [library filePathForBook:book], *coverPath = [library coverPathForBook:book];
    NSError *error = nil;
    RDAssertTrue([library deleteBook:book deletingAnnotations:NO error:&error]);
    RDAssertTrue(!Exists(file));
    RDAssertTrue(!Exists(coverPath));
    RDAssertEqualInt(1, library.books.count);
    RDAssertTrue([library isFilePresentForBook:keeper]);
    RDAssertEqualInt(1, [[RDLibrary libraryAtPath:root error:NULL] books].count);
    RDAssertTrue(![library deleteBook:book deletingAnnotations:NO error:&error]); // already gone
}

RDTest(annotationsAreKeptOrDeletedAsAsked) {
    RDLibrary *library = NewLibrary();
    RDBook *kept = AddEPUB(library, @"Keep notes");
    RDBook *dropped = AddEPUB(library, @"Drop notes");
    [[NSFileManager defaultManager]
              createDirectoryAtPath:[library.rootPath stringByAppendingPathComponent:@"Annotations"]
        withIntermediateDirectories:YES
                         attributes:nil
                              error:NULL];
    for (RDBook *book in @[ kept, dropped ])
        [[RDEPUBFixture pdfData] writeToFile:[library annotationsPathForBook:book] atomically:YES];
    RDAssertTrue([library deleteBook:kept deletingAnnotations:NO error:NULL]);
    RDAssertTrue([library deleteBook:dropped deletingAnnotations:YES error:NULL]);
    RDAssertTrue(Exists([library annotationsPathForBook:kept]));
    RDAssertTrue(!Exists([library annotationsPathForBook:dropped]));
}

RDTest(aBookWhoseFileIsAlreadyGoneCanStillBeDeleted) {
    RDLibrary *library = NewLibrary();
    RDBook *book = AddEPUB(library, @"Lost file");
    [[NSFileManager defaultManager] removeItemAtPath:[library filePathForBook:book] error:NULL];
    RDAssertTrue(![library isFilePresentForBook:book]);
    RDAssertTrue([library deleteBook:book deletingAnnotations:NO error:NULL]);
    RDAssertEqualInt(0, library.books.count);
}

RDTest(aFailedSaveKeepsTheBookWhenDeleting) {
    RDLibrary *library = NewLibrary();
    RDBook *book = AddEPUB(library, @"Stays");
    [[NSFileManager defaultManager]
        removeItemAtPath:[library.rootPath stringByAppendingPathComponent:@"library.json"]
                   error:NULL];
    [[NSFileManager defaultManager]
              createDirectoryAtPath:[library.rootPath
                                        stringByAppendingPathComponent:@"library.json"]
        withIntermediateDirectories:YES
                         attributes:nil
                              error:NULL];
    NSError *error = nil;
    RDAssertTrue(![library deleteBook:book deletingAnnotations:NO error:&error]);
    RDAssertEqualInt(RDLibraryErrorIO, error.code);
    RDAssertEqualInt(1, library.books.count);
    RDAssertTrue([library isFilePresentForBook:book]); // nothing was removed
}

// ---- a damaged list ----

RDTest(aCorruptLibraryFileIsSetAsideAndTheLibraryStartsEmpty) {
    NSString *root = FreshDirectory(@"root");
    NSString *file = [root stringByAppendingPathComponent:@"library.json"];
    NSData *garbage = [@"{{{ not json" dataUsingEncoding:NSUTF8StringEncoding];
    [garbage writeToFile:file atomically:YES];
    NSError *error = nil;
    RDLibrary *library = [RDLibrary libraryAtPath:root error:&error];
    RDAssertTrue(library != nil);
    RDAssertTrue(library.wasRecovered);
    RDAssertEqualInt(0, library.books.count);
    RDAssertEqualObjects(garbage,
                         [NSData dataWithContentsOfFile:[file stringByAppendingString:@".bad"]]);
    RDAssertTrue(!Exists(file));
}

RDTest(aLibraryFileWithAMalformedBookIsSetAside) {
    NSString *root = FreshDirectory(@"root");
    NSString *file = [root stringByAppendingPathComponent:@"library.json"];
    NSString *good =
        @"{\"id\":\"g\",\"title\":\"Good\",\"format\":0,\"added\":1,\"lastRead\":0,\"progress\":0}";
    NSString *json = [NSString stringWithFormat:@"{\"version\":1,\"books\":[%@,{\"id\":\"x\"}]}",
                                                good]; // a good book, then a bad one
    [[json dataUsingEncoding:NSUTF8StringEncoding] writeToFile:file atomically:YES];
    RDLibrary *library = [RDLibrary libraryAtPath:root error:NULL];
    RDAssertTrue(library.wasRecovered);
    RDAssertEqualInt(0, library.books.count);
    RDAssertTrue(Exists([file stringByAppendingString:@".bad"]));
}

RDTest(aLibraryFileFromANewerAppIsNeverTouched) {
    NSString *root = FreshDirectory(@"root");
    NSString *file = [root stringByAppendingPathComponent:@"library.json"];
    NSData *future =
        [@"{\"version\":7,\"books\":[],\"shelves\":[]}" dataUsingEncoding:NSUTF8StringEncoding];
    [future writeToFile:file atomically:YES];
    NSError *error = nil;
    RDAssertTrue([RDLibrary libraryAtPath:root error:&error] == nil);
    RDAssertEqualInt(RDLibraryErrorUnsupportedVersion, error.code);
    RDAssertEqualObjects(future, [NSData dataWithContentsOfFile:file]);
    RDAssertTrue(!Exists([file stringByAppendingString:@".bad"]));
}

RDTest(anUnreadableLibraryPathIsAnErrorNotACorruptFile) {
    NSString *root = FreshDirectory(@"root");
    NSString *file = [root stringByAppendingPathComponent:@"library.json"];
    [[NSFileManager defaultManager] createDirectoryAtPath:file
                              withIntermediateDirectories:YES
                                               attributes:nil
                                                    error:NULL];
    NSError *error = nil;
    RDAssertTrue([RDLibrary libraryAtPath:root error:&error] == nil);
    RDAssertEqualInt(RDLibraryErrorIO, error.code);
    RDAssertTrue(!Exists([file stringByAppendingString:@".bad"]));
}

// ---- the place label ----

RDTest(readingCanRecordAPlaceLabelAndKeepsItWhenNoneIsGiven) {
    NSString *root = [FreshDirectory(@"root") stringByAppendingPathComponent:@"Library"];
    RDLibrary *library = [RDLibrary libraryAtPath:root error:NULL];
    RDBook *book = AddEPUB(library, @"Placed");
    RDAssertTrue(book.place == nil);
    RDBook *placed = [library recordReadingOfBook:book progress:0.3 place:@"Chapter 7 of 14" at:10];
    RDAssertEqualObjects(@"Chapter 7 of 14", placed.place);
    RDBook *kept = [library recordReadingOfBook:placed progress:0.4 place:nil at:20];
    RDAssertEqualObjects(@"Chapter 7 of 14", kept.place); // nil leaves it alone
    RDAssertTrue([library save:NULL]);
    RDBook *reopened = [[[RDLibrary libraryAtPath:root error:NULL] books] objectAtIndex:0];
    RDAssertEqualObjects(@"Chapter 7 of 14", reopened.place);
}

RDTest(aLibraryFileWithoutPlacesStillLoads) {
    NSString *root = [FreshDirectory(@"root") stringByAppendingPathComponent:@"Library"];
    RDLibrary *library = [RDLibrary libraryAtPath:root error:NULL];
    AddEPUB(library, @"Old");
    [library save:NULL]; // no place was ever recorded, so none is written
    RDBook *reopened = [[[RDLibrary libraryAtPath:root error:NULL] books] objectAtIndex:0];
    RDAssertTrue(reopened.place == nil);
    RDAssertEqualObjects(@"Old", reopened.title);
}

#import "RDTest.h"

#define RD_MAX_TESTS 1024

static struct {
    const char *name;
    void (*body)(void);
} tests[RD_MAX_TESTS];
static int testCount = 0;
static int currentFailures = 0;

void RDTestRegister(const char *name, void (*body)(void)) {
    if (testCount == RD_MAX_TESTS) {
        fprintf(stderr, "too many tests (max %d)\n", RD_MAX_TESTS);
        exit(2);
    }
    tests[testCount].name = name;
    tests[testCount].body = body;
    testCount++;
}

void RDTestFail(const char *file, int line, NSString *message) {
    currentFailures++;
    fprintf(stderr, "  %s:%d: %s\n", file, line, message.UTF8String);
}

NSString *RDTestDescribe(id value) {
    NSString *text = [value description];
    return text.length > 120
               ? [NSString stringWithFormat:@"%@... (%lu chars)", [text substringToIndex:120],
                                            (unsigned long)text.length]
               : text;
}

int main(void) {
    int failed = 0;
    for (int i = 0; i < testCount; i++) {
        currentFailures = 0;
        @autoreleasepool {
            tests[i].body();
        }
        printf("%s %s\n", currentFailures ? "FAIL" : "ok  ", tests[i].name);
        if (currentFailures)
            failed++;
    }
    printf("%d tests, %d failed\n", testCount, failed);
    return failed ? 1 : 0;
}

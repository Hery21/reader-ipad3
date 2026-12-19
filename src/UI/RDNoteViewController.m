#import "RDNoteViewController.h"

@interface RDNoteViewController ()
@property (nonatomic, copy) NSString *quote;
@property (nonatomic, copy) NSString *note;
@property (nonatomic, copy) void (^onSave)(NSString *);
@property (nonatomic, strong) UITextView *textView;
@end

@implementation RDNoteViewController

- (instancetype)initWithQuote:(NSString *)quote
                         note:(NSString *)note
                       onSave:(void (^)(NSString *))onSave {
    if ((self = [super init])) {
        _quote = [quote copy];
        _note = [note copy];
        _onSave = [onSave copy];
        self.title = @"Note";
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor whiteColor];
    self.navigationItem.leftBarButtonItem =
        [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemCancel
                                                      target:self
                                                      action:@selector(cancel)];
    self.navigationItem.rightBarButtonItem =
        [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemSave
                                                      target:self
                                                      action:@selector(save)];
    UILabel *quote = [[UILabel alloc] init];
    quote.text = [NSString stringWithFormat:@"“%@”", self.quote];
    quote.numberOfLines = 3;
    quote.font = [UIFont italicSystemFontOfSize:15];
    quote.textColor = [UIColor grayColor];
    quote.frame = CGRectMake(16, 72, self.view.bounds.size.width - 32, 60);
    quote.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [self.view addSubview:quote];

    self.textView =
        [[UITextView alloc] initWithFrame:CGRectMake(12, 140, self.view.bounds.size.width - 24,
                                                     self.view.bounds.size.height - 152)];
    self.textView.autoresizingMask =
        UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.textView.font = [UIFont systemFontOfSize:17];
    self.textView.text = self.note;
    [self.view addSubview:self.textView];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [self.textView becomeFirstResponder];
}

- (void)cancel {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)save {
    NSString *text = self.textView.text;
    void (^onSave)(NSString *) = self.onSave;
    [self dismissViewControllerAnimated:YES
                             completion:^{
                                 onSave(text);
                             }];
}

@end

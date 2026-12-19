#import <UIKit/UIKit.h>
#import <notify.h>
#import "../Report.h"

@interface AQDiagnosticsController : UIViewController
@property(nonatomic, strong) UITextView *statusView;
@property(nonatomic, strong) UIButton *startButton;
@property(nonatomic, strong) UIButton *shareButton;
@property(nonatomic, strong) NSTimer *timer;
@property(nonatomic, strong) NSURL *sharedFile;
@property(nonatomic) BOOL waiting;
@property(nonatomic) BOOL starting;
@property(nonatomic) BOOL exporting;
@property(nonatomic) NSTimeInterval deadline;
@property(nonatomic, copy) NSString *previousSession;
@end

@implementation AQDiagnosticsController
- (UIButton *)button:(NSString *)title action:(SEL)action {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    [button setTitle:title forState:UIControlStateNormal];
    button.titleLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleHeadline];
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    [button.heightAnchor constraintGreaterThanOrEqualToConstant:48].active = YES;
    return button;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"AirQuick 診断";
    self.view.backgroundColor = UIColor.systemBackgroundColor;
    UILabel *help = [UILabel new]; help.numberOfLines = 0;
    help.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    help.text = @"1. 开始诊断\n2. 离开此应用，在系统隔空投送中重现问题\n3. 返回并点按“停止并分享”\n\n无需电脑或 SSH。每次最多 10 分钟、8 MiB。不会更改 AirQuick 设置或传输行为。";
    self.statusView = [UITextView new];
    self.statusView.editable = NO;
    self.statusView.font = [UIFont monospacedSystemFontOfSize:14 weight:UIFontWeightRegular];
    self.statusView.accessibilityLabel = @"诊断状态";
    self.startButton = [self button:@"开始诊断" action:@selector(start)];
    self.shareButton = [self button:@"停止并分享" action:@selector(stopAndShare)];
    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[help, self.startButton, self.shareButton, self.statusView]];
    stack.axis = UILayoutConstraintAxisVertical; stack.spacing = 12;
    stack.translatesAutoresizingMaskIntoConstraints = NO; [self.view addSubview:stack];
    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[[stack.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:20], [stack.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-20], [stack.topAnchor constraintEqualToAnchor:safe.topAnchor constant:16], [stack.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor constant:-12]]];
    self.timer = [NSTimer scheduledTimerWithTimeInterval:1 target:self selector:@selector(refresh) userInfo:nil repeats:YES];
    [self refresh];
}
- (void)showError:(NSString *)message {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"诊断日志" message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"确定" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
- (void)start {
    if (self.waiting || self.exporting) return;
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"开始诊断" message:@"开始后会覆盖设备上的上一次日志。如需保留，请先分享旧日志。开始记录后，请在系统隔空投送中重现发送或接收问题。" preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"开始记录" style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *action) {
        self.previousSession = AQReadDiagnosticStatus()[@"session"];
        self.starting = YES; self.waiting = YES;
        self.deadline = NSProcessInfo.processInfo.systemUptime + 10;
        notify_post("com.yyyywaiwai.airquick.diagnostics.start");
        [self refresh];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}
- (void)stopAndShare {
    if (self.waiting || self.exporting) return;
    self.starting = NO; self.waiting = YES;
    self.deadline = NSProcessInfo.processInfo.systemUptime + 10;
    notify_post("com.yyyywaiwai.airquick.diagnostics.stop");
    [self refresh];
}
- (void)refresh {
    NSDictionary *status = AQReadDiagnosticStatus();
    NSString *state = status[@"state"], *reason = status[@"reason"];
    NSString *label = @{@"idle": @"等待开始", @"running": @"正在记录", @"stopped": @"已停止", @"error": @"读取错误"}[state ?: @""] ?: @"未连接诊断服务";
    NSDictionary *reasonLabels = @{@"idle": @"空闲", @"starting": @"正在启动", @"streaming": @"正在采集", @"requested": @"已收到请求", @"time_limit": @"达到时长上限", @"size_limit": @"达到容量上限", @"directory_error": @"日志目录异常", @"status_error": @"状态读写失败", @"log_open_error": @"无法打开日志", @"stream_unavailable": @"采集流不可用", @"stream_error": @"采集流错误", @"stream_create_error": @"无法创建采集流", @"stream_not_started": @"采集流尚未启动", @"stream_stopped": @"采集流已停止", @"event_error": @"事件处理错误", @"encode_error": @"事件编码错误", @"queue_overflow": @"事件队列溢出", @"io_error": @"存储读写错误", @"no_events": @"尚无诊断事件", @"terminated": @"采集服务已退出"};
    NSString *reasonLabel = reasonLabels[reason] ?: @"状态暂不可用";
    self.statusView.text = [NSString stringWithFormat:@"%@\n原因：%@\n已保存事件：%@\n诊断事件：%@ / BLE：%@\n蓝牙：%@ / AirQuick：%@\n文件大小：%@ 字节\n\n%@", label, reasonLabel, status[@"eventsSaved"] ?: @0, status[@"diagnostic"] ?: @0, status[@"ble"] ?: @0, status[@"bluetooth"] ?: @0, status[@"airquick"] ?: @0, status[@"bytes"] ?: @0,
        [status[@"diagnostic"] unsignedIntegerValue] ? @"事件数量不代表功能运行成功。重现问题后再分享日志。" : @"尚无诊断事件。请打开系统隔空投送界面并等待至少 15 秒。若未连接诊断服务，请重新安装诊断包。" ];
    if (self.waiting) {
        if (NSProcessInfo.processInfo.systemUptime >= self.deadline) {
            self.waiting = NO;
            [self showError:@"未收到诊断服务响应。请检查软件包是否已安装；未完成的日志不会分享。"];
        } else if (self.starting) {
            if (status && ![status[@"session"] isEqual:self.previousSession] && ![state isEqual:@"idle"]) self.waiting = NO;
        } else if ([state isEqual:@"stopped"] || [state isEqual:@"error"]) {
            self.waiting = NO; [self exportReport];
        } else if ([state isEqual:@"idle"]) {
            self.waiting = NO; [self showError:@"请先点按“开始诊断”。"];
        }
    }
    self.startButton.enabled = !self.waiting && !self.exporting && ![state isEqual:@"running"];
    self.shareButton.enabled = !self.waiting && !self.exporting && ([state isEqual:@"running"] || [state isEqual:@"stopped"] || [state isEqual:@"error"]);
}
- (void)exportReport {
    self.exporting = YES;
    self.startButton.enabled = self.shareButton.enabled = NO;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSError *error = nil;
        NSURL *url = AQExportDiagnosticReport(&error);
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!url) { self.exporting = NO; [self showError:@"无法生成待分享的日志。请检查可用空间和诊断服务状态；应用未更改其他文件。"]; return; }
            self.sharedFile = url;
            UIActivityViewController *sheet = [[UIActivityViewController alloc] initWithActivityItems:@[url] applicationActivities:nil];
            sheet.popoverPresentationController.sourceView = self.shareButton;
            sheet.popoverPresentationController.sourceRect = self.shareButton.bounds;
            sheet.completionWithItemsHandler = ^(__unused UIActivityType activity, __unused BOOL done, __unused NSArray *items, __unused NSError *shareError) {
                if (self.sharedFile) [NSFileManager.defaultManager removeItemAtURL:self.sharedFile error:nil];
                self.sharedFile = nil; self.exporting = NO; [self refresh];
            };
            [self presentViewController:sheet animated:YES completion:nil];
        });
    });
}
@end

@interface AQDiagnosticsApp : UIResponder <UIApplicationDelegate>
@property(nonatomic, strong) UIWindow *window;
@end
@implementation AQDiagnosticsApp
- (BOOL)application:(UIApplication *)app didFinishLaunchingWithOptions:(NSDictionary *)options {
    (void)app; (void)options;
    self.window = [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
    self.window.rootViewController = [[UINavigationController alloc] initWithRootViewController:[AQDiagnosticsController new]];
    [self.window makeKeyAndVisible]; return YES;
}
@end
int main(int argc, char **argv) {
    @autoreleasepool { return UIApplicationMain(argc, argv, nil, NSStringFromClass(AQDiagnosticsApp.class)); }
}

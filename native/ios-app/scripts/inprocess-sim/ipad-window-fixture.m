#import <UIKit/UIKit.h>

// Four independent fixture bundles reuse this binary. Each is a real iPadOS
// app with a unique visible colour, marker, and button. No account or networking.
@interface SceneDelegate : UIResponder <UIWindowSceneDelegate>
@property(nonatomic, strong) UIWindow *window;
@property(nonatomic, strong) UIButton *button;
@property(nonatomic, copy) NSString *marker;
@end
@implementation SceneDelegate
- (void)scene:(UIScene *)scene willConnectToSession:(UISceneSession *)session options:(UISceneConnectionOptions *)options {
    self.marker = [[NSBundle.mainBundle.bundleIdentifier componentsSeparatedByString:@"."].lastObject uppercaseString];
    self.window = [[UIWindow alloc] initWithWindowScene:(UIWindowScene *)scene];
    UIViewController *vc = [UIViewController new];
    NSDictionary *colors = @{@"ALPHA":UIColor.systemRedColor, @"BRAVO":UIColor.systemBlueColor,
        @"CHARLIE":UIColor.systemGreenColor, @"DELTA":UIColor.systemPurpleColor};
    vc.view.backgroundColor = colors[self.marker] ?: UIColor.systemGrayColor;
    UILabel *label = [UILabel new];
    label.translatesAutoresizingMaskIntoConstraints = NO;
    label.text = [@"WINDOW " stringByAppendingString:self.marker]; label.textColor = UIColor.whiteColor;
    label.font = [UIFont boldSystemFontOfSize:36]; label.adjustsFontSizeToFitWidth = YES; label.minimumScaleFactor = 0.4;
    label.textAlignment = NSTextAlignmentCenter;
    self.button = [UIButton buttonWithType:UIButtonTypeSystem];
    self.button.translatesAutoresizingMaskIntoConstraints = NO;
    [self.button setTitle:[@"Tap " stringByAppendingString:self.marker] forState:UIControlStateNormal];
    self.button.tintColor = UIColor.whiteColor;
    self.button.backgroundColor = [UIColor colorWithWhite:0 alpha:0.3];
    self.button.layer.cornerRadius = 8;
    [self.button addTarget:self action:@selector(tapped:) forControlEvents:UIControlEventTouchUpInside];
    [vc.view addSubview:label]; [vc.view addSubview:self.button];
    [NSLayoutConstraint activateConstraints:@[
        [label.centerXAnchor constraintEqualToAnchor:vc.view.safeAreaLayoutGuide.centerXAnchor],
        [label.centerYAnchor constraintEqualToAnchor:vc.view.safeAreaLayoutGuide.centerYAnchor constant:-45],
        [label.widthAnchor constraintLessThanOrEqualToAnchor:vc.view.safeAreaLayoutGuide.widthAnchor constant:-24],
        [self.button.centerXAnchor constraintEqualToAnchor:label.centerXAnchor],
        [self.button.topAnchor constraintEqualToAnchor:label.bottomAnchor constant:24],
        [self.button.widthAnchor constraintEqualToConstant:170],
        [self.button.heightAnchor constraintEqualToConstant:50]]];
    self.window.rootViewController = vc;
    [self.window makeKeyAndVisible];
}
- (void)tapped:(UIButton *)sender {
    [sender setTitle:[@"Tapped " stringByAppendingString:self.marker] forState:UIControlStateNormal];
}
@end
@interface AppDelegate : UIResponder <UIApplicationDelegate>
@end
@implementation AppDelegate
@end

int main(int argc, char **argv) {
    @autoreleasepool { return UIApplicationMain(argc, argv, nil, NSStringFromClass(AppDelegate.class)); }
}

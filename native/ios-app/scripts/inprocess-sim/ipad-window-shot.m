#import <UIKit/UIKit.h>
#import "InProcess.h"
#import "RecoveredNative.h"

// Deterministic four-window desktop. This tests production crop and routing
// code with mocked AX and daemon transport; it is not an iPadOS UI test.
@interface FixtureNode : NSObject
@property(nonatomic) int processIdentifier;
@property(nonatomic) long long elementType;
@property(nonatomic) CGRect frame;
@property(nonatomic, copy) NSString *identifier;
@property(nonatomic, copy) NSString *label;
@property(nonatomic, copy) NSArray<FixtureNode *> *children;
@property(nonatomic) BOOL hasKeyboardFocus;
@property(nonatomic) BOOL hasFocus;
@property(nonatomic, strong) id value;
@end
@implementation FixtureNode
@end

@interface XCUIScreen : NSObject
@property(nonatomic) CGRect bounds;
@end
@implementation XCUIScreen
+ (instancetype)mainScreen {
    XCUIScreen *screen = [XCUIScreen new];
    screen.bounds = CGRectMake(0, 0, 1640, 2360);
    return screen;
}
@end

@interface XCPointerEventPath : NSObject
@property(nonatomic) CGPoint start;
@end
@implementation XCPointerEventPath
- (instancetype)initForTouchAtPoint:(CGPoint)start offset:(double)offset {
    if ((self = [super init])) _start = start;
    return self;
}
- (void)moveToPoint:(CGPoint)point atOffset:(double)offset {}
- (void)liftUpAtOffset:(double)offset {}
@end

@interface XCSynthesizedEventRecord : NSObject
@property(nonatomic, strong) XCPointerEventPath *path;
@end
@implementation XCSynthesizedEventRecord
- (instancetype)initWithName:(NSString *)name interfaceOrientation:(long long)orientation { return [super init]; }
- (void)addPointerEventPath:(XCPointerEventPath *)path { self.path = path; }
@end

static CGRect displayBounds(void) { return CGRectMake(0, 0, 1180, 820); }
static FixtureNode *node(int pid, long long type, CGRect frame, NSString *label) {
    FixtureNode *n = [FixtureNode new];
    n.processIdentifier = pid; n.elementType = type; n.frame = frame;
    n.label = label; n.identifier = label; n.children = @[];
    return n;
}
static FixtureNode *app(int pid, CGRect frame) {
    FixtureNode *root = node(pid, 2, displayBounds(), [NSString stringWithFormat:@"App-%d", pid]);
    FixtureNode *window = node(pid, 4, frame, [NSString stringWithFormat:@"Window-%d", pid]);
    window.children = @[node(pid, 9, CGRectMake(frame.origin.x + 35, frame.origin.y + 45, 80, 40),
                             [NSString stringWithFormat:@"Button-%d", pid])];
    root.children = @[window];
    return root;
}

@interface IPadFixture : PKInProcess
@property(nonatomic, strong) NSArray<FixtureNode *> *apps;
@property(nonatomic, strong) NSMutableArray<FixtureNode *> *zOrder;
@property(nonatomic, strong) FixtureNode *system;
@property(nonatomic, copy) dispatch_block_t afterCapture;
@property(nonatomic, strong) XCSynthesizedEventRecord *record;
@end
@implementation IPadFixture
- (PKDisplayGeometry)sceneDisplayGeometry {
    return (PKDisplayGeometry){.bounds=displayBounds(), .peer=CGRectNull,
        .nativeSize=CGSizeMake(1640, 2360), .toFixed=CGAffineTransformIdentity,
        .orientation=UIInterfaceOrientationPortrait};
}
- (id)current:(uint64_t *)generation outcome:(PKOutcome **)outcome { *generation=1; return self; }
- (void)getInterfaceOrientationWithReply:(void (^)(NSInteger, NSError *))reply {
    reply(UIInterfaceOrientationLandscapeLeft, nil);
}
- (id)accessibilityFor:(uint64_t)generation { return self; }
- (id)daemonProxy { return self; }
- (SRActionContext *)contextFor:(id)session generation:(uint64_t)generation {
    return [[SRActionContext alloc] initWithOperationID:NSUUID.UUID.UUIDString currentOwner:^BOOL {
        return session == self && generation == 1;
    }];
}
- (NSArray *)activeApplications { return self.apps; } // Intentionally not in z-order.
- (id)systemApplication { return self.system; }
- (NSString *)bundleForPID:(int)pid session:(id)session {
    if (pid == self.system.processIdentifier) return @"com.apple.springboard";
    return [NSString stringWithFormat:@"fixture.app.%d", pid];
}
- (id)accessibilityElementForElementAtPoint:(CGPoint)fixed error:(NSError **)error {
    CGPoint upright = CGPointApplyAffineTransform(fixed, CGAffineTransformInvert(self.displayGeometry.toFixed));
    for (FixtureNode *app in self.zOrder.reverseObjectEnumerator)
        for (FixtureNode *window in app.children.reverseObjectEnumerator)
            if (CGRectContainsPoint(window.frame, upright)) return app;
    return self.system;
}
- (id)requestSnapshotForElement:(id)element attributes:(id)attributes parameters:(id)parameters error:(NSError **)error {
    return element;
}
- (void)_XCT_launchApplicationWithBundleID:(NSString *)bundle arguments:(NSArray *)arguments
    environment:(NSDictionary *)environment completion:(void (^)(NSError *))completion {
    for (FixtureNode *candidate in self.apps) {
        if ([[self bundleForPID:candidate.processIdentifier session:self] isEqual:bundle]) {
            [self.zOrder removeObject:candidate]; [self.zOrder addObject:candidate]; break;
        }
    }
    completion(nil);
}
- (void)_XCT_synthesizeEvent:(XCSynthesizedEventRecord *)record implicitConfirmationInterval:(double)interval
    completion:(void (^)(NSError *))completion { self.record = record; completion(nil); }
- (NSData *)daemonJPEGForScreen:(id)screen {
    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat defaultFormat];
    fmt.scale = 2; fmt.opaque = YES;
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:displayBounds().size format:fmt];
    NSData *picture = [renderer PNGDataWithActions:^(UIGraphicsImageRendererContext *ctx) {
        [[UIColor colorWithWhite:0.1 alpha:1] setFill]; [ctx fillRect:displayBounds()];
        for (FixtureNode *a in self.zOrder) {
            CGFloat brightness = 0.2 + 0.16 * (a.processIdentifier - 101);
            [[UIColor colorWithWhite:brightness alpha:1] setFill];
            for (FixtureNode *w in a.children) {
                [ctx fillRect:w.frame];
                // Distinct label is visible when a real image consumer checks the result.
                NSString *name = w.label;
                [name drawAtPoint:CGPointMake(w.frame.origin.x + 20, w.frame.origin.y + 20)
                   withAttributes:@{NSFontAttributeName:[UIFont boldSystemFontOfSize:32], NSForegroundColorAttributeName:UIColor.whiteColor}];
            }
        }
    }];
    if (self.afterCapture) { dispatch_block_t hook=self.afterCapture; self.afterCapture=nil; hook(); }
    return picture;
}
@end

static int sampleGray(CGImageRef image, CGRect point) {
    CGImageRef crop = CGImageCreateWithImageInRect(image, point);
    if (!crop) return -1;
    uint8_t gray = 0;
    CGColorSpaceRef space=CGColorSpaceCreateDeviceGray();
    CGContextRef context= CGBitmapContextCreate(&gray, 1, 1, 8, 1, space, (CGBitmapInfo)kCGImageAlphaNone);
    CGColorSpaceRelease(space);
    CGContextDrawImage(context, CGRectMake(0,0,1,1), crop);
    CGContextRelease(context); CGImageRelease(crop);
    return gray;
}

static BOOL check(BOOL passed, NSString *label) {
    printf("%s %s\n", passed ? "PASS" : "FAIL", label.UTF8String);
    return passed;
}

int main(int argc, const char **argv) {
    @autoreleasepool {
        IPadFixture *f = [IPadFixture new];
        f.system = node(900, 2, displayBounds(), @"System");
        FixtureNode *a = app(101, CGRectMake(50, 70, 520, 430));
        FixtureNode *b = app(102, CGRectMake(270, 140, 530, 420));
        FixtureNode *c = app(103, CGRectMake(430, 250, 550, 450));
        FixtureNode *d = app(104, CGRectMake(650, 90, 440, 500));
        f.apps = @[d,b,a,c]; f.zOrder = [@[a,b,c,d] mutableCopy];
        BOOL ok = YES;
        if (argc > 1) {
            NSString *path = [NSString stringWithUTF8String:argv[1]];
            [[f daemonJPEGForScreen:nil] writeToFile:[path stringByAppendingPathComponent:@"four-window-desktop.png"] atomically:YES];
        }
        // Each activate raises the chosen window. The selected frame must not be
        // the full application root or whichever window happens to cover the screen centre.
        for (FixtureNode *target in @[a,b,c,d]) {
            NSString *bundle = [f bundleForPID:target.processIdentifier session:f];
            NSString *err = [f app:bundle action:@"activate"];
            NSString *code = nil;
            NSData *data = [f screenshot:&code];
            UIImage *got = [UIImage imageWithData:data];
            CGRect frame = target.children.firstObject.frame;
            int expected = lround((0.2 + 0.16 * (target.processIdentifier - 101)) * 255);
            int sample = got.CGImage ? sampleGray(got.CGImage, CGRectMake(20, 20, 10, 10)) : -1;
            BOOL cropped = !err && !code && data && CGImageGetWidth(got.CGImage) == frame.size.width * 2 &&
                CGImageGetHeight(got.CGImage) == frame.size.height * 2 && abs(sample - expected) < 12 &&
                CGRectEqualToRect(f.viewport, frame);
            ok &= check(cropped, [NSString stringWithFormat:@"window %d crop + origin + pixels (%@ %@ %d)", target.processIdentifier, err, code, sample]);
            NSArray<PKElementNode *> *tree = [f sourceSnapshot:NULL focused:NULL maxDepth:0 maxChildren:0 code:&code];
            PKElementNode *button = tree.lastObject;
            ok &= check([button.label isEqual:target.children.firstObject.children.firstObject.label] &&
                        CGRectEqualToRect(button.frame, CGRectMake(35,45,80,40)), @"tree uses the same window-local coordinates");
            if (data && argc > 1) {
                NSString *path = [NSString stringWithUTF8String:argv[1]];
                [data writeToFile:[path stringByAppendingPathComponent:[NSString stringWithFormat:@"window-%d.jpg", target.processIdentifier]] atomically:YES];
            }
        }
        // Change the selected window after the raster was obtained, without a Poki input.
        f.afterCapture = ^{ d.children.firstObject.frame = CGRectOffset(d.children.firstObject.frame, -24, 30); };
        NSString *code = nil;
        NSData *changed = [f screenshot:&code];
        ok &= check(!changed && [code isEqual:@"ipad_window_changed_during_screenshot"], @"moving target while capturing fails closed");
        // A fresh crop can be used again. An occluding app over the tap point
        // should not receive the gesture even though the crop and target identity were valid.
        ok &= check([f screenshot:NULL] != nil, @"fresh capture after window movement");
        CGPoint targetPoint = CGPointMake(700, 160);
        NSArray *fingers = @[@[[PKTouchPoint at:targetPoint offset:0]]];
        PKOutcome *hit = [f touch:fingers timeout:1 geometry:f.displayGeometry];
        CGPoint fixed = CGPointApplyAffineTransform(targetPoint, f.displayGeometry.toFixed);
        ok &= check(hit.delivery == PKDeliverySent && CGPointEqualToPoint(f.record.path.start, fixed), @"screen point maps to physical orientation");
        [f screenshot:NULL];
        // Cover only a corner of D with another app, leaving D's centre visible.
        a.children.firstObject.frame = CGRectMake(650,130,120,90);
        [f.zOrder removeObject:a]; [f.zOrder addObject:a];
        f.record=nil;
        hit = [f touch:fingers timeout:1 geometry:f.displayGeometry];
        ok &= check(hit.delivery == PKDeliveryNotSent && !f.record, @"an occluded point is never dispatched to a different app");
        code=nil;
        ok &= check([f screenshot:&code] == nil && [code isEqual:@"ipad_window_occluded"], @"known overlapping foreign pixels are not returned as target screenshot");

        // Multiple windows belonging to the same PID must not be resolved by array order.
        [f.zOrder removeObject:d]; [f.zOrder addObject:d];
        FixtureNode *first = d.children.firstObject;
        FixtureNode *second = node(104,4,CGRectMake(290,90,210,210),@"Window-104B");
        d.children = @[first,second];
        ok &= check([f screenshot:NULL] == nil, @"ambiguous same-process windows are rejected");
        second.hasKeyboardFocus=YES;
        ok &= check([f screenshot:NULL] != nil && CGRectEqualToRect(f.viewport,second.frame), @"unique focused same-process window is selected");
        // Same PID, same rectangle, same window identifier but a distinct scene marker.
        // An old screen observation must not bless a replacement scene's button.
        FixtureNode *sceneA=node(104,4,CGRectMake(290,90,210,210),@"SameWindow");
        sceneA.children=@[node(104,9,CGRectMake(320,140,100,40),@"Scene A")];
        FixtureNode *sceneB=node(104,4,sceneA.frame,@"SameWindow");
        sceneB.children=@[node(104,9,CGRectMake(320,140,100,40),@"Scene B")];
        d.children=@[sceneA];
        ok &= check([f screenshot:NULL] != nil, @"scene A captured");
        d.children=@[sceneB]; f.record=nil;
        NSArray *stale=@[@[[PKTouchPoint at:CGPointMake(350,160) offset:0]]];
        PKOutcome *replaced=[f touch:stale timeout:1 geometry:f.displayGeometry];
        ok &= check(replaced.delivery==PKDeliveryNotSent && f.record==nil, @"same PID and rectangle replacement scene cannot receive stale touch");
        d.children=@[sceneA];
        f.afterCapture=^{ d.children=@[sceneB]; };
        code=nil;
        ok &= check([f screenshot:&code]==nil && [code isEqual:@"ipad_window_changed_during_screenshot"], @"same PID and rectangle replacement during capture fails closed");
        ok &= check([f screenshot:NULL]!=nil, @"fresh replacement scene can be captured");
        return ok ? 0 : 1;
    }
}

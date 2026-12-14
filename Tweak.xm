// Ignore the self comments lol 
// UnAssistive Touch
// Floating, system-wide digital Home button for iOS 4.2.x (armv7).
// Built with Logos / Theos. Manual reference counting only (no ARC).

#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>

// ---------------------------------------------------------------------------
// Layout constants
// ---------------------------------------------------------------------------
#define VH_BUTTON_SIZE   50.0f   // outer circle diameter in points
#define VH_EDGE_MARGIN    8.0f   // gap between the button and the screen edge when snapped

// ---------------------------------------------------------------------------
// Helpers for safely talking to private SpringBoard classes.
// Every call goes through objc_getClass() + respondsToSelector: so that a
// missing class or selector does nothing instead of crashing SpringBoard.
// ---------------------------------------------------------------------------

// Returns the +sharedInstance of a class looked up by name, or nil.
static id VHSharedInstance(const char *className) {
    Class cls = objc_getClass(className);
    if (cls == Nil) {
        return nil;
    }
    if (![cls respondsToSelector:@selector(sharedInstance)]) {
        return nil;
    }
    return [cls performSelector:@selector(sharedInstance)];
}

// Calls a no-argument selector on target if (and only if) it responds to it.
// Returns YES when the selector was actually invoked.
static BOOL VHPerform(id target, SEL selector) {
    if (target == nil) {
        return NO;
    }
    if (![target respondsToSelector:selector]) {
        return NO;
    }
    @try {
        [target performSelector:selector];
    }
    @catch (NSException *exception) {
        // Swallow anything thrown by private code so SpringBoard stays alive.
        return NO;
    }
    return YES;
}

// ---------------------------------------------------------------------------
// VHButtonView
// The visible 50x50 circular button styled after the iPhone 4 Home button.
// ---------------------------------------------------------------------------
@interface VHButtonView : UIView {
}
- (void)vh_animateToTransform:(CGAffineTransform)transform duration:(NSTimeInterval)duration;
- (void)vh_restore;
@end

@implementation VHButtonView

- (id)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.backgroundColor = [UIColor colorWithWhite:0.08f alpha:0.75f];
        self.opaque = NO;
        self.userInteractionEnabled = YES;

        // Outer circle with a thin light border.
        self.layer.cornerRadius = VH_BUTTON_SIZE / 2.0f; // 25.0
        self.layer.borderWidth = 1.5f;
        self.layer.borderColor = [[UIColor colorWithWhite:1.0f alpha:0.35f] CGColor];

        // Inner rounded-square outline, like the square on the physical button.
        // Origin (16,16) with size 18x18 puts its center at (25,25), the middle
        // of the 50x50 circle.
        UIView *icon = [[UIView alloc] initWithFrame:CGRectMake(16.0f, 16.0f, 18.0f, 18.0f)];
        icon.backgroundColor = [UIColor clearColor];
        icon.opaque = NO;
        icon.userInteractionEnabled = NO; // touches go to the outer button
        icon.layer.cornerRadius = 4.5f;
        icon.layer.borderWidth = 1.5f;
        icon.layer.borderColor = [[UIColor colorWithWhite:1.0f alpha:0.85f] CGColor];
        [self addSubview:icon];
        [icon release]; // the superview now owns it
    }
    return self;
}

// Animates the view's transform using the iOS 4-safe begin/commit API.
- (void)vh_animateToTransform:(CGAffineTransform)transform duration:(NSTimeInterval)duration {
    [UIView beginAnimations:nil context:NULL];
    [UIView setAnimationDuration:duration];
    [UIView setAnimationCurve:UIViewAnimationCurveEaseOut];
    [UIView setAnimationBeginsFromCurrentState:YES];
    self.transform = transform;
    [UIView commitAnimations];
}

// Returns the button to its normal size.
- (void)vh_restore {
    [self vh_animateToTransform:CGAffineTransformIdentity duration:0.15];
}

// Touch feedback: shrink slightly while pressed, spring back when released.
- (void)touchesBegan:(NSSet *)touches withEvent:(UIEvent *)event {
    [self vh_animateToTransform:CGAffineTransformMakeScale(0.92f, 0.92f) duration:0.08];
    [super touchesBegan:touches withEvent:event];
}

- (void)touchesEnded:(NSSet *)touches withEvent:(UIEvent *)event {
    [self vh_restore];
    [super touchesEnded:touches withEvent:event];
}

- (void)touchesCancelled:(NSSet *)touches withEvent:(UIEvent *)event {
    [self vh_restore];
    [super touchesCancelled:touches withEvent:event];
}

@end

// ---------------------------------------------------------------------------
// VHWindow
// Full-screen, transparent window that floats above everything and only
// accepts touches that land on the button.
// ---------------------------------------------------------------------------
@interface VHWindow : UIWindow {
    VHButtonView *_button;
}
- (void)vh_setup;
- (CGPoint)vh_clampedCenter:(CGPoint)center;
- (void)vh_handlePan:(UIPanGestureRecognizer *)recognizer;
- (void)vh_handleSingleTap:(UITapGestureRecognizer *)recognizer;
- (void)vh_handleDoubleTap:(UITapGestureRecognizer *)recognizer;
- (void)vh_handleLongPress:(UILongPressGestureRecognizer *)recognizer;
@end

@implementation VHWindow

- (id)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.windowLevel = UIWindowLevelAlert + 100.0f;
        self.backgroundColor = [UIColor clearColor];
        self.opaque = NO;
    }
    return self;
}

- (void)dealloc {
    [_button release];
    _button = nil;
    [super dealloc];
}

// Pass touches through everywhere except on the button itself.
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *hit = [super hitTest:point withEvent:event];
    if (hit == self || hit == nil) {
        return nil; // not on the button: let the touch reach the app underneath
    }
    return hit;
}

// Builds the button and attaches all gesture recognizers.
- (void)vh_setup {
    if (_button != nil) {
        return;
    }

    CGRect bounds = self.bounds;
    CGRect frame = CGRectMake(0.0f, 0.0f, VH_BUTTON_SIZE, VH_BUTTON_SIZE);

    _button = [[VHButtonView alloc] initWithFrame:frame]; // retained by us (ivar)
    // Start snapped to the right edge, around the vertical middle.
    _button.center = CGPointMake(bounds.size.width - VH_EDGE_MARGIN - (VH_BUTTON_SIZE / 2.0f),
                                 bounds.size.height / 2.0f);
    [self addSubview:_button];

    // Double tap: app switcher.
    UITapGestureRecognizer *doubleTap =
        [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(vh_handleDoubleTap:)];
    doubleTap.numberOfTapsRequired = 2;
    doubleTap.cancelsTouchesInView = NO;
    [_button addGestureRecognizer:doubleTap];

    // Single tap: Home button. Waits until the double tap has failed.
    UITapGestureRecognizer *singleTap =
        [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(vh_handleSingleTap:)];
    singleTap.numberOfTapsRequired = 1;
    singleTap.cancelsTouchesInView = NO;
    [singleTap requireGestureRecognizerToFail:doubleTap];
    [_button addGestureRecognizer:singleTap];

    // Long press: Voice Control.
    UILongPressGestureRecognizer *longPress =
        [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(vh_handleLongPress:)];
    longPress.minimumPressDuration = 0.6;
    longPress.cancelsTouchesInView = NO;
    [_button addGestureRecognizer:longPress];

    // Pan: drag the button around.
    UIPanGestureRecognizer *pan =
        [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(vh_handlePan:)];
    pan.maximumNumberOfTouches = 1;
    pan.cancelsTouchesInView = NO;
    [_button addGestureRecognizer:pan];

    // The button view retains each recognizer, so release our references.
    [doubleTap release];
    [singleTap release];
    [longPress release];
    [pan release];
}

// Keeps the button fully on screen.
- (CGPoint)vh_clampedCenter:(CGPoint)center {
    CGRect bounds = self.bounds;
    CGFloat half = VH_BUTTON_SIZE / 2.0f;

    CGFloat minX = half;
    CGFloat maxX = bounds.size.width - half;
    CGFloat minY = half;
    CGFloat maxY = bounds.size.height - half;

    if (center.x < minX) center.x = minX;
    if (center.x > maxX) center.x = maxX;
    if (center.y < minY) center.y = minY;
    if (center.y > maxY) center.y = maxY;
    return center;
}

// Drag handling, with edge snapping when the finger lifts.
- (void)vh_handlePan:(UIPanGestureRecognizer *)recognizer {
    if (_button == nil) {
        return;
    }

    UIGestureRecognizerState state = recognizer.state;

    if (state == UIGestureRecognizerStateBegan || state == UIGestureRecognizerStateChanged) {
        CGPoint translation = [recognizer translationInView:self];
        CGPoint center = _button.center;
        center.x += translation.x;
        center.y += translation.y;
        _button.center = [self vh_clampedCenter:center];
        [recognizer setTranslation:CGPointZero inView:self];
    }
    else if (state == UIGestureRecognizerStateEnded || state == UIGestureRecognizerStateCancelled) {
        CGRect bounds = self.bounds;
        CGFloat half = VH_BUTTON_SIZE / 2.0f;
        CGPoint center = _button.center;

        // Snap to whichever side is closer, keeping an 8pt margin.
        if (center.x < bounds.size.width / 2.0f) {
            center.x = VH_EDGE_MARGIN + half;
        } else {
            center.x = bounds.size.width - VH_EDGE_MARGIN - half;
        }
        center = [self vh_clampedCenter:center];

        [UIView beginAnimations:nil context:NULL];
        [UIView setAnimationDuration:0.25];
        [UIView setAnimationCurve:UIViewAnimationCurveEaseOut];
        [UIView setAnimationBeginsFromCurrentState:YES];
        _button.center = center;
        [UIView commitAnimations];

        [_button vh_restore];
    }
}

// Single tap: act like pressing the physical Home button.
- (void)vh_handleSingleTap:(UITapGestureRecognizer *)recognizer {
    if (recognizer.state != UIGestureRecognizerStateEnded) {
        return;
    }
    [_button vh_restore];
    VHPerform(VHSharedInstance("SBUIController"), @selector(clickedMenuButton));
}

// Double tap: open the multitasking bar.
- (void)vh_handleDoubleTap:(UITapGestureRecognizer *)recognizer {
    if (recognizer.state != UIGestureRecognizerStateEnded) {
        return;
    }
    [_button vh_restore];
    VHPerform(VHSharedInstance("SBUIController"), @selector(handleMenuDoubleTap));
}

// Long press: start Voice Control.
- (void)vh_handleLongPress:(UILongPressGestureRecognizer *)recognizer {
    if (recognizer.state != UIGestureRecognizerStateBegan) {
        return;
    }
    [_button vh_restore];

    id voice = VHSharedInstance("SBVoiceControlController");
    // Try the direct activation selector first, then the Home-button-hold
    // handler used internally by SpringBoard. If neither exists, nothing happens.
    if (!VHPerform(voice, @selector(activate))) {
        VHPerform(voice, @selector(handleHomeButtonHeld));
    }
}

@end

// ---------------------------------------------------------------------------
// SpringBoard hook: create the floating window once SpringBoard has finished
// launching. The window is created a single time and lives for the lifetime
// of the SpringBoard process, so it is intentionally never released.
// ---------------------------------------------------------------------------
static VHWindow *gVHWindow = nil;

%hook SpringBoard

- (void)applicationDidFinishLaunching:(UIApplication *)application {
    %orig;

    if (gVHWindow == nil) {
        gVHWindow = [[VHWindow alloc] initWithFrame:[[UIScreen mainScreen] bounds]];
        [gVHWindow vh_setup];
        [gVHWindow setHidden:NO]; // visible, but does not become the key window
    }
}

%end

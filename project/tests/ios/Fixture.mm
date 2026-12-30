// Copyright (C) 2026 maxblox2999. See LICENSE and NOTICE.md.

#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <AVFoundation/AVFoundation.h>
#import <QuartzCore/QuartzCore.h>
#import "ASPAdSurface.h"
#import "ASPManualSkip.h"
#import "ASPUniversalSkip.h"
#import "ASPAdCompletion.h"
#import "ASPSpeed.h"
#include "AdSpeedWebScript.h"

static NSMutableArray<NSString *> *checks;
static BOOL finished;
static __weak UIWindow *fixtureOverlay;

static void result(NSString *failure) {
    if (finished) return;
    finished = YES;
    NSDictionary *report = @{
        @"passed": @(!failure),
        @"checks": checks,
        @"failure": failure ?: @"",
        @"scope": @"iOS Simulator, production native code and a mock SDK; no real ad reward verification"
    };
    NSData *data = [NSJSONSerialization dataWithJSONObject:report options:NSJSONWritingPrettyPrinted error:nil];
    NSString *path = [NSHomeDirectory() stringByAppendingPathComponent:@"Documents/result.json"];
    [data writeToFile:path atomically:YES];
    NSLog(@"AdVanish fixture: %@", failure ?: @"passed");
}

static BOOL check(BOOL condition, NSString *name) {
    if (!condition) {
        result(name);
        return NO;
    }
    [checks addObject:name];
    return YES;
}

static void waitUntil(BOOL (^condition)(void), NSTimeInterval deadline, void (^next)(void)) {
    if (finished) return;
    if (condition()) {
        next();
    } else if ([NSProcessInfo processInfo].systemUptime >= deadline) {
        result(@"Timed out waiting for fixture playback or UIKit activation");
    } else {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC / 20), dispatch_get_main_queue(), ^{
            waitUntil(condition, deadline, next);
        });
    }
}

@interface FixtureVideoView : UIView
@property (nonatomic, strong) AVPlayer *player;
@end
@implementation FixtureVideoView
+ (Class)layerClass { return [AVPlayerLayer class]; }
- (void)setPlayer:(AVPlayer *)player { [(AVPlayerLayer *)self.layer setPlayer:player]; }
- (AVPlayer *)player { return [(AVPlayerLayer *)self.layer player]; }
@end

@interface FixtureVideoOwner : NSObject
@property (nonatomic, strong) FixtureVideoView *videoView;
@end
@implementation FixtureVideoOwner
@end

@interface FixtureRatePlayer : AVPlayer
@property (nonatomic, strong) AVPlayerItem *fixtureItem;
@property (nonatomic) float storedRate;
@property (nonatomic) float acceptedRateLimit;
@property (nonatomic) BOOL throwOnRejectedRate;
@property (nonatomic, strong) NSMutableArray<NSNumber *> *rateRequests;
@end
@implementation FixtureRatePlayer
- (AVPlayerItem *)currentItem { return self.fixtureItem; }
- (float)rate { return self.storedRate; }
- (void)setRate:(float)value {
    [self.rateRequests addObject:@(value)];
    if (value > self.acceptedRateLimit && value > 1) {
        if (self.throwOnRejectedRate) [NSException raise:NSInvalidArgumentException format:@"Fixture rate rejected"];
        return;
    }
    self.storedRate = value;
}
- (AVPlayerTimeControlStatus)timeControlStatus {
    return self.storedRate > 0 ? AVPlayerTimeControlStatusPlaying : AVPlayerTimeControlStatusPaused;
}
- (CMTime)currentTime { return CMTimeMake(1, 1); }
@end

@interface UIView (AdVanishTapFixture)
- (void)al_addTapHandler:(SEL)action toTarget:(id)target;
@end
@implementation UIView (AdVanishTapFixture)
- (void)al_addTapHandler:(SEL)action toTarget:(id)target {
    UITapGestureRecognizer *gesture = [[UITapGestureRecognizer alloc] initWithTarget:target action:action];
    gesture.numberOfTapsRequired = 1;
    gesture.numberOfTouchesRequired = 1;
    [self addGestureRecognizer:gesture];
}
@end

@interface ALExitButton : UIView
@end
@implementation ALExitButton
@end

@interface MARewardedAd : NSObject
@property (nonatomic, weak) id delegate;
@end
@implementation MARewardedAd
@end

@interface ALAd : NSObject
@end
@implementation ALAd
@end

@class ALMediationAdapterWrapper;
@interface MAAd : NSObject
@end
@implementation MAAd
@end
@interface ALMediatedAd : MAAd
@property (nonatomic, strong) ALMediationAdapterWrapper *adapterWrapper;
@end
@implementation ALMediatedAd
@end
@interface ALAppLovinMediationAdapter : NSObject
@property (nonatomic, strong) ALAd *loadedRewardedAd;
@end
@implementation ALAppLovinMediationAdapter
@end
@interface ALMediationAdapterWrapper : NSObject
@property (nonatomic, weak) ALMediatedAd *ad;
@property (nonatomic, strong) ALAppLovinMediationAdapter *adapter;
@end
@implementation ALMediationAdapterWrapper
@end

static ALMediatedAd *rewardDescriptor(ALAd *creative) {
    ALMediatedAd *ad = [ALMediatedAd new];
    ad.adapterWrapper = [ALMediationAdapterWrapper new];
    ad.adapterWrapper.ad = ad;
    ad.adapterWrapper.adapter = [ALAppLovinMediationAdapter new];
    ad.adapterWrapper.adapter.loadedRewardedAd = creative;
    return ad;
}

// SDK events and rejected-rate behavior are mocked; playback checks use real AVPlayer.
@interface ALBaseVideoViewController : UIViewController
@property (nonatomic, strong) FixtureVideoOwner *videoPlayer;
@property (nonatomic, strong) ALAd *currentAd;
@property (nonatomic, strong) UIView *closeButton;
@property (nonatomic) NSUInteger closes;
@property (nonatomic) BOOL ended;
@property (nonatomic) BOOL rewardPending;
@property (nonatomic) NSUInteger rewardEvents;
@property (nonatomic) NSUInteger displayEvents;
@property (nonatomic, strong) id rewardAd;
- (AVPlayer *)avPlayer;
- (BOOL)isVideoFullyWatched;
@end
@implementation ALBaseVideoViewController
- (void)loadView {
    self.view = [[UIView alloc] initWithFrame:[UIScreen mainScreen].bounds];
    self.view.backgroundColor = UIColor.blackColor;
    self.currentAd = [ALAd new];
    self.rewardPending = YES;
    self.videoPlayer = [FixtureVideoOwner new];
    FixtureVideoView *video = [[FixtureVideoView alloc] initWithFrame:self.view.bounds];
    video.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    NSURL *url = [[NSBundle mainBundle] URLForResource:@"fixture" withExtension:@"mp4"];
    AVAsset *source = [AVAsset assetWithURL:url];
    AVMutableComposition *composition = [AVMutableComposition composition];
    for (AVAssetTrack *track in [source tracksWithMediaType:AVMediaTypeVideo]) {
        AVMutableCompositionTrack *target = [composition addMutableTrackWithMediaType:AVMediaTypeVideo
            preferredTrackID:kCMPersistentTrackID_Invalid];
        for (NSUInteger repeat = 0; repeat < (NSUInteger)(ASPSpeedRate() / 2); repeat++) {
            [target insertTimeRange:CMTimeRangeMake(kCMTimeZero, source.duration) ofTrack:track
                atTime:CMTimeMultiply(source.duration, (int32_t)repeat) error:nil];
        }
    }
    video.player = [AVPlayer playerWithPlayerItem:[AVPlayerItem playerItemWithAsset:composition]];
    video.player.muted = YES;
    self.videoPlayer.videoView = video;
    [self.view addSubview:video];
    UIButton *close = [UIButton buttonWithType:UIButtonTypeSystem];
    close.frame = CGRectMake(20, 50, 90, 44);
    [close setTitle:@"Close" forState:UIControlStateNormal];
    [close addTarget:self action:@selector(closeAd) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:close];
    self.closeButton = close;
    __weak ALBaseVideoViewController *weakSelf = self;
    [[NSNotificationCenter defaultCenter] addObserverForName:AVPlayerItemDidPlayToEndTimeNotification
        object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *notification) {
        ALBaseVideoViewController *owner = weakSelf;
        if (notification.object == owner.avPlayer.currentItem) owner.ended = YES;
    }];
}
- (AVPlayer *)avPlayer { return self.videoPlayer.videoView.player; }
- (BOOL)isVideoFullyWatched { return self.ended; }
- (void)closeAd { self.closes += 1; }
- (id)invalidCloseAction { return self; }
- (void)didDisplayAd:(id)ad { self.displayEvents += 1; }
- (void)didRewardUserForAd:(id)ad withReward:(id)reward {
    self.rewardEvents += 1;
    self.rewardPending = NO;
}
@end

@interface MAFullscreenAdViewController : UIViewController
@end
@implementation MAFullscreenAdViewController
@end

@interface GADFullScreenAdViewController : ALBaseVideoViewController <WKNavigationDelegate>
@property (nonatomic, copy) void (^loaded)(WKWebView *);
@end
@implementation GADFullScreenAdViewController
- (void)webView:(WKWebView *)webView didFinishNavigation:(WKNavigation *)navigation {
    if (self.loaded) self.loaded(webView);
}
@end

@interface GADWebViewController : UIViewController
@end
@implementation GADWebViewController
@end

@interface GADBrowserViewController : GADWebViewController
@end
@implementation GADBrowserViewController
@end

@interface GADInterstitialAd : NSObject
@property (nonatomic, strong) GADFullScreenAdViewController *controller;
@property (nonatomic) NSUInteger presentations;
- (void)presentFromRootViewController:(UIViewController *)presenter;
@end
@implementation GADInterstitialAd
- (void)presentFromRootViewController:(UIViewController *)presenter {
    self.presentations += 1;
    self.controller = [GADFullScreenAdViewController new];
    [presenter addChildViewController:self.controller];
    self.controller.view.frame = presenter.view.bounds;
    [presenter.view addSubview:self.controller.view];
    [self.controller didMoveToParentViewController:presenter];
    NSURL *url = [NSBundle.mainBundle URLForResource:@"fixture" withExtension:@"mp4"];
    [self.controller.avPlayer replaceCurrentItemWithPlayerItem:[AVPlayerItem playerItemWithURL:url]];
}
@end

@interface GADRewardedAd : NSObject
@property (nonatomic, strong) GADFullScreenAdViewController *controller;
@property (nonatomic, weak) UIViewController *fallbackPresenter;
@property (nonatomic, copy) void (^sdkRewardHandler)(void);
@property (nonatomic) NSUInteger presentations;
@property (nonatomic) BOOL receivedNilHandler;
@property (nonatomic) BOOL receivedNilPresenter;
- (void)presentFromRootViewController:(UIViewController *)presenter userDidEarnRewardHandler:(void (^)(void))handler;
- (void)emitSDKReward;
@end
@implementation GADRewardedAd
- (void)presentFromRootViewController:(UIViewController *)presenter userDidEarnRewardHandler:(void (^)(void))handler {
    self.presentations += 1;
    self.receivedNilPresenter = presenter == nil;
    self.receivedNilHandler = handler == nil;
    self.sdkRewardHandler = handler;
    UIViewController *actualPresenter = presenter ?: self.fallbackPresenter;
    if (!self.controller) self.controller = [GADFullScreenAdViewController new];
    [actualPresenter addChildViewController:self.controller];
    self.controller.view.frame = actualPresenter.view.bounds;
    [actualPresenter.view addSubview:self.controller.view];
    [self.controller didMoveToParentViewController:actualPresenter];
    self.controller.currentAd = [ALAd new];
    self.controller.closes = 0;
}
- (void)emitSDKReward {
    if (self.sdkRewardHandler) self.sdkRewardHandler();
}
@end

static BOOL testRegisteredTapClose(UIViewController *presenter) {
    NSArray<NSString *> *names = @[
        @"An unrelated registered tap target cannot close the current ad",
        @"A disabled SDK Close tap stays untouched after reward",
        @"A removed SDK Close gesture stays untouched after reward",
        @"Removing the registered target invalidates automatic Close",
        @"A stale reward cannot activate a new creative's registered Close",
        @"Adding a target invalidates the observed SDK Close registration",
        @"A registered action with an incompatible return type is not invoked",
        @"An unobserved tap is not inferred from the SDK Close getter",
    ];
    for (NSUInteger kind = 0; kind <= names.count; kind++) {
        ALBaseVideoViewController *owner = [ALBaseVideoViewController new];
        [presenter addChildViewController:owner];
        owner.view.frame = presenter.view.bounds;
        [presenter.view addSubview:owner.view];
        [owner didMoveToParentViewController:presenter];
        owner.videoPlayer.videoView.hidden = YES;
        [owner.closeButton removeFromSuperview];
        ALExitButton *close = [[ALExitButton alloc] initWithFrame:CGRectMake(20, 50, 90, 44)];
        close.backgroundColor = UIColor.systemBlueColor;
        owner.closeButton = close;
        [owner.view addSubview:close];
        MARewardedAd *sdk = [MARewardedAd new];
        sdk.delegate = owner;
        owner.rewardAd = rewardDescriptor(owner.currentAd);
        id callbackAd = owner.rewardAd;
        [owner didDisplayAd:callbackAd];
        ALBaseVideoViewController *other = kind == 0 ? [ALBaseVideoViewController new] : nil;
        if (kind == 7) {
            [close addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:owner action:@selector(closeAd)]];
        } else {
            [close al_addTapHandler:kind == 6 ? @selector(invalidCloseAction) : @selector(closeAd) toTarget:other ?: owner];
        }
        UITapGestureRecognizer *gesture = (UITapGestureRecognizer *)close.gestureRecognizers.lastObject;
        ASPAdCompletionTrackController(owner);
        if (!check(owner.closes == 0, @"A registered UIView Close waits for a genuine reward")) return NO;
        if (kind == 1) gesture.enabled = NO;
        if (kind == 2) [close removeGestureRecognizer:gesture];
        if (kind == 3) [gesture removeTarget:owner action:@selector(closeAd)];
        if (kind == 4) {
            owner.currentAd = [ALAd new];
            owner.rewardAd = rewardDescriptor(owner.currentAd);
            [owner didDisplayAd:owner.rewardAd];
        }
        if (kind == 5) [gesture addTarget:owner action:@selector(closeAd)];
        [owner didRewardUserForAd:callbackAd withReward:[NSObject new]];
        ASPAdCompletionTrackController(owner);
        if (kind < names.count) {
            if (!check(owner.closes == 0, names[kind])) return NO;
        } else {
            if (!check(owner.closes == 1 && owner.rewardEvents == 1,
                       @"A genuine matching reward invokes the SDK's registered UIView X action once")) return NO;
            ASPAdCompletionTrackController(owner);
            if (!check(owner.closes == 1, @"Repeated polling cannot repeat a registered UIView Close")) return NO;
            ASPAdSurface *surface = ASPFindAdSurface(@[owner.view.window], YES);
            if (!check(surface.owner == owner && surface.players.count == 0,
                       @"Non-video SDK ownership supports registered Close without an AVPlayer")) return NO;
        }
        [owner.view removeFromSuperview];
        [owner removeFromParentViewController];
    }
    return YES;
}

@interface ALPlayableViewController : UIViewController
@property (nonatomic, strong) ALAd *currentAd;
@property (nonatomic, strong) UIView *xButton;
@property (nonatomic) NSUInteger closes;
@property (nonatomic) NSUInteger rewards;
- (void)closeAd;
- (void)didDisplayAd:(id)ad;
- (void)didRewardUserForAd:(id)ad withReward:(id)reward;
@end
@implementation ALPlayableViewController
- (void)closeAd { self.closes += 1; }
- (void)didDisplayAd:(id)ad {}
- (void)didRewardUserForAd:(id)ad withReward:(id)reward { self.rewards += 1; }
@end

static BOOL testAppLovinPlayableOwner(UIViewController *presenter) {
    ALPlayableViewController *owner = [ALPlayableViewController new];
    owner.currentAd = [ALAd new];
    [presenter addChildViewController:owner];
    owner.view.frame = presenter.view.bounds;
    [presenter.view addSubview:owner.view];
    [owner didMoveToParentViewController:presenter];
    ALExitButton *close = [[ALExitButton alloc] initWithFrame:CGRectMake(20, 50, 90, 44)];
    owner.xButton = close;
    [owner.view addSubview:close];
    MARewardedAd *sdk = [MARewardedAd new];
    sdk.delegate = owner;
    [close al_addTapHandler:@selector(closeAd) toTarget:owner];
    ALMediatedAd *ad = rewardDescriptor(owner.currentAd);
    [owner didDisplayAd:ad];
    ASPAdCompletionTrackController(owner);
    if (!check(owner.closes == 0, @"A standalone AppLovin playable keeps its xButton untouched before reward")) return NO;
    [owner didRewardUserForAd:ad withReward:[NSObject new]];
    if (!check(owner.closes == 1 && owner.rewards == 1,
               @"A standalone AppLovin playable binds its creative and observed xButton action after reward")) return NO;
    ASPAdCompletionTrackController(owner);
    if (!check(owner.closes == 1, @"Standalone playable polling does not repeat the same X")) return NO;
    close.hidden = YES;
    ASPAdCompletionTrackController(owner);
    close.hidden = NO;
    ASPAdCompletionTrackController(owner);
    if (!check(owner.closes == 2 && owner.rewards == 1,
               @"A reused X can close a later stage after the SDK hides and re-enables it")) return NO;
    [owner.view removeFromSuperview];
    [owner removeFromParentViewController];
    return YES;
}


static BOOL testGoogleWebOwner(UIViewController *presenter) {
    __block NSUInteger rewards = 0;
    GADRewardedAd *ad = [GADRewardedAd new];
    [ad presentFromRootViewController:presenter userDidEarnRewardHandler:^{ rewards += 1; }];
    GADWebViewController *webOwner = [GADWebViewController new];
    [ad.controller addChildViewController:webOwner];
    webOwner.view.frame = ad.controller.view.bounds;
    [ad.controller.view addSubview:webOwner.view];
    [webOwner didMoveToParentViewController:ad.controller];
    [ad.controller.view bringSubviewToFront:ad.controller.closeButton];
    ASPAdSurface *surface = ASPFindAdSurface(@[presenter.view.window], YES);
    if (!check(surface.owner == ad.controller && surface.root == ad.controller.view,
               @"A Google web component retains its actual fullscreen completion owner")) return NO;
    ASPAdCompletionTrackController(surface.owner);
    if (!check(rewards == 0 && ad.controller.closes == 0,
               @"A nested Google web component still waits for the actual SDK reward")) return NO;
    [ad emitSDKReward];
    if (!check(rewards == 1 && ad.controller.closes == 1,
               @"A nested Google web component closes after its matching SDK reward")) return NO;
    ASPAdCompletionTrackController(ad.controller);
    if (!check(rewards == 1 && ad.controller.closes == 1,
               @"Repeated tracking cannot replay the nested Google Close")) return NO;

    [(UIButton *)ad.controller.closeButton setTitle:@"Dismiss ad" forState:UIControlStateNormal];
    UIView *cover = [[UIView alloc] initWithFrame:ad.controller.view.bounds];
    cover.backgroundColor = UIColor.blackColor;
    [ad.controller.view addSubview:cover];
    ASPAdCompletionTrackController(ad.controller);
    if (!check(ad.controller.closes == 1,
               @"An opaque overlay still blocks its covered Google Close")) return NO;
    [cover removeFromSuperview];
    ASPAdCompletionTrackController(ad.controller);
    if (!check(ad.controller.closes == 2 && rewards == 1,
               @"Removing an opaque overlay exposes the next eligible Close without replaying reward")) return NO;

    NSArray<Class> *classes = @[MAFullscreenAdViewController.class,
        GADFullScreenAdViewController.class, GADBrowserViewController.class];
    for (Class cls in classes) {
        UIViewController *child = [cls new];
        [ad.controller addChildViewController:child];
        child.view.frame = ad.controller.view.bounds;
        [ad.controller.view addSubview:child.view];
        [child didMoveToParentViewController:ad.controller];
        ASPAdSurface *childSurface = ASPFindAdSurface(@[presenter.view.window], YES);
        BOOL preserved = childSurface.owner == child;
        [child willMoveToParentViewController:nil];
        [child.view removeFromSuperview];
        [child removeFromParentViewController];
        if (!check(preserved, [NSString stringWithFormat:@"%@ retains its separate nested owner",
                              NSStringFromClass(cls)])) return NO;
    }
    [ad.controller willMoveToParentViewController:nil];
    [ad.controller.view removeFromSuperview];
    [ad.controller removeFromParentViewController];
    [webOwner willMoveToParentViewController:nil];
    [webOwner.view removeFromSuperview];
    [webOwner removeFromParentViewController];
    [presenter addChildViewController:webOwner];
    webOwner.view.frame = presenter.view.bounds;
    [presenter.view addSubview:webOwner.view];
    [webOwner didMoveToParentViewController:presenter];
    ASPAdSurface *standalone = ASPFindAdSurface(@[presenter.view.window], YES);
    BOOL preserved = standalone.owner == webOwner;
    [webOwner willMoveToParentViewController:nil];
    [webOwner.view removeFromSuperview];
    [webOwner removeFromParentViewController];
    return check(preserved, @"A standalone Google web controller remains recognized");
}


@interface FixtureUnityController : UIViewController <WKNavigationDelegate>
@property (nonatomic, copy) void (^loaded)(WKWebView *);
@property (nonatomic) NSUInteger nativeCloses;
- (void)closeButtonTappedAction:(UIButton *)sender;
@end
@implementation FixtureUnityController
- (void)closeButtonTappedAction:(UIButton *)sender { self.nativeCloses += 1; }
- (void)webView:(WKWebView *)webView didFinishNavigation:(WKNavigation *)navigation {
    if (self.loaded) self.loaded(webView);
}
@end


@interface MTGBaseCommonJS : NSObject
@property (nonatomic, weak) UIView *superView;
@property (nonatomic, weak) UIView *closeView;
@property (nonatomic) NSUInteger closeEvents;
- (UIView *)getCloseButtonView;
- (void)closeButtonTappedAction:(id)sender;
@end
@implementation MTGBaseCommonJS
- (UIView *)getCloseButtonView { return self.closeView; }
- (void)closeButtonTappedAction:(id)sender { self.closeEvents += 1; }
@end

static BOOL testMintegralBridgeClose(FixtureUnityController *owner) {
    MTGBaseCommonJS *bridge = [MTGBaseCommonJS new];
    UIView *wrapper = [[UIView alloc] initWithFrame:CGRectMake(owner.view.bounds.size.width - 56, 50, 36, 36)];
    UIButton *image = [UIButton buttonWithType:UIButtonTypeCustom];
    image.frame = wrapper.bounds;
    image.userInteractionEnabled = NO;
    [image addTarget:bridge action:@selector(closeButtonTappedAction:) forControlEvents:UIControlEventTouchUpInside];
    [wrapper addSubview:image];
    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:bridge action:@selector(closeButtonTappedAction:)];
    [wrapper addGestureRecognizer:tap];
    bridge.closeView = wrapper;
    bridge.superView = owner.view;
    [owner.view addSubview:wrapper];
    tap.enabled = NO;
    ASPAdCompletionTrackController(owner);
    if (!check(bridge.closeEvents == 0, @"Mintegral's disabled Close gesture stays untouched")) return NO;
    tap.enabled = YES;
    UIView *foreign = [UIView new];
    bridge.superView = foreign;
    ASPAdCompletionTrackController(owner);
    if (!check(bridge.closeEvents == 0, @"A Mintegral bridge outside the ad owner cannot close")) return NO;
    bridge.superView = owner.view;
    wrapper.hidden = YES;
    ASPAdCompletionTrackController(owner);
    if (!check(bridge.closeEvents == 0, @"A hidden Mintegral wrapper cannot close")) return NO;
    wrapper.hidden = NO;
    UIView *cover = [[UIView alloc] initWithFrame:wrapper.frame];
    [owner.view addSubview:cover];
    ASPAdCompletionTrackController(owner);
    if (!check(bridge.closeEvents == 0, @"An occluded Mintegral wrapper cannot close")) return NO;
    [cover removeFromSuperview];
    image.enabled = NO;
    ASPAdCompletionTrackController(owner);
    if (!check(bridge.closeEvents == 0, @"Mintegral's disabled registered Close action stays untouched")) return NO;
    image.enabled = YES;
    UIView *stale = [UIView new];
    bridge.closeView = stale;
    ASPAdCompletionTrackController(owner);
    if (!check(bridge.closeEvents == 0, @"A stale Mintegral Close getter invalidates its wrapper")) return NO;
    bridge.closeView = wrapper;
    ASPAdCompletionTrackController(owner);
    if (!check(bridge.closeEvents == 1 && !image.userInteractionEnabled,
        @"Mintegral's exposed wrapper uses its existing SDK action with a decorative button")) return NO;
    ASPAdCompletionTrackController(owner);
    if (!check(bridge.closeEvents == 1, @"Mintegral's unchanged wrapper Close cannot repeat")) return NO;
    wrapper.hidden = YES;
    ASPAdCompletionTrackController(owner);
    wrapper.hidden = NO;
    ASPAdCompletionTrackController(owner);
    if (!check(bridge.closeEvents == 2, @"Mintegral can reuse its wrapper after a hidden stage transition")) return NO;
    ASPAdCompletionTrackController(owner);
    if (!check(bridge.closeEvents == 2, @"Mintegral's reused wrapper still fires only once per stage")) return NO;
    [wrapper removeFromSuperview];
    return YES;
}

static BOOL testMintegralNativeClose(FixtureUnityController *owner) {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
    button.frame = CGRectMake(owner.view.bounds.size.width - 56, 50, 36, 36);
    [button addTarget:owner action:@selector(closeButtonTappedAction:) forControlEvents:UIControlEventTouchUpInside];
    [owner.view addSubview:button];
    button.enabled = NO;
    ASPAdCompletionTrackController(owner);
    if (!check(owner.nativeCloses == 0, @"Mintegral's disabled native X stays untouched")) return NO;
    button.enabled = YES;
    ASPAdCompletionTrackController(owner);
    if (!check(owner.nativeCloses == 1, @"Mintegral's owned native X receives its existing UIKit action")) return NO;
    ASPAdCompletionTrackController(owner);
    if (!check(owner.nativeCloses == 1, @"Mintegral's native X cannot fire twice for one stage")) return NO;
    [button removeFromSuperview];
    return YES;
}


static void waitForNativeCloseRetry(FixtureUnityController *owner, NSUInteger attempt, void (^next)(void)) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC * 4 / 5), dispatch_get_main_queue(), ^{
        ASPAdCompletionTrackController(owner);
        NSUInteger expected = MIN(attempt, (NSUInteger)5);
        if (!check(owner.nativeCloses == expected,
                   [NSString stringWithFormat:@"Native Close retry %lu is bounded and spaced", (unsigned long)attempt])) return;
        ASPAdCompletionTrackController(owner);
        if (!check(owner.nativeCloses == expected, @"Immediate duplicate native Close polls remain inert")) return;
        if (attempt < 6) {
            waitForNativeCloseRetry(owner, attempt + 1, next);
        } else {
            [owner willMoveToParentViewController:nil];
            [owner.view removeFromSuperview];
            [owner removeFromParentViewController];
            ASPAdCompletionTrackController(nil);
            next();
        }
    });
}

static void testNativeCloseRetries(UIViewController *presenter, void (^next)(void)) {
    FixtureUnityController *owner = [NSClassFromString(@"MTGVideoBaseViewController") new];
    [presenter addChildViewController:owner];
    owner.view.frame = presenter.view.bounds;
    [presenter.view addSubview:owner.view];
    [owner didMoveToParentViewController:presenter];
    UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
    button.frame = CGRectMake(owner.view.bounds.size.width - 56, 50, 36, 36);
    [button addTarget:owner action:@selector(closeButtonTappedAction:) forControlEvents:UIControlEventTouchUpInside];
    [owner.view addSubview:button];
    ASPManualSkipTrackController(owner);
    ASPAdCompletionConfigure(YES);
    ASPAdCompletionTrackController(owner);
    if (!check(owner.nativeCloses == 1, @"An eligible ignored native X receives its initial attempt")) return;
    waitForNativeCloseRetry(owner, 2, next);
}

static void testSdkWebClose(UIViewController *presenter, NSString *adapter, BOOL subclass, void (^next)(void)) {
    BOOL unity = [adapter isEqualToString:@"unity"];
    NSString *label = unity ? @"Unity" : @"Mintegral";
    const char *name = unity ? "_TtC8UnityAds30WebViewContainerViewController" : "MTGVideoBaseViewController";
    Class cls = NSClassFromString(@(name));
    if (!cls) {
        cls = objc_allocateClassPair(FixtureUnityController.class, name, 0);
        objc_registerClassPair(cls);
    }
    if (subclass) {
        NSString *subclassName = [NSString stringWithFormat:@"Fixture%@DerivedController", label];
        Class derived = NSClassFromString(subclassName);
        if (!derived) {
            derived = objc_allocateClassPair(cls, subclassName.UTF8String, 0);
            objc_registerClassPair(derived);
        }
        cls = derived;
        label = [label stringByAppendingString:@" subclass"];
    }
    FixtureUnityController *owner = [cls new];
    [presenter addChildViewController:owner];
    owner.view.frame = presenter.view.bounds;
    [presenter.view addSubview:owner.view];
    [owner didMoveToParentViewController:presenter];
    WKWebViewConfiguration *configuration = [WKWebViewConfiguration new];
    NSString *source = [[NSString stringWithUTF8String:kAdSpeedWebScript]
        stringByReplacingOccurrencesOfString:@"__ADSPEED_CONFIG__"
        withString:@"{\"rate\":80,\"automatic\":true,\"autoDismiss\":true,\"recognizedAd\":true}"];
    [configuration.userContentController addUserScript:[[WKUserScript alloc] initWithSource:source
        injectionTime:WKUserScriptInjectionTimeAtDocumentStart forMainFrameOnly:NO]];
    WKWebView *web = [[WKWebView alloc] initWithFrame:owner.view.bounds configuration:configuration];
    [owner.view addSubview:web];
    web.navigationDelegate = owner;
    owner.loaded = ^(WKWebView *page) {
        owner.loaded = nil;
        ASPManualSkipTrackController(owner);
        ASPAdCompletionConfigure(NO);
        ASPAdCompletionTrackController(owner);
        [page evaluateJavaScript:@"window.closeEvents" completionHandler:^(id value, NSError *error) {
            if (!check(!error && [value isEqual:@0], [label stringByAppendingString:@" manual mode leaves Close untouched"])) return;
            ASPAdCompletionConfigure(YES);
            ASPAdCompletionTrackController(owner);
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC / 4), dispatch_get_main_queue(), ^{
                [page evaluateJavaScript:@"window.closeEvents" completionHandler:^(id value, NSError *error) {
                    if (!check(!error && [value isEqual:@0], [label stringByAppendingString:@" disabled Close cannot end the ad"])) return;
                    [page evaluateJavaScript:@"var close=document.querySelector('button,#m-playable-close');close.disabled=false;close.setAttribute('aria-disabled','false')" completionHandler:^(id value, NSError *error) {
                        if (!check(!error, [label stringByAppendingString:@" enables its own end-card Close"])) return;
                        ASPAdCompletionTrackController(owner);
                        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC / 4), dispatch_get_main_queue(), ^{
                            [page evaluateJavaScript:@"window.closeEvents" completionHandler:^(id value, NSError *error) {
                                if (!check(!error && [value isEqual:@1], [label stringByAppendingString:@" enabled Close runs without a pre-close reward callback"])) return;
                                ASPAdCompletionTrackController(owner);
                                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC / 4), dispatch_get_main_queue(), ^{
                                    [page evaluateJavaScript:@"window.closeEvents" completionHandler:^(id value, NSError *error) {
                                        if (!check(!error && [value isEqual:@1], [label stringByAppendingString:@" unchanged Close is not replayed"])) return;
                                        if (!unity && (!testMintegralNativeClose(owner) || !testMintegralBridgeClose(owner))) return;
                                        [owner willMoveToParentViewController:nil];
                                        [owner.view removeFromSuperview];
                                        [owner removeFromParentViewController];
                                        next();
                                    }];
                                });
                            }];
                        });
                    }];
                }];
            });
        }];
    };
    NSString *markup = unity
        ? @"<!doctype html><html><body><button aria-label='Close' disabled style='position:fixed;right:12px;top:50px;width:44px;height:44px' onclick='window.closeEvents++'>X</button><script>window.closeEvents=0;</script></body></html>"
        : @"<!doctype html><html><body><div id='m-playable-close' class='m-playable-close' aria-disabled='true' style='position:fixed;right:12px;top:50px;width:44px;height:44px' onclick='window.closeEvents++'>X</div><script>window.closeEvents=0;</script></body></html>";
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 8 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        if (owner.loaded && !finished) result([label stringByAppendingString:@" web fixture navigation timed out"]);
    });
    [web loadHTMLString:markup baseURL:nil];
}

static void testGoogleSimidClose(UIViewController *presenter, void (^next)(void)) {
    GADRewardedAd *ad = [GADRewardedAd new];
    __block NSUInteger rewards = 0;
    [ad presentFromRootViewController:presenter userDidEarnRewardHandler:^{ rewards += 1; }];
    ad.controller.closeButton.hidden = YES;
    [ad.controller.videoPlayer.videoView removeFromSuperview];
    WKWebViewConfiguration *configuration = [WKWebViewConfiguration new];
    NSString *source = [[NSString stringWithUTF8String:kAdSpeedWebScript]
        stringByReplacingOccurrencesOfString:@"__ADSPEED_CONFIG__"
        withString:@"{\"rate\":80,\"automatic\":true,\"autoDismiss\":true,\"recognizedAd\":true}"];
    [configuration.userContentController addUserScript:[[WKUserScript alloc] initWithSource:source
        injectionTime:WKUserScriptInjectionTimeAtDocumentStart forMainFrameOnly:NO]];
    WKWebView *web = [[WKWebView alloc] initWithFrame:ad.controller.view.bounds configuration:configuration];
    [ad.controller.view addSubview:web];
    web.navigationDelegate = ad.controller;
    ad.controller.loaded = ^(WKWebView *page) {
        ad.controller.loaded = nil;
        ASPManualSkipTrackController(ad.controller);
        ASPAdCompletionTrackController(ad.controller);
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC / 4), dispatch_get_main_queue(), ^{
            [page evaluateJavaScript:@"window.closeEvents" completionHandler:^(id value, NSError *error) {
                if (!check(!error && [value isEqual:@0] && rewards == 0,
                    @"Google SIMID Close waits for the SDK reward callback")) return;
                [ad emitSDKReward];
                if (!check(rewards == 1, @"Google SIMID completion forwards the original reward handler once")) return;
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC / 4), dispatch_get_main_queue(), ^{
                    [page evaluateJavaScript:@"window.closeEvents" completionHandler:^(id value, NSError *error) {
                        if (!check(!error && [value isEqual:@1] && ad.controller.closes == 0,
                            @"Google SIMID uses its rendered Close after the matching reward")) return;
                        ASPAdCompletionTrackController(ad.controller);
                        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC / 4), dispatch_get_main_queue(), ^{
                            [page evaluateJavaScript:@"window.closeEvents" completionHandler:^(id value, NSError *error) {
                                if (!check(!error && [value isEqual:@1], @"Google SIMID Close cannot repeat for one stage")) return;
                                [ad.controller willMoveToParentViewController:nil];
                                [ad.controller.view removeFromSuperview];
                                [ad.controller removeFromParentViewController];
                                next();
                            }];
                        });
                    }];
                });
            }];
        });
    };
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 8 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        if (ad.controller.loaded && !finished) result(@"Google SIMID fixture navigation timed out");
    });
    [web loadHTMLString:@"<!doctype html><html><body><div class='simidCloseButtonButton' style='position:fixed;right:12px;top:50px;width:24px;height:24px' onclick='window.closeEvents++'>X</div><script>window.closeEvents=0;</script></body></html>" baseURL:nil];
}

static void testGoogleRewarded(UIViewController *presenter) {
    if (!testGoogleWebOwner(presenter)) return;
    __block NSUInteger nilRootRewards = 0;
    GADRewardedAd *nilRoot = [GADRewardedAd new];
    nilRoot.fallbackPresenter = presenter;
    [nilRoot presentFromRootViewController:nil userDidEarnRewardHandler:^{ nilRootRewards += 1; }];
    ASPAdCompletionTrackController(nilRoot.controller);
    [nilRoot emitSDKReward];
    if (!check(nilRoot.presentations == 1 && nilRoot.receivedNilPresenter && nilRootRewards == 1 && nilRoot.controller.closes == 1,
               @"A nil Google root resolves the active legacy window without changing SDK input")) return;
    [nilRoot.controller.view removeFromSuperview];
    [nilRoot.controller removeFromParentViewController];
    __block NSUInteger firstRewards = 0;
    __block NSUInteger secondRewards = 0;
    GADRewardedAd *first = [GADRewardedAd new];
    first.fallbackPresenter = presenter;
    [first presentFromRootViewController:presenter userDidEarnRewardHandler:^{ firstRewards += 1; }];
    ASPAdCompletionTrackController(first.controller);
    if (!check(first.presentations == 1 && first.controller.closes == 0,
               @"Google presentation forwards once and preserves its pending reward")) return;
    [first.controller.view removeFromSuperview];
    [first.controller removeFromParentViewController];
    GADRewardedAd *second = [GADRewardedAd new];
    second.controller = first.controller;
    [second presentFromRootViewController:presenter userDidEarnRewardHandler:^{ secondRewards += 1; }];
    ASPAdCompletionTrackController(second.controller);
    [first emitSDKReward];
    if (!check(firstRewards == 1 && secondRewards == 0 && second.controller.closes == 0,
               @"A stale Google SDK reward is forwarded without dismissing a reused controller")) return;
    [second emitSDKReward];
    if (!check(second.presentations == 1 && secondRewards == 1 && second.controller.closes == 1,
               @"A matching Google SDK reward forwards the app handler and activates Close once")) return;
    ASPAdCompletionTrackController(second.controller);
    if (!check(second.controller.closes == 1, @"Google reward observation cannot duplicate dismissal")) return;
    [second.controller.closeButton removeFromSuperview];
    second.controller.closeButton = nil;
    UIView *endCard = [[UIView alloc] initWithFrame:second.controller.view.bounds];
    [second.controller.view addSubview:endCard];
    UIButton *nextClose = [UIButton buttonWithType:UIButtonTypeSystem];
    nextClose.frame = CGRectMake(20, 50, 90, 44);
    [nextClose setTitle:@"Close ad" forState:UIControlStateNormal];
    [nextClose addTarget:second.controller action:@selector(closeAd) forControlEvents:UIControlEventTouchUpInside];
    [endCard addSubview:nextClose];
    ASPAdCompletionTrackController(second.controller);
    if (!check(second.controller.closes == 2 && secondRewards == 1,
               @"A rewarded presentation keeps eligibility for a nested end-card Close without a closeButton getter")) return;
    ASPAdCompletionTrackController(second.controller);
    if (!check(second.controller.closes == 2, @"An unchanged end-card Close cannot repeat")) return;
    [nextClose removeFromSuperview];
    UIButton *finalClose = [UIButton buttonWithType:UIButtonTypeSystem];
    finalClose.frame = CGRectMake(20, 50, 90, 44);
    [finalClose setTitle:@"Dismiss ad" forState:UIControlStateNormal];
    [finalClose addTarget:second.controller action:@selector(closeAd) forControlEvents:UIControlEventTouchUpInside];
    [endCard addSubview:finalClose];
    finalClose.enabled = NO;
    ASPAdCompletionTrackController(second.controller);
    if (!check(second.controller.closes == 2, @"A later end-card countdown keeps its disabled Close untouched")) return;
    finalClose.enabled = YES;
    ASPAdCompletionTrackController(second.controller);
    if (!check(second.controller.closes == 3 && secondRewards == 1,
               @"A newly enabled final end-card Close runs without synthesizing a reward")) return;

    [finalClose setTitle:@"Close ad" forState:UIControlStateNormal];
    ASPAdCompletionTrackController(second.controller);
    if (!check(second.controller.closes == 4 && secondRewards == 1,
               @"A reused SDK control can close a later stage after its eligible label changes")) return;
    ASPAdCompletionTrackController(second.controller);
    if (!check(second.controller.closes == 4 && secondRewards == 1,
               @"The reused stage control cannot repeat or fabricate another reward")) return;
    second.controller.closeButton = finalClose;
    [finalClose setTitle:@"5" forState:UIControlStateNormal];
    ASPAdCompletionTrackController(second.controller);
    if (!check(second.controller.closes == 4,
               @"A changing countdown is not a new eligible Close action")) return;
    [second.controller.view removeFromSuperview];
    [second.controller removeFromParentViewController];
    GADRewardedAd *withoutHandler = [GADRewardedAd new];
    [withoutHandler presentFromRootViewController:presenter userDidEarnRewardHandler:nil];
    ASPAdCompletionTrackController(withoutHandler.controller);
    [withoutHandler emitSDKReward];
    if (!check(withoutHandler.presentations == 1 && withoutHandler.receivedNilHandler &&
               withoutHandler.sdkRewardHandler == nil && withoutHandler.controller.closes == 0,
               @"A nil Google reward handler reaches the SDK unchanged")) return;
    [withoutHandler.controller.view removeFromSuperview];
    [withoutHandler.controller removeFromParentViewController];
    if (!testRegisteredTapClose(presenter)) return;
    if (!testAppLovinPlayableOwner(presenter)) return;
    testSdkWebClose(presenter, @"unity", NO, ^{
        testSdkWebClose(presenter, @"mintegral", NO, ^{
            testSdkWebClose(presenter, @"unity", YES, ^{
                testSdkWebClose(presenter, @"mintegral", YES, ^{
                    testGoogleSimidClose(presenter, ^{ testNativeCloseRetries(presenter, ^{ result(nil); }); });
                });
            });
        });
    });
}

static void runOrdinaryCase(UIViewController *presenter, NSUInteger kind, NSTimeInterval deadline) {
    GADInterstitialAd *ad = [GADInterstitialAd new];
    [ad presentFromRootViewController:presenter];
    [ad.controller.avPlayer play];
    waitUntil(^BOOL { return ad.controller.avPlayer.timeControlStatus == AVPlayerTimeControlStatusPlaying; }, deadline, ^{
        ASPAdCompletionTrackController(ad.controller);
        if (!check(ad.presentations == 1 && ad.controller.closes == 0,
                   @"An available ordinary-ad Close stays untouched before playback completes")) return;
        if (kind == 0) {
            WKWebView *interactive = [[WKWebView alloc] initWithFrame:CGRectMake(0, 200, 100, 100)];
            [ad.controller.view addSubview:interactive];
        } else if (kind == 1) {
            FixtureVideoView *additional = [[FixtureVideoView alloc] initWithFrame:CGRectMake(0, 200, 100, 100)];
            additional.player = [AVPlayer playerWithPlayerItem:[AVPlayerItem playerItemWithAsset:ad.controller.avPlayer.currentItem.asset]];
            [ad.controller.view addSubview:additional];
        }
        ASPAdCompletionTrackController(ad.controller);
        ASPSpeedAcceleratePlayer(ad.controller.avPlayer, ad.controller.view);
        waitUntil(^BOOL { return ad.controller.ended; }, deadline, ^{
            if (kind < 2) {
                NSString *name = kind == 0 ? @"A mixed web phase prevents ordinary-video auto-dismissal" :
                    @"A newly admitted native player prevents ordinary-video auto-dismissal";
                if (!check(ad.controller.closes == 0, name)) return;
                [ad.controller.view removeFromSuperview];
                [ad.controller removeFromParentViewController];
                runOrdinaryCase(presenter, kind + 1, deadline);
                return;
            }
            if (!check(ad.controller.closes == 1 && ad.controller.avPlayer.rate == 0,
                       @"A real ordinary-ad video end activates the eligible SDK Close")) return;
            ASPAdCompletionTrackController(ad.controller);
            if (!check(ad.controller.closes == 1, @"Ordinary-ad completion cannot dismiss twice")) return;
            [ad.controller.view removeFromSuperview];
            [ad.controller removeFromParentViewController];
            testGoogleRewarded(presenter);
        });
    });
}

static void testOrdinaryInterstitial(UIViewController *presenter) {
    GADInterstitialAd *staleAd = [GADInterstitialAd new];
    [staleAd presentFromRootViewController:presenter];
    [staleAd.controller.avPlayer play];
    NSTimeInterval deadline = NSProcessInfo.processInfo.systemUptime + 8;
    waitUntil(^BOOL { return staleAd.controller.avPlayer.currentItem.status == AVPlayerItemStatusReadyToPlay; }, deadline, ^{
        ASPAdCompletionTrackController(staleAd.controller);
        AVPlayerItem *oldItem = staleAd.controller.avPlayer.currentItem;
        AVPlayerItem *replacement = [AVPlayerItem playerItemWithAsset:oldItem.asset];
        [staleAd.controller.avPlayer replaceCurrentItemWithPlayerItem:replacement];
        [NSNotificationCenter.defaultCenter postNotificationName:AVPlayerItemDidPlayToEndTimeNotification object:oldItem];
        if (!check(staleAd.controller.closes == 0, @"A stale item end cannot dismiss an ordinary interstitial")) return;
        [staleAd.controller.view removeFromSuperview];
        [staleAd.controller removeFromParentViewController];
        runOrdinaryCase(presenter, 0, deadline);
    });
}

static UIButton *skipButton(void) {
    if (fixtureOverlay.hidden) return nil;
    for (UIView *view in fixtureOverlay.rootViewController.view.subviews) {
        if ([view isKindOfClass:UIButton.class]) return (UIButton *)view;
    }
    return nil;
}

static void testCompletion(ALBaseVideoViewController *owner, UIButton *button, NSTimeInterval deadline) {
    waitUntil(^BOOL { return owner.ended; }, deadline, ^{
        if (!check(CMTimeGetSeconds(owner.avPlayer.currentTime) >= CMTimeGetSeconds(owner.avPlayer.currentItem.duration) - 0.05 && owner.avPlayer.rate == 0,
                   @"Faster playback reaches a real player end event")) return;
        waitUntil(^BOOL { return [button.currentTitle isEqualToString:@"Fast-forward ad"]; }, deadline, ^{
            [button sendActionsForControlEvents:UIControlEventTouchUpInside];
            if (!check(owner.closes == 0 && owner.rewardPending,
                       @"Completed video cannot activate SDK Close while its reward is pending")) return;
            if (!check([button.currentTitle isEqualToString:@"No supported media"],
                       @"A second press reports an ended video without closing it")) return;
            NSUInteger priorRewards = owner.rewardEvents;
            [owner didRewardUserForAd:[NSObject new] withReward:[NSObject new]];
            if (!check(owner.closes == 0, @"An unrelated reward cannot close the current ad")) return;
            owner.rewardPending = YES;
            [owner didRewardUserForAd:owner.rewardAd withReward:[NSObject new]];
            if (!check(owner.rewardEvents == priorRewards + 2 && owner.closes == 1 && !owner.rewardPending,
                       @"The genuine matching reward is forwarded and activates SDK Close once")) return;
            ASPAdCompletionTrackController(owner);
            if (!check(owner.closes == 1, @"Repeated completion polling cannot duplicate dismissal")) return;
            [(UIControl *)owner.closeButton sendActionsForControlEvents:UIControlEventTouchUpInside];
            if (!check(owner.closes == 2, @"The app's own Close control remains functional")) return;
            testOrdinaryInterstitial(owner);
        });
    });
}

static void testReplacement(ALBaseVideoViewController *owner, UIButton *button, NSTimeInterval deadline) {
    AVPlayerItem *replacement = [AVPlayerItem playerItemWithAsset:owner.avPlayer.currentItem.asset];
    id previousAd = owner.rewardAd;
    owner.currentAd = [ALAd new];
    owner.rewardAd = rewardDescriptor(owner.currentAd);
    [owner didDisplayAd:previousAd];
    [owner didRewardUserForAd:previousAd withReward:[NSObject new]];
    if (!check(owner.closes == 0, @"A delayed old display and reward cannot close a new creative")) return;
    owner.rewardPending = YES;
    [owner didDisplayAd:owner.rewardAd];
    [owner.avPlayer replaceCurrentItemWithPlayerItem:replacement];
    NSTimeInterval replacementStarted = NSProcessInfo.processInfo.systemUptime;
    [owner.avPlayer playImmediatelyAtRate:ASPSpeedRate()];
    waitUntil(^BOOL {
        return owner.avPlayer.rate == 1 && [button.currentTitle isEqualToString:@"Fast-forward ad"];
    }, deadline, ^{
        NSTimeInterval elapsed = NSProcessInfo.processInfo.systemUptime - replacementStarted;
        if (!check(CMTimeGetSeconds(owner.avPlayer.currentTime) <= elapsed * ASPSpeedRate() + 0.5,
                   @"Replacing a creative releases its owned rate without seeking")) return;
        [button sendActionsForControlEvents:UIControlEventTouchUpInside];
        if (!check(owner.avPlayer.rate == ASPSpeedRate(), @"A new creative accepts a separate manual request")) return;
        testCompletion(owner, button, NSProcessInfo.processInfo.systemUptime + 20);
    });
}

static BOOL testCreativeOwnership(ALBaseVideoViewController *owner) {
    id originalCreative = owner.currentAd;
    id originalRewardAd = owner.rewardAd;
    __weak NSObject *releasedCreative;
    @autoreleasepool {
        ALAd *creative = [ALAd new];
        releasedCreative = creative;
        owner.currentAd = creative;
        owner.rewardAd = rewardDescriptor(creative);
        [owner didDisplayAd:owner.rewardAd];
        owner.currentAd = originalCreative;
        owner.rewardAd = originalRewardAd;
    }
    BOOL released = check(releasedCreative == nil, @"Completion observation does not retain a discarded SDK creative");
    ASPAdCompletionTrackController(owner);
    return released;
}

static BOOL testMediatedOwnership(ALBaseVideoViewController *owner) {
    ALMediatedAd *ad = owner.rewardAd;
    if (!check(ad != (id)owner.currentAd && ad.adapterWrapper.adapter.loadedRewardedAd == owner.currentAd,
               @"MAX callback descriptors and AppLovin creative objects have distinct identities")) return NO;
    ALAd *creative = owner.currentAd;
    [owner didDisplayAd:ad];
    ad.adapterWrapper.adapter.loadedRewardedAd = [ALAd new];
    [owner didRewardUserForAd:ad withReward:[NSObject new]];
    ad.adapterWrapper.adapter.loadedRewardedAd = creative;
    ASPAdCompletionTrackController(owner);
    if (!check(owner.closes == 0, @"A reward after adapter retargeting cannot authorize a restored creative")) return NO;
    [owner didDisplayAd:ad];
    ASPAdCompletionConfigure(NO);
    [owner didRewardUserForAd:ad withReward:[NSObject new]];
    if (!check(owner.closes == 0, @"Manual-only completion policy forwards rewards without pressing Close")) return NO;
    owner.rewardAd = rewardDescriptor(creative);
    [owner didDisplayAd:owner.rewardAd];
    ASPAdCompletionConfigure(YES);
    [owner didRewardUserForAd:ad withReward:[NSObject new]];
    ASPAdCompletionTrackController(owner);
    if (!check(owner.closes == 0, @"A replaced MAX descriptor cannot close the current presentation")) return NO;
    owner.rewardPending = YES;
    return YES;
}

static BOOL testWebWindowExposure(ALBaseVideoViewController *owner) {
    UIWindow *window = [[UIWindow alloc] initWithFrame:owner.view.window.bounds];
    window.windowLevel = owner.view.window.windowLevel + 1;
    window.rootViewController = [UIViewController new];
    [window makeKeyAndVisible];
    WKWebView *web = [[WKWebView alloc] initWithFrame:window.bounds];
    [window.rootViewController.view addSubview:web];
    ASPManualSkipTrackWebView(web);
    if (!check(ASPManualSkipWebViewContext(web) == 0,
               @"An exposed unknown SDK web surface retains MRAID discovery")) return NO;
    if (!check([[ASPManualSkipWebViewContexts(@[web]) objectForKey:web] integerValue] == 0,
               @"Batched contexts preserve exposed unknown web discovery")) return NO;
    web.hidden = YES;
    if (!check([[ASPManualSkipWebViewContexts(@[web]) objectForKey:web] integerValue] == -1,
               @"A fresh batched context observes a hidden webview")) return NO;
    if (!check(ASPManualSkipWebViewContext(web) < 0, @"A hidden unknown SDK web surface is inactive")) return NO;
    web.hidden = NO;
    UIWindow *cover = [[UIWindow alloc] initWithFrame:window.bounds];
    cover.windowLevel = window.windowLevel + 1;
    cover.rootViewController = [UIViewController new];
    cover.rootViewController.view.backgroundColor = UIColor.blackColor;
    [cover makeKeyAndVisible];
    ASPManualSkipTrackController(cover.rootViewController);
    if (!check(ASPManualSkipWebViewContext(web) < 0,
               @"A separate opaque window prevents underlying web authorization")) return NO;
    if (!check([[ASPManualSkipWebViewContexts(@[web]) objectForKey:web] integerValue] == -1,
               @"Batched contexts reject a webview behind another window")) return NO;
    cover.hidden = YES;
    if (!check([[ASPManualSkipWebViewContexts(@[web]) objectForKey:web] integerValue] == 0,
               @"Batched contexts refresh after an overlay is removed")) return NO;
    if (!check(ASPManualSkipWebViewContext(web) == 0,
               @"Removing a covering window restores unknown web discovery")) return NO;
    window.hidden = YES;
    [owner.view.window makeKeyWindow];
    return YES;
}

static void testAdaptiveRates(ALBaseVideoViewController *owner, void (^next)(void)) {
    AVPlayer *original = owner.avPlayer;
    ALAd *originalCreative = owner.currentAd;
    [original pause];
    for (NSNumber *tier in @[@40, @20, @16, @4, @2]) {
        FixtureRatePlayer *probe = [FixtureRatePlayer new];
        probe.fixtureItem = original.currentItem;
        probe.storedRate = 1;
        probe.acceptedRateLimit = tier.floatValue;
        probe.rateRequests = NSMutableArray.array;
        owner.videoPlayer.videoView.player = probe;
        BOOL applied = ASPSpeedRequestRate(probe, owner.view, 1, ASPSpeedRate());
        NSArray *ladder = @[@80, @40, @20, @16, @8, @4, @2];
        NSArray *expected = [ladder subarrayWithRange:NSMakeRange(0, [ladder indexOfObject:tier] + 1)];
        if (!check(applied && probe.rate == tier.floatValue && [probe.rateRequests isEqual:expected],
                   [NSString stringWithFormat:@"Native speed falls back to %@x without skipping a supported tier", tier])) return;
    }
    FixtureRatePlayer *limited = [FixtureRatePlayer new];
    limited.fixtureItem = original.currentItem;
    limited.storedRate = 1;
    limited.acceptedRateLimit = 8;
    limited.rateRequests = [NSMutableArray array];
    owner.videoPlayer.videoView.player = limited;
    NSMapTable<AVPlayer *, AVPlayerItem *> *items = [NSMapTable strongToStrongObjectsMapTable];
    [items setObject:limited.currentItem forKey:limited];
    __block NSString *message;
    ASPUniversalSkipNow(@[limited], owner.view, items, NO, ^BOOL { return owner.avPlayer == limited; }, ^(NSString *value) {
        message = value;
    });
    if (!check(limited.rate == 8 && [message isEqualToString:@"Playing at 8x"] &&
               [limited.rateRequests isEqualToArray:@[@80, @40, @20, @16, @8]],
               @"A player that rejects 80x accepts an owned 8x fallback with accurate feedback")) return;
    NSUInteger acceptedWrites = limited.rateRequests.count;
    ASPSpeedAcceleratePlayer(limited, owner.view);
    if (!check(limited.rateRequests.count == acceptedWrites,
               @"Polling keeps the accepted native tier without retrying 80x")) return;
    limited.rate = 0.5;
    ASPSpeedAcceleratePlayer(limited, owner.view);
    if (!check(limited.rate == 8, @"A newer SDK base rate can regain the accepted native tier")) return;
    AVPlayerItem *sameItem = limited.currentItem;
    owner.currentAd = [ALAd new];
    NSTimeInterval deadline = NSProcessInfo.processInfo.systemUptime + 4;
    waitUntil(^BOOL { return limited.rate == 0.5; }, deadline, ^{
        if (!check(limited.currentItem == sameItem && limited.rate == 0.5,
                   @"Changing the SDK creative releases a weakly owned native lease even with the same item")) return;
        owner.currentAd = originalCreative;
        limited.rate = 1;
        ASPSpeedRequestRate(limited, owner.view, 1, ASPSpeedRate());
        if (!check(limited.rate == 8, @"A fresh manual request can accelerate the restored creative")) return;
        limited.rate = 0;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 3 * NSEC_PER_SEC / 5), dispatch_get_main_queue(), ^{
            if (!check(limited.rate == 0, @"Fallback cleanup never resumes SDK-paused playback")) return;
            limited.fixtureItem = [AVPlayerItem playerItemWithAsset:original.currentItem.asset];
            limited.acceptedRateLimit = ASPSpeedRate();
            limited.storedRate = 1;
            [limited.rateRequests removeAllObjects];
            BOOL reset = ASPSpeedRequestRate(limited, owner.view, 1, ASPSpeedRate());
            if (!check(reset && limited.rate == ASPSpeedRate() && [limited.rateRequests isEqualToArray:@[@80]],
                       @"Replacing the native item retries the full 80x target")) return;
            limited.fixtureItem = original.currentItem;
            limited.acceptedRateLimit = 1;
            limited.throwOnRejectedRate = YES;
            limited.storedRate = 1;
            [limited.rateRequests removeAllObjects];
            message = nil;
            ASPUniversalSkipNow(@[limited], owner.view, items, NO, ^BOOL { return owner.avPlayer == limited; }, ^(NSString *value) {
                message = value;
            });
            NSArray<NSNumber *> *rejected = @[@80, @40, @20, @16, @8, @4, @2, @1];
            if (!check(limited.rate == 1 && [message isEqualToString:@"Player rejected speed"] &&
                       [limited.rateRequests isEqualToArray:rejected],
                       @"Rate exceptions try bounded lower tiers and preserve base playback without false success")) return;
            for (NSUInteger index = 0; index < 12; index++) ASPSpeedRequestRate(limited, owner.view, 1, ASPSpeedRate());
            NSUInteger boundedWrites = limited.rateRequests.count;
            ASPSpeedRequestRate(limited, owner.view, 1, ASPSpeedRate());
            if (!check(limited.rate == 1 && limited.rateRequests.count == boundedWrites && boundedWrites == 64,
                       @"Rejected native rate corrections stop after eight rounds per item")) return;
            owner.videoPlayer.videoView.player = original;
            [original play];
            waitUntil(^BOOL {
                return original.timeControlStatus == AVPlayerTimeControlStatusPlaying;
            }, NSProcessInfo.processInfo.systemUptime + 4, next);
        });
    });
}


@interface HeldCloseWebView : WKWebView
@property (nonatomic) NSUInteger inspections;
@property (nonatomic, copy) void (^heldInspection)(id, NSError *);
@end
@implementation HeldCloseWebView
- (void)callAsyncJavaScript:(NSString *)script arguments:(NSDictionary *)arguments inFrame:(WKFrameInfo *)frame
    inContentWorld:(WKContentWorld *)world completionHandler:(void (^)(id, NSError *))completion {
    if ([script containsString:@"inspectClose"]) {
        self.inspections += 1;
        self.heldInspection = completion;
        return;
    }
    [super callAsyncJavaScript:script arguments:arguments inFrame:frame inContentWorld:world completionHandler:completion];
}
@end

static BOOL testPendingCloseAcrossSessions(UIViewController *presenter) {
    NSString *name = @"_TtC8UnityAds30WebViewContainerViewController";
    Class cls = NSClassFromString(name);
    if (!cls) {
        cls = objc_allocateClassPair(FixtureUnityController.class, name.UTF8String, 0);
        objc_registerClassPair(cls);
    }
    HeldCloseWebView *web = [[HeldCloseWebView alloc] initWithFrame:presenter.view.bounds configuration:[WKWebViewConfiguration new]];
    FixtureUnityController *first = [cls new];
    [presenter addChildViewController:first];
    first.view.frame = presenter.view.bounds;
    [presenter.view addSubview:first.view];
    [first didMoveToParentViewController:presenter];
    [first.view addSubview:web];
    ASPManualSkipTrackController(first);
    ASPAdCompletionTrackController(first);
    if (!check(web.inspections == 1, @"A pending web Close starts one inspection")) return NO;
    [web removeFromSuperview];
    [first willMoveToParentViewController:nil];
    [first.view removeFromSuperview];
    [first removeFromParentViewController];
    ASPAdCompletionTrackController(nil);
    FixtureUnityController *second = [cls new];
    [presenter addChildViewController:second];
    second.view.frame = presenter.view.bounds;
    [presenter.view addSubview:second.view];
    [second didMoveToParentViewController:presenter];
    [second.view addSubview:web];
    ASPManualSkipTrackController(second);
    for (NSUInteger attempt = 0; attempt < 20; attempt++) ASPAdCompletionTrackController(second);
    if (!check(web.inspections == 1, @"A replacement ad cannot queue behind an unfinished web Close request")) return NO;
    void (^reply)(id, NSError *) = web.heldInspection;
    web.heldInspection = nil;
    reply(nil, [NSError errorWithDomain:@"Fixture" code:1 userInfo:nil]);
    ASPAdCompletionTrackController(second);
    if (!check(web.inspections == 2, @"A stale WebKit reply releases the page for the current ad session")) return NO;
    reply = web.heldInspection;
    web.heldInspection = nil;
    reply(nil, [NSError errorWithDomain:@"Fixture" code:1 userInfo:nil]);
    [web removeFromSuperview];
    [second willMoveToParentViewController:nil];
    [second.view removeFromSuperview];
    [second removeFromParentViewController];
    ASPAdCompletionTrackController(nil);
    return YES;
}

static void runFixture(ALBaseVideoViewController *owner) {
    if (!check(ASPSpeedRate() == 80, @"The shared native acceleration target is 80x")) return;
    ASPManualSkipTrackController(owner);
    ASPManualSkipConfigure(YES);
    ASPAdCompletionConfigure(YES);
    ASPAdCompletionInstallHooks();
    MARewardedAd *sdk = [MARewardedAd new];
    sdk.delegate = owner;
    owner.rewardAd = rewardDescriptor(owner.currentAd);
    [owner didDisplayAd:owner.rewardAd];
    [owner.avPlayer play];
    NSTimeInterval deadline = NSProcessInfo.processInfo.systemUptime + 20;
    waitUntil(^BOOL {
        return UIApplication.sharedApplication.applicationState == UIApplicationStateActive && skipButton() &&
            owner.avPlayer.timeControlStatus == AVPlayerTimeControlStatusPlaying &&
            CMTimeGetSeconds(owner.avPlayer.currentTime) > 0.1;
    }, deadline, ^{
        UIButton *button = skipButton();
        UIWindow *overlay = button.window;
        if (!check(!overlay.opaque && !overlay.rootViewController.view.opaque &&
                   CGColorGetAlpha(overlay.backgroundColor.CGColor) == 0 &&
                   CGColorGetAlpha(overlay.rootViewController.view.backgroundColor.CGColor) == 0,
                   @"The floating overlay and its root view are explicitly transparent")) return;
        if (!check([overlay hitTest:CGPointMake(20, 200) withEvent:nil] == nil,
                   @"Taps outside the floating button reach the app")) return;
        if (!check(owner.avPlayer.rate == 1 && CMTimeGetSeconds(owner.avPlayer.currentTime) < 5,
                   @"Unpressed manual mode preserves native playback")) return;
        ASPAdSurface *surface = ASPFindAdSurface(@[owner.view.window], NO);
        if (!check(surface.owner == owner && [surface.players containsObject:owner.avPlayer] && !surface.incomplete,
                   @"Visible SDK-owned native player is discovered")) return;
        if (!check(ASPViewVisibleInSurface(owner.videoPlayer.videoView, owner.view.window),
                   @"A window root includes its visible content")) return;
        if (!check(owner.displayEvents == 1, @"The SDK display callback is forwarded unchanged")) return;
        MAFullscreenAdViewController *legacyOwner = [MAFullscreenAdViewController new];
        [owner addChildViewController:legacyOwner];
        legacyOwner.view.frame = owner.view.bounds;
        [owner.view addSubview:legacyOwner.view];
        [legacyOwner didMoveToParentViewController:owner];
        ASPAdSurface *legacySurface = ASPFindAdSurface(@[owner.view.window], YES);
        BOOL originalOwnerRecognized = legacySurface.owner == legacyOwner && legacySurface.recognized;
        [legacyOwner willMoveToParentViewController:nil];
        [legacyOwner.view removeFromSuperview];
        [legacyOwner removeFromParentViewController];
        if (!check(originalOwnerRecognized, @"The original MA fullscreen owner remains recognized alongside newer SDK owners")) return;

        for (NSString *name in @[@"PAGRewardedVideoDisplayViewController", @"PAGRewardedVideoWebViewController", @"PAGNativeExpressRewardedVideoAdDisplayViewController", @"PAGRewardedInterstitialRootViewController", @"PAGAppOpenAdViewController", @"PAGPlayableLandingPageViewController", @"POBModalViewController", @"POBPlayerViewController", @"CHBAdContainerViewController", @"CHBAdWebViewController", @"HYPROfferFullscreenAdViewController", @"_TtC9MolocoSDK26FullscreenAdViewController"]) {
            Class sdkClass = NSClassFromString(name);
            if (!sdkClass) {
                sdkClass = objc_allocateClassPair(UIViewController.class, name.UTF8String, 0);
                objc_registerClassPair(sdkClass);
            }
            UIViewController *sdkOwner = [sdkClass new];
            [owner addChildViewController:sdkOwner];
            sdkOwner.view.frame = owner.view.bounds;
            [owner.view addSubview:sdkOwner.view];
            [sdkOwner didMoveToParentViewController:owner];
            ASPAdSurface *sdkSurface = ASPFindAdSurface(@[owner.view.window], YES);
            BOOL recognized = sdkSurface.owner == sdkOwner && sdkSurface.recognized;
            [sdkOwner willMoveToParentViewController:nil];
            [sdkOwner.view removeFromSuperview];
            [sdkOwner removeFromParentViewController];
            if (!check(recognized, [NSString stringWithFormat:@"%@ remains recognized without media or a Google owner", name])) return;
        }
        if (!testCreativeOwnership(owner)) return;
        if (!testMediatedOwnership(owner)) return;
        if (!testWebWindowExposure(owner)) return;
        if (!testPendingCloseAcrossSessions(owner)) return;
        testAdaptiveRates(owner, ^{
            double before = CMTimeGetSeconds(owner.avPlayer.currentTime);
        NSTimeInterval requestStarted = NSProcessInfo.processInfo.systemUptime;
            [button sendActionsForControlEvents:UIControlEventTouchUpInside];
            if (!check(owner.avPlayer.rate == ASPSpeedRate() && CMTimeGetSeconds(owner.avPlayer.currentTime) < before + (NSProcessInfo.processInfo.systemUptime - requestStarted) * ASPSpeedRate() + 0.5,
                       @"Manual action requests 80x playback without a time jump")) return;
            owner.videoPlayer.videoView.hidden = YES;
            waitUntil(^BOOL {
                return owner.avPlayer.rate == 1 && [button.currentTitle isEqualToString:@"Fast-forward ad"];
            }, NSProcessInfo.processInfo.systemUptime + 20, ^{
                if (!check(owner.avPlayer.rate == 1, @"Hiding the video releases its manual rate")) return;
                owner.videoPlayer.videoView.hidden = NO;
                [button sendActionsForControlEvents:UIControlEventTouchUpInside];
                if (!check(owner.avPlayer.rate == ASPSpeedRate(), @"Visible playback accepts a new manual request")) return;
                testReplacement(owner, button, NSProcessInfo.processInfo.systemUptime + 20);
            });
        });
    });
}

@interface FixtureDelegate : UIResponder <UIApplicationDelegate>
@property (nonatomic, strong) UIWindow *window;
@end
@implementation FixtureDelegate
- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)options {
    checks = [NSMutableArray array];
    [[NSNotificationCenter defaultCenter] addObserverForName:UIWindowDidBecomeVisibleNotification
        object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *notification) {
        if ([notification.object isKindOfClass:NSClassFromString(@"ASPSkipWindow")]) fixtureOverlay = notification.object;
    }];
    self.window = [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
    ALBaseVideoViewController *owner = [ALBaseVideoViewController new];
    self.window.rootViewController = owner;
    [self.window makeKeyAndVisible];

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 45 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        result(@"Fixture deadline exceeded");
    });
    return YES;
}

- (void)applicationDidBecomeActive:(UIApplication *)application {
    static dispatch_once_t started;
    dispatch_once(&started, ^{
        ALBaseVideoViewController *owner = (ALBaseVideoViewController *)self.window.rootViewController;
        dispatch_async(dispatch_get_main_queue(), ^{ runFixture(owner); });
    });
}
@end

int main(int argc, char *argv[]) {
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil, NSStringFromClass(FixtureDelegate.class));
    }
}

// Copyright (C) 2026 maxblox2999. See LICENSE and NOTICE.md.
#import "AVNRuntime.h"
#import "ASPTimers.h"
#include <cmath>
#import <StoreKit/StoreKit.h>

%group AVNPlaybackHooks
%hook UIViewController
- (void)presentViewController:(UIViewController *)controller animated:(BOOL)animated completion:(void (^)(void))completion {
    if (AVNBlockStorePresentation(self, controller, completion)) return;
    %orig;
}
- (void)viewDidAppear:(BOOL)animated {
    %orig;
    AVNObserveController(self);
}
%end

%hook AVPlayer
- (void)setRate:(float)rate {
    float applied = AVNPlaybackRate(rate);
    @try {
        %orig(applied);
    } @catch (NSException *exception) {
        if (applied == rate || !std::isfinite(rate)) @throw;
    }
    AVNFinishPlaybackRate(self, rate, applied);
}
- (void)play {
    %orig;
    AVNResumePlayer(self);
}
- (void)playImmediatelyAtRate:(float)rate {
    float applied = AVNPlaybackRate(rate);
    @try {
        %orig(applied);
    } @catch (NSException *exception) {
        if (applied == rate || !std::isfinite(rate)) @throw;
    }
    AVNFinishPlaybackRate(self, rate, applied);
}
%end

%hook WKWebView
- (instancetype)initWithFrame:(CGRect)frame configuration:(WKWebViewConfiguration *)configuration {
    AVNPrepareWebConfiguration(configuration);
    return %orig;
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    WKWebView *view = %orig;
    AVNPrepareWebConfiguration(view.configuration);
    return view;
}
- (void)didMoveToWindow {
    %orig;
    AVNMountWebView(self);
}
%end

%hook UIScene
- (void)openURL:(NSURL *)url options:(UISceneOpenExternalURLOptions *)options completionHandler:(void (^)(BOOL))completion {
    if (AVNBlocksURL(url)) {
        if (completion) completion(NO);
        return;
    }
    %orig;
}
%end

%hook UIApplication
- (void)openURL:(NSURL *)url options:(NSDictionary *)options completionHandler:(void (^)(BOOL))completion {
    if (AVNBlocksURL(url)) {
        if (completion) completion(NO);
        return;
    }
    %orig;
}
- (BOOL)openURL:(NSURL *)url {
    return AVNBlocksURL(url) ? NO : %orig;
}
%end
%end

%group AVNStoreHooks
%hook SKOverlay
- (void)presentInScene:(UIWindowScene *)scene {
    if (!AVNBlocksStoreOverlay(scene)) %orig;
}
%end
%end

void AVNInstallStoreHooks(void) {
    static BOOL installed;
    if (!NSThread.isMainThread || installed || !NSClassFromString(@"SKOverlay")) return;
    installed = YES;
    %init(AVNStoreHooks);
}

%group AVNTimerHooks
%hook NSTimer
+ (NSTimer *)scheduledTimerWithTimeInterval:(NSTimeInterval)interval target:(id)target selector:(SEL)selector userInfo:(id)userInfo repeats:(BOOL)repeats {
    NSTimeInterval compressed = ASPTimerEnter(interval);
    @try {
        return %orig(compressed, target, selector, userInfo, repeats);
    } @finally {
        ASPTimerExit();
    }
}
+ (NSTimer *)scheduledTimerWithTimeInterval:(NSTimeInterval)interval repeats:(BOOL)repeats block:(void (^)(NSTimer *timer))block {
    NSTimeInterval compressed = ASPTimerEnter(interval);
    @try {
        return %orig(compressed, repeats, block);
    } @finally {
        ASPTimerExit();
    }
}
+ (NSTimer *)scheduledTimerWithTimeInterval:(NSTimeInterval)interval invocation:(NSInvocation *)invocation repeats:(BOOL)repeats {
    NSTimeInterval compressed = ASPTimerEnter(interval);
    @try {
        return %orig(compressed, invocation, repeats);
    } @finally {
        ASPTimerExit();
    }
}
+ (NSTimer *)timerWithTimeInterval:(NSTimeInterval)interval target:(id)target selector:(SEL)selector userInfo:(id)userInfo repeats:(BOOL)repeats {
    NSTimeInterval compressed = ASPTimerEnter(interval);
    @try {
        return %orig(compressed, target, selector, userInfo, repeats);
    } @finally {
        ASPTimerExit();
    }
}
+ (NSTimer *)timerWithTimeInterval:(NSTimeInterval)interval repeats:(BOOL)repeats block:(void (^)(NSTimer *timer))block {
    NSTimeInterval compressed = ASPTimerEnter(interval);
    @try {
        return %orig(compressed, repeats, block);
    } @finally {
        ASPTimerExit();
    }
}
%end
%end

%ctor {
    @autoreleasepool {
        %init(AVNPlaybackHooks);
        %init(AVNTimerHooks);
        AVNStartRuntime();
    }
}

// Copyright (C) 2026 maxblox2999. See LICENSE and NOTICE.md.

#import "ASPTimers.h"
#import "ASPSpeed.h"
#include <cmath>
#include <atomic>

// Limit compression to typical countdown intervals to avoid input and retry timers.
static const NSTimeInterval kASPTimerMinimum = 0.5;
static const NSTimeInterval kASPTimerMaximum = 30.0;

static std::atomic<bool> timerEnabled{false};
static std::atomic<bool> adActive{false};
static thread_local NSUInteger constructionDepth;

void ASPTimerConfigure(BOOL enabled) { timerEnabled = enabled; }
void ASPTimerSetAdActive(BOOL active) { adActive = active; }

BOOL ASPTimerAccelerating(void) { return timerEnabled && adActive; }

NSTimeInterval ASPTimerCompress(NSTimeInterval interval) {
    if (!ASPTimerAccelerating() || !isfinite(interval)) return interval;
    if (interval < kASPTimerMinimum || interval > kASPTimerMaximum) return interval;
    float rate = ASPSpeedRate();
    return rate > 1 ? interval / rate : interval;
}

NSTimeInterval ASPTimerEnter(NSTimeInterval interval) {
    return constructionDepth++ == 0 ? ASPTimerCompress(interval) : interval;
}
void ASPTimerExit(void) {
    if (constructionDepth) --constructionDepth;
}

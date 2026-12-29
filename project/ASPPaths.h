// Copyright (C) 2026 maxblox2999. See LICENSE and NOTICE.md.
#pragma once
#import <Foundation/Foundation.h>
#ifdef ADSPEED_ROOTHIDE
#import <roothide.h>
#endif

static inline BOOL ASPExcludedApplication(NSString *identifier, NSString *name) {
    NSString *bundle = [identifier isKindOfClass:NSString.class] ? identifier.lowercaseString : @"";
    NSArray *prefixes = @[
        @"com.spotify.", @"com.google.ios.youtube", @"com.roblox.", @"com.zhiliaoapp.",
        @"com.ss.iphone.", @"com.hammerandchisel.", @"net.whatsapp.", @"com.facebook.",
        @"com.supercell.", @"com.mojang.", @"com.netflix.", @"com.valvesoftware.", @"com.openai.",
        @"com.anthropic.", @"com.github.", @"com.reddit.", @"ch.protonvpn.", @"me.proton.vpn",
        @"com.twofas.", @"com.azure.authenticator",
    ];
    for (NSString *prefix in prefixes) {
        if ([bundle hasPrefix:prefix]) return YES;
    }
    NSArray *identifiers = @[
        @"com.apple.mobilemail", @"com.apple.mobilenotes", @"com.apple.documentsapp",
        @"com.google.gmail", @"com.google.gemini", @"com.microsoft.skype.teams",
        @"com.microsoft.copilot", @"com.google.authenticator", @"com.lastpass.authenticator",
        @"com.x.grok",
    ];
    if ([identifiers containsObject:bundle]) return YES;
    NSString *title = [name isKindOfClass:NSString.class] ?
        [name stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].lowercaseString : @"";
    NSArray *names = @[
        @"spotify", @"youtube", @"roblox", @"tiktok", @"discord", @"whatsapp", @"gemini",
        @"facebook", @"teams", @"microsoft teams", @"scratch", @"proton vpn", @"gear",
        @"clash royale", @"suno", @"steam", @"netflix", @"gmail", @"grok", @"github", @"sekai",
        @"claude", @"copilot", @"microsoft copilot", @"2fas auth", @"2fas authenticator",
        @"authenticator", @"reddit", @"minecraft", @"mail", @"notes", @"files", @"venice",
        @"chatgpt",
    ];
    return [names containsObject:title ?: @""];
}

static inline NSArray<NSString *> *ASPPrefsPaths(NSString *domain) {
    NSString *path = [NSString stringWithFormat:@"/var/mobile/Library/Preferences/%@.plist", domain];
#ifdef ADSPEED_ROOTHIDE
    return @[jbroot(path)];
#elif defined(ADSPEED_ROOTLESS)
    return @[path, [@"/var/jb" stringByAppendingString:path]];
#else
    return @[path];
#endif
}

static inline BOOL ASPWritePreferencesAtPaths(NSDictionary *values, NSArray<NSString *> *paths) {
    for (NSString *path in paths) {
        if ([values writeToFile:path atomically:YES]) return YES;
    }
    for (NSString *path in paths) {
        [NSFileManager.defaultManager createDirectoryAtPath:path.stringByDeletingLastPathComponent
            withIntermediateDirectories:YES attributes:nil error:nil];
        if ([values writeToFile:path atomically:YES]) return YES;
    }
    return NO;
}

static inline NSDictionary *ASPReadPreferencesAtPaths(NSArray<NSString *> *paths) {
    NSMutableDictionary *values = NSMutableDictionary.dictionary;
    for (NSString *path in paths.reverseObjectEnumerator) {
        NSDictionary *saved = [NSDictionary dictionaryWithContentsOfFile:path];
        if (saved) [values addEntriesFromDictionary:saved];
    }
    return values;
}

static inline NSMutableDictionary *ASPApplicationPreferences(NSDictionary *stored, NSString *bundle) {
    NSMutableDictionary *values = NSMutableDictionary.dictionary;
    values[@"Enabled"] = stored[@"Enabled"] ?: @YES;
    NSString *prefix = [bundle stringByAppendingString:@"-"];
    for (id key in stored) {
        if ([key isKindOfClass:NSString.class] && [key hasPrefix:prefix]) {
            values[[key substringFromIndex:prefix.length]] = stored[key];
        }
    }
    values[@"AppEnabled"] = stored[[@"enabled-" stringByAppendingString:bundle]] ?: (stored[@"Enabled"] ?: @YES);
    return values;
}
static inline BOOL ASPPreferenceFlag(NSDictionary *values, NSString *key, BOOL fallback) {
    id raw = values[key];
    return [raw respondsToSelector:@selector(boolValue)] ? [raw boolValue] : fallback;
}
static inline BOOL ASPAutomaticAdsEnabled(NSDictionary *values) {
    return ASPPreferenceFlag(values, @"AutomaticAds", !ASPPreferenceFlag(values, @"ManualSkip", NO));
}

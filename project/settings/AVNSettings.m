// Copyright (C) 2026 maxblox2999. See LICENSE and NOTICE.md.

#import <Preferences/PSListController.h>
#import <Preferences/PSSpecifier.h>
#import <objc/message.h>
#import <CoreFoundation/CFPreferences.h>
#import "../ASPPaths.h"

static NSString *const kAVNPreferencesDomain = @"com.34306-sr.adspeed";

static id AVNSettingsObject(id receiver, NSString *name) {
    SEL selector = NSSelectorFromString(name);
    @try {
        NSMethodSignature *signature = [receiver methodSignatureForSelector:selector];
        if (!signature || signature.numberOfArguments != 2 || signature.methodReturnType[0] != '@') return nil;
        return ((id (*)(id, SEL))objc_msgSend)(receiver, selector);
    } @catch (NSException *exception) {
        return nil;
    }
}

@interface AVNSettingsController : PSListController
@property (nonatomic, strong) NSMutableDictionary *cachedValues;
@end

@implementation AVNSettingsController
- (NSArray<NSString *> *)preferencePaths {
    return ASPPrefsPaths(kAVNPreferencesDomain);
}
- (NSMutableDictionary *)database {
    if (!self.cachedValues) {
        NSDictionary *loaded = ASPReadPreferencesAtPaths(self.preferencePaths);
        self.cachedValues = loaded ? loaded.mutableCopy : NSMutableDictionary.dictionary;
    }
    return self.cachedValues;
}
- (NSString *)avnApplicationIdentifier {
    id value = [self.specifier propertyForKey:@"AVNApplication"];
    return [value isKindOfClass:NSString.class] ? value : nil;
}
- (NSString *)storageKey:(NSString *)feature {
    NSString *application = self.avnApplicationIdentifier;
    if (!application.length) return feature;
    if ([feature isEqualToString:@"Enabled"]) return [@"enabled-" stringByAppendingString:application];
    return [NSString stringWithFormat:@"%@-%@", application, feature];
}
- (id)valueForControl:(PSSpecifier *)control {
    id key = [control propertyForKey:@"AVNKey"];
    id saved = [key isKindOfClass:NSString.class] ? self.database[key] : nil;
    return saved ?: [control propertyForKey:@"default"];
}
- (void)changeValue:(id)value forControl:(PSSpecifier *)control {
    id key = [control propertyForKey:@"AVNKey"];
    if (![key isKindOfClass:NSString.class] || ![key length] || !value) return;
    NSMutableDictionary *database = self.database.mutableCopy;
    if ([key isEqualToString:[self storageKey:@"ManualSkip"]]) {
        NSString *automatic = [self storageKey:@"AutomaticAds"];
        if (!database[automatic]) {
            NSDictionary *current = self.avnApplicationIdentifier.length ?
                ASPApplicationPreferences(database, self.avnApplicationIdentifier) : database;
            database[automatic] = @(ASPAutomaticAdsEnabled(current));
        }
    }
    database[key] = value;
    CFStringRef domain = (__bridge CFStringRef)kAVNPreferencesDomain;
    for (NSString *name in database) {
        id stored = database[name];
        if ([stored isKindOfClass:NSNumber.class] || [stored isKindOfClass:NSString.class] ||
            [stored isKindOfClass:NSArray.class] || [stored isKindOfClass:NSDictionary.class]) {
            CFPreferencesSetAppValue((__bridge CFStringRef)name, (__bridge CFPropertyListRef)stored, domain);
        }
    }
    CFPreferencesAppSynchronize(domain);
    BOOL saved = ASPWritePreferencesAtPaths(database, self.preferencePaths);
    if (!saved) {
        CFPropertyListRef roundTrip = CFPreferencesCopyAppValue((__bridge CFStringRef)key, domain);
        saved = roundTrip != NULL;
        if (roundTrip) CFRelease(roundTrip);
    }
    if (!saved) {
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"AdVanish" message:@"Could not save settings." preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
        [self presentViewController:alert animated:YES completion:nil];
    } else {
        self.cachedValues = database;
    }
    __weak AVNSettingsController *weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        AVNSettingsController *controller = weakSelf;
        if (controller && [controller.specifiers containsObject:control]) {
            [controller reloadSpecifier:control animated:NO];
        }
    });
}
- (PSSpecifier *)section:(NSString *)title note:(NSString *)note {
    PSSpecifier *section = [PSSpecifier groupSpecifierWithName:title];
    if (note) [section setProperty:note forKey:@"footerText"];
    return section;
}
- (PSSpecifier *)toggle:(NSString *)title feature:(NSString *)feature symbol:(NSString *)symbol initial:(BOOL)initial {
    PSSpecifier *control = [PSSpecifier preferenceSpecifierNamed:title target:self
        set:@selector(changeValue:forControl:) get:@selector(valueForControl:)
        detail:Nil cell:PSSwitchCell edit:Nil];
    UIImage *icon = [UIImage systemImageNamed:symbol];
    if (icon) [control setProperty:icon forKey:@"iconImage"];
    [control setProperty:[self storageKey:feature] forKey:@"AVNKey"];
    [control setProperty:@(initial) forKey:@"default"];
    return control;
}
- (NSArray<NSDictionary *> *)avnInstalledApplications {
    Class registry = NSClassFromString(@"LSApplicationWorkspace");
    id workspace = AVNSettingsObject(registry, @"defaultWorkspace");
    id collection = AVNSettingsObject(workspace, @"allApplications");
    if (![collection isKindOfClass:NSArray.class]) return @[];
    NSMutableArray *result = NSMutableArray.array;
    for (id proxy in collection) {
        id type = AVNSettingsObject(proxy, @"applicationType");
        id identifier = AVNSettingsObject(proxy, @"applicationIdentifier");
        id name = AVNSettingsObject(proxy, @"localizedName");
        if (![name isKindOfClass:NSString.class]) name = nil;
        if (![type isKindOfClass:NSString.class] || ![type isEqualToString:@"User"] ||
            ![identifier isKindOfClass:NSString.class] || ![identifier length]) continue;
        if (ASPExcludedApplication(identifier, name)) continue;
        [result addObject:@{@"identifier": identifier,
            @"title": [name length] ? name : identifier}];
    }
    return [result sortedArrayUsingComparator:^NSComparisonResult(NSDictionary *left, NSDictionary *right) {
        return [left[@"title"] localizedCaseInsensitiveCompare:right[@"title"]];
    }];
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.tintColor = UIColor.systemTealColor;
}
- (void)viewWillAppear:(BOOL)animated {
    self.cachedValues = nil;
    [super viewWillAppear:animated];
    if (!self.avnApplicationIdentifier.length) {
        __weak AVNSettingsController *weakSelf = self;
        dispatch_async(dispatch_get_main_queue(), ^{
            AVNSettingsController *controller = weakSelf;
            if (!controller.viewIfLoaded.window || controller.avnApplicationIdentifier.length) return;
            controller->_specifiers = nil;
            [controller reloadSpecifiers];
        });
    }
}
- (NSArray *)specifiers {
    if (_specifiers) return _specifiers;
    NSMutableArray *rows = NSMutableArray.array;
    if (!self.avnApplicationIdentifier.length) {
        [rows addObject:[self section:@"AdVanish" note:@"Merry Christmas! We’re back. 🎄"]];
        [rows addObject:[self toggle:@"Enabled" feature:@"Enabled" symbol:@"power" initial:YES]];
        NSMutableArray *disabled = NSMutableArray.array;
        [rows addObject:[self section:@"Enabled apps" note:nil]];
        for (NSDictionary *app in self.avnInstalledApplications) {
            NSString *identifier = app[@"identifier"];
            NSString *key = [@"enabled-" stringByAppendingString:identifier];
            id stored = self.database[key];
            BOOL appEnabled = stored ? [stored boolValue] : YES;
            PSSpecifier *link = [PSSpecifier preferenceSpecifierNamed:app[@"title"] target:self
                set:NULL get:NULL detail:AVNSettingsController.class cell:PSLinkCell edit:Nil];
            [link setProperty:@YES forKey:@"isController"];
            [link setProperty:identifier forKey:@"AVNApplication"];
            NSMutableArray *group = appEnabled ? rows : disabled;
            [group addObject:link];
        }
        [rows addObject:[self section:@"Not enabled" note:nil]];
        [rows addObjectsFromArray:disabled];
    } else {
        BOOL defaultAutomatic = ![self.database[[self storageKey:@"ManualSkip"]] boolValue];
        [rows addObject:[self section:@"This app" note:@"Reopen the app after changing settings."]];
        [rows addObject:[self toggle:@"Enabled" feature:@"Enabled" symbol:@"power" initial:YES]];
        [rows addObject:[self section:@"Ad playback" note:nil]];
        [rows addObject:[self toggle:@"Automatic ads" feature:@"AutomaticAds" symbol:@"sparkles" initial:defaultAutomatic]];
        [rows addObject:[self toggle:@"Show manual button" feature:@"ManualSkip" symbol:@"hand.tap" initial:YES]];
        [rows addObject:[self section:@"Banners" note:@"Google AdMob and Ad Manager banners only."]];
        [rows addObject:[self toggle:@"Block ad banners" feature:@"BlockBanners" symbol:@"rectangle.slash" initial:NO]];
        [rows addObject:[self section:@"Video" note:@"Includes non-ad video in this app."]];
        [rows addObject:[self toggle:@"Speed up video" feature:@"SpeedUpVideo" symbol:@"play.rectangle" initial:YES]];
        [rows addObject:[self toggle:@"Force inline video" feature:@"ForceInline" symbol:@"rectangle.inset.filled" initial:NO]];
        [rows addObject:[self section:@"Ad countdowns" note:nil]];
        [rows addObject:[self toggle:@"Speed up countdowns" feature:@"CompressTimers" symbol:@"timer" initial:YES]];
        [rows addObject:[self toggle:@"Speed up playable ads" feature:@"AccelerateClock" symbol:@"speedometer" initial:YES]];
        [rows addObject:[self section:@"Completion" note:nil]];
        [rows addObject:[self toggle:@"Assist with playable ads" feature:@"AutoInteract" symbol:@"hand.point.up.left" initial:YES]];
        [rows addObject:[self toggle:@"Close completed ads" feature:@"AutoDismiss" symbol:@"xmark.circle" initial:YES]];
        [rows addObject:[self toggle:@"Block ad redirects" feature:@"BlockRedirects" symbol:@"arrow.up.forward.app" initial:YES]];
        [rows addObject:[self toggle:@"Hide App Store prompts" feature:@"HideAppStore" symbol:@"bag" initial:YES]];
    }
    _specifiers = rows;
    return _specifiers;
}
@end

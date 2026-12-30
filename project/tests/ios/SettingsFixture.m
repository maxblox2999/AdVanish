// Copyright (C) 2026 maxblox2999. See LICENSE and NOTICE.md.
#import <UIKit/UIKit.h>
#import "../../settings/AVNSettings.m"
#import "ASPStorePolicy.h"

static NSMutableArray *checks;
static BOOL finished;
static void record(NSString *failure) {
    if (finished) return;
    finished = YES;
    NSDictionary *report = @{@"passed": @(!failure), @"failure": failure ?: @"",
        @"checks": checks ?: @[], @"scope": @"Settings in the iOS Simulator with Preferences.framework"};
    NSData *data = [NSJSONSerialization dataWithJSONObject:report options:NSJSONWritingPrettyPrinted error:nil];
    [data writeToFile:[NSHomeDirectory() stringByAppendingPathComponent:@"Documents/result.json"] atomically:YES];
}
static void require(BOOL value, NSString *name) {
    if (!value) [NSException raise:@"FixtureFailure" format:@"%@", name];
    [checks addObject:name];
    NSData *progress = [NSJSONSerialization dataWithJSONObject:@{@"lastCheck": name, @"checks": checks} options:0 error:nil];
    [progress writeToFile:[NSHomeDirectory() stringByAppendingPathComponent:@"Documents/settings-progress.json"] atomically:YES];
}

@interface ThrowingProxy : NSObject
@end
@implementation ThrowingProxy
- (id)value { [NSException raise:@"Unavailable" format:@"Registry unavailable"]; return nil; }
- (NSInteger)primitive { return 1; }
@end

@interface ReentrantSettingsController : AVNSettingsController
@property (nonatomic) NSUInteger titleDepth;
@property (nonatomic, strong) NSDate *fixtureDate;
@property (nonatomic) NSUInteger confettiCount;
@end
@implementation ReentrantSettingsController
- (void)startConfetti {
    [super startConfetti];
    if (self.confetti) self.confettiCount++;
}
- (NSDate *)themeDate {
    return self.fixtureDate ?: [super themeDate];
}
- (void)setTitle:(NSString *)title {
    if (++self.titleDepth > 8) [NSException raise:@"FixtureFailure" format:@"Recursive title/specifier construction"];
    [self specifiers];
    [super setTitle:title];
    self.titleDepth -= 1;
}
- (NSArray<NSString *> *)preferencePaths {
    return @[[NSHomeDirectory() stringByAppendingPathComponent:@"Documents/preferences.plist"]];
}
- (NSArray *)avnInstalledApplications {
    return @[@{@"identifier": @"com.maxblox2999.fixture", @"title": @"Fixture game"}];
}
@end

static NSDate *localNoon(NSInteger year, NSInteger month, NSInteger day) {
    NSCalendar *calendar = [[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierGregorian];
    calendar.timeZone = NSTimeZone.localTimeZone;
    NSDateComponents *parts = [NSDateComponents new];
    parts.year = year;
    parts.month = month;
    parts.day = day;
    parts.hour = 12;
    return [calendar dateFromComponents:parts];
}

static void checkHolidays(void) {
    for (NSNumber *date in @[@101, @214, @317, @322, @401, @422, @504, @704, @1031, @1224, @1225, @1231]) {
        AVNHoliday *event = [AVNHoliday holidayOnDate:localNoon(2026, date.integerValue / 100, date.integerValue % 100)];
        require(event.day == date.integerValue && event.greeting.length && event.color &&
            [UIImage systemImageNamed:event.symbol], [NSString stringWithFormat:@"Theme for %@", date]);
    }
    require([AVNHoliday holidayOnDate:localNoon(2026, 11, 26)].day == 1100 &&
            [AVNHoliday holidayOnDate:localNoon(2027, 11, 25)].day == 1100 &&
            ![AVNHoliday holidayOnDate:localNoon(2026, 11, 19)], @"Thanksgiving follows the fourth Thursday");
    require(![AVNHoliday holidayOnDate:localNoon(2026, 12, 26)] &&
            ![AVNHoliday holidayOnDate:localNoon(2026, 3, 23)], @"Ordinary dates use standard Settings");
    AVNHoliday *summer = [AVNHoliday holidayOnDate:localNoon(2026, 6, 1)];
    require(summer.day == 600 && summer.greeting.length && [UIImage systemImageNamed:summer.symbol] &&
            ![AVNHoliday holidayOnDate:localNoon(2026, 5, 31)] &&
            ![AVNHoliday holidayOnDate:localNoon(2026, 9, 1)], @"Summer runs from June through August");
    [NSUserDefaults.standardUserDefaults removeObjectForKey:summer.preferenceKey];
    [summer markShown];
    require([AVNHoliday holidayOnDate:localNoon(2026, 7, 4)].day == 704 &&
            [AVNHoliday holidayOnDate:localNoon(2026, 7, 5)].wasShown &&
            [AVNHoliday holidayOnDate:localNoon(2026, 8, 31)].wasShown &&
            ![AVNHoliday holidayOnDate:localNoon(2027, 6, 1)].wasShown,
            @"July 4 keeps its theme without repeating the summer greeting");
    AVNHoliday *christmas = [AVNHoliday holidayOnDate:localNoon(2026, 12, 25)];
    [NSUserDefaults.standardUserDefaults removeObjectForKey:christmas.preferenceKey];
    [christmas markShown];
    require([AVNHoliday holidayOnDate:localNoon(2026, 12, 25)].wasShown &&
            ![AVNHoliday holidayOnDate:localNoon(2027, 12, 25)].wasShown,
            @"The Christmas greeting appears once per year");
}

@interface AVNSettingsFixtureDelegate : UIResponder <UIApplicationDelegate>
@property (nonatomic, strong) UIWindow *window;
@end
@implementation AVNSettingsFixtureDelegate
- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)options {
    checks = NSMutableArray.array;
    [NSFileManager.defaultManager removeItemAtPath:[NSHomeDirectory() stringByAppendingPathComponent:@"Documents/preferences.plist"] error:nil];
    @try {
        NSString *framework = [NSBundle bundleForClass:PSListController.class].bundlePath;
        require([framework containsString:@"/System/Library/PrivateFrameworks/Preferences.framework"],
            @"The controller uses Apple's real simulator Preferences framework");
        require(ASPApplicationHost(@"com.example.game", @"/private/var/containers/Bundle/Game.app"),
            @"User applications can host the runtime");
        require(!ASPApplicationHost(@"com.apple.springboard", @"/System/Library/CoreServices/SpringBoard.app") &&
            !ASPApplicationHost(@"com.apple.Preferences", @"/Applications/Preferences.app") &&
            !ASPApplicationHost(@"com.example.extension", @"/Game.app/PlugIns/Widget.appex"),
            @"System processes and extensions cannot host floating controls");
        require(ASPAppStoreURL([NSURL URLWithString:@"itms-apps://itunes.apple.com/app/id1"]) &&
            ASPAppStoreURL([NSURL URLWithString:@"https://apps.apple.com/app/id1"]) &&
            !ASPAppStoreURL([NSURL URLWithString:@"https://apps.apple.com.evil.test/app/id1"]) &&
            !ASPAppStoreURL([NSURL URLWithString:@"https://example.com"]),
            @"Store URL matching excludes ordinary and lookalike hosts");
        require(ASPExcludedApplication(@"com.spotify.client", @"Music") &&
            ASPExcludedApplication(@"com.supercell.clashroyale", @"Game") &&
            ASPExcludedApplication(@"com.apple.mobilemail", @"Mail") &&
            ASPExcludedApplication(@"unknown.identifier", @"WhatsApp"),
            @"Excluded apps match bundle identity and exact display names");
        require(!ASPExcludedApplication(@"com.example.game", @"Music puzzle") &&
            !ASPExcludedApplication(@"com.example.discordance", @"Discordance"),
            @"Unrelated games remain eligible");
        ThrowingProxy *proxy = [ThrowingProxy new];
        require(AVNSettingsObject(proxy, @"value") == nil, @"An unavailable registry getter is contained");
        require(AVNSettingsObject(proxy, @"primitive") == nil, @"Primitive private getters are never treated as object pointers");
        require(AVNSettingsObject(proxy, @"missing") == nil, @"Missing private selectors are handled");
        AVNSettingsController *real = [AVNSettingsController new];
        require(real.specifiers.count >= 3, @"The production root builds with the simulator app registry");
        require([real.specifiers isKindOfClass:NSMutableArray.class], @"Preferences receives a mutable row cache");

        checkHolidays();
        ReentrantSettingsController *root = [ReentrantSettingsController new];
        root.fixtureDate = localNoon(2026, 3, 22);
        AVNHoliday *birthday = [AVNHoliday holidayOnDate:root.fixtureDate];
        [NSUserDefaults.standardUserDefaults removeObjectForKey:birthday.preferenceKey];
        root.specifier = [PSSpecifier preferenceSpecifierNamed:@"AdVanish" target:nil set:NULL get:NULL detail:Nil cell:PSLinkCell edit:Nil];
        root.title = @"AdVanish";
        require(root.specifiers.count == 5, @"Reentrant title updates build root rows without recursion");
        self.window = [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
        UINavigationController *navigation = [[UINavigationController alloc] initWithRootViewController:root];
        self.window.rootViewController = navigation;
        [self.window makeKeyAndVisible];
        require(self.window.isKeyWindow, @"The Settings window becomes key");
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC), dispatch_get_main_queue(), ^{
            @try {
                [root.view layoutIfNeeded];
                require(root.isViewLoaded && root.view.window == self.window, @"The root Settings page opens and lays out");
                require([[root.specifiers.firstObject propertyForKey:@"footerText"] isEqual:@"It's the owner's birthday!"] &&
                    birthday.wasShown, @"March 22 displays the owner's birthday on the root screen");
                NSUInteger expectedBursts = UIAccessibilityIsReduceMotionEnabled() ? 0 : 1;
                require(root.confettiCount == expectedBursts, @"The birthday animation follows Reduce Motion");
                require(!root.confetti || (!root.confetti.userInteractionEnabled && root.confetti.accessibilityElementsHidden),
                    @"Confetti never intercepts touches or accessibility focus");
                root.fixtureDate = localNoon(2026, 3, 23);
                [root themeDateChanged:nil];
                require(!root.confetti && ![root.specifiers.firstObject propertyForKey:@"footerText"] &&
                    [root.view.tintColor isEqual:UIColor.systemTealColor], @"The next day restores the default appearance");
                root.fixtureDate = localNoon(2026, 3, 22);
                [root themeDateChanged:nil];
                require(root.confettiCount == expectedBursts && !root.confetti &&
                    ![root.specifiers.firstObject propertyForKey:@"footerText"] &&
                    [root.view.tintColor isEqual:UIColor.systemPurpleColor], @"Reopening keeps the theme without repeating the celebration");
                PSSpecifier *link = nil;
                for (PSSpecifier *row in root.specifiers) {
                    if ([row propertyForKey:@"AVNApplication"]) { link = row; break; }
                }
                require([[link propertyForKey:@"AVNApplication"] isEqual:@"com.maxblox2999.fixture"], @"App rows retain their bundle identifier");
                NSUInteger enabledSection = [root.specifiers indexOfObjectPassingTest:^BOOL(PSSpecifier *row, NSUInteger index, BOOL *stop) {
                    return [row.name isEqual:@"Enabled apps"];
                }];
                NSUInteger appIndex = [root.specifiers indexOfObject:link];
                require(enabledSection != NSNotFound && appIndex == enabledSection + 1 &&
                    [[root.specifiers.lastObject name] isEqual:@"Not enabled"],
                    @"An app with no stored key is listed as enabled");
                AVNSettingsController *child = [ReentrantSettingsController new];
                child.specifier = link;
                [navigation pushViewController:child animated:NO];
                [child.view layoutIfNeeded];
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC), dispatch_get_main_queue(), ^{
                @try {
                [child.view layoutIfNeeded];
                require(child.specifiers.count == 18, [NSString stringWithFormat:@"The app Settings page has every control (rows=%lu, app=%@)", (unsigned long)child.specifiers.count, child.avnApplicationIdentifier]);
                require(child.view.window == self.window, @"The app Settings page is attached to the window");
                NSMutableArray *groups = NSMutableArray.array;
                for (PSSpecifier *row in child.specifiers) {
                    if (![row propertyForKey:@"AVNKey"]) [groups addObject:row.name ?: @""];
                }
                require([groups isEqual:@[@"This app", @"Ad playback", @"Banners", @"Video", @"Ad countdowns", @"Completion"]], @"Per-app controls retain the categorized layout");

                PSSpecifier *banners = child.specifiers[6];
                require([[banners propertyForKey:@"AVNKey"] isEqual:@"com.maxblox2999.fixture-BlockBanners"] &&
                    ![[child valueForControl:banners] boolValue], @"Banner blocking is off by default and scoped to this app");
                [child changeValue:@YES forControl:banners];
                require([ASPApplicationPreferences(child.database, @"com.maxblox2999.fixture")[@"BlockBanners"] boolValue] &&
                    ![ASPApplicationPreferences(child.database, @"com.maxblox2999.other")[@"BlockBanners"] boolValue],
                    @"The banner switch enables only its selected app");
                PSSpecifier *enabled = child.specifiers[1];
                require([[enabled propertyForKey:@"AVNKey"] isEqual:@"enabled-com.maxblox2999.fixture"], @"Existing app-enabled preference keys are preserved");
                require([[child valueForControl:enabled] respondsToSelector:@selector(boolValue)], @"Switch values load without invalid dictionary access");
                [child changeValue:@YES forControl:enabled];
                PSSpecifier *automatic = child.specifiers[3];
                PSSpecifier *button = child.specifiers[4];
                [child changeValue:@YES forControl:button];
                require([child.database[@"com.maxblox2999.fixture-AutomaticAds"] isEqual:@YES],
                    @"Showing the button never changes the current automatic policy");
                PSSpecifier *store = child.specifiers.lastObject;
                require([[store propertyForKey:@"AVNKey"] isEqual:@"com.maxblox2999.fixture-HideAppStore"] &&
                    [[child valueForControl:store] boolValue], @"App Store hiding defaults on and uses an app-specific key");
                [child changeValue:@NO forControl:store];
                require(![child.database[@"com.maxblox2999.fixture-HideAppStore"] boolValue],
                    @"App Store hiding can be disabled separately");
                [child changeValue:@NO forControl:automatic];
                [child changeValue:@YES forControl:button];
                NSDictionary *saved = [NSDictionary dictionaryWithContentsOfFile:child.preferencePaths.firstObject];
                require([saved[@"enabled-com.maxblox2999.fixture"] boolValue], @"Enabling an app persists the runtime preference");
                require([saved[@"com.maxblox2999.fixture-AutomaticAds"] isEqual:@NO] &&
                    [saved[@"com.maxblox2999.fixture-ManualSkip"] isEqual:@YES], @"Showing the manual button preserves explicit manual mode");
                NSString *fallback = [NSHomeDirectory() stringByAppendingPathComponent:@"Documents/fallback.plist"];
                [@{@"fallback-enabled": @YES, @"com.maxblox2999.fixture-AutomaticAds": @YES} writeToFile:fallback atomically:YES];
                NSDictionary *merged = ASPReadPreferencesAtPaths(@[child.preferencePaths.firstObject, fallback]);
                require([merged[@"fallback-enabled"] boolValue] && [merged[@"com.maxblox2999.fixture-AutomaticAds"] isEqual:@NO],
                    @"Fallback preference keys survive while preferred values retain priority");
                NSDictionary *runtimeValues = ASPApplicationPreferences(merged, @"com.maxblox2999.fixture");
                require(ASPPreferenceFlag(runtimeValues, @"Enabled", YES) &&
                    ASPPreferenceFlag(runtimeValues, @"AppEnabled", NO), @"Jailbreak configuration resolves the master and app enable switches");
                require(!ASPAutomaticAdsEnabled(runtimeValues), @"Jailbreak configuration preserves explicit manual mode");
                require(!ASPAutomaticAdsEnabled(@{@"ManualSkip": @YES}) &&
                    ASPAutomaticAdsEnabled(@{}) && ASPAutomaticAdsEnabled(@{@"ManualSkip": @YES, @"AutomaticAds": @YES}),
                    @"Legacy button preferences and explicit automatic mode resolve consistently");
                require(ASPPreferenceFlag(ASPApplicationPreferences(@{}, @"com.maxblox2999.fixture"), @"AppEnabled", NO),
                    @"Apps stay enabled when no enable preference exists");
                require(!ASPPreferenceFlag(ASPApplicationPreferences(@{@"enabled-com.maxblox2999.fixture": @NO}, @"com.maxblox2999.fixture"), @"AppEnabled", YES),
                    @"An explicit disable preference still wins");
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC / 4), dispatch_get_main_queue(), ^{
                @try {
                [child.view layoutIfNeeded];
                require(child.specifiers.count == 18 && child.view.window == self.window, @"Saved switches reload without invalidating Settings rows");
                [navigation popViewControllerAnimated:NO];
                [root.view layoutIfNeeded];
                require(root.specifiers.count == 5, @"Returning to the root rebuilds a usable row cache");
                PSSpecifier *invalid = [PSSpecifier groupSpecifierWithName:@"Invalid"];
                [invalid setProperty:@YES forKey:@"AVNApplication"];
                child.specifier = invalid;
                require(child.avnApplicationIdentifier == nil, @"Malformed application metadata is ignored");
                NSDictionary *before = child.database.copy;
                [child changeValue:@YES forControl:invalid];
                require([before isEqualToDictionary:child.database] &&
                    [saved isEqualToDictionary:[NSDictionary dictionaryWithContentsOfFile:child.preferencePaths.firstObject]],
                    @"A switch without a key leaves preferences unchanged");
                record(nil);
                } @catch (NSException *exception) { record(exception.reason); }
                });
                } @catch (NSException *exception) { record(exception.reason); }
                });
            } @catch (NSException *exception) {
                record(exception.reason);
            }
        });
    } @catch (NSException *exception) {
        record(exception.reason);
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 20 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{ record(@"Settings fixture timed out"); });
    return YES;
}
@end
static void AVNSettingsException(NSException *exception) {
    record([NSString stringWithFormat:@"%@: %@\\n%@", exception.name, exception.reason, exception.callStackSymbols]);
}
int main(int argc, char **argv) {
    @autoreleasepool {
        checks = NSMutableArray.array;
        NSSetUncaughtExceptionHandler(AVNSettingsException);
        return UIApplicationMain(argc, argv, nil, NSStringFromClass(AVNSettingsFixtureDelegate.class));
    }
}

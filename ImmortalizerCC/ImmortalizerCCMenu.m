/* 
    Copyright (C) 2024  Serge Alagon

    This program is free software: you can redistribute it and/or modify
    it under the terms of the GNU General Public License as published by
    the Free Software Foundation, either version 3 of the License, or
    (at your option) any later version.

    This program is distributed in the hope that it will be useful,
    but WITHOUT ANY WARRANTY; without even the implied warranty of
    MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
    GNU General Public License for more details.

    You should have received a copy of the GNU General Public License
    along with this program.  If not, see <https://www.gnu.org/licenses/>. 
*/

#import "ImmortalizerCCMenu.h"
#import "../Localizer.h"
#import "../ImmortalizerListLock.h"

@implementation ImmortalizerCCUIMenuModuleViewController {
    int _updateToken;
    BOOL _observing;
}
- (void)refreshSelection {
    SBApplication *app = [(SpringBoard *)UIApplication.sharedApplication _accessibilityFrontMostApplication];
    NSUserDefaults *prefs = [[NSUserDefaults alloc] initWithSuiteName:@"com.sergy.immortalizer.prefs"];
    BOOL enabled = ![prefs objectForKey:@"isEnabled"] || [prefs boolForKey:@"isEnabled"];
    NSArray *apps = [NSUserDefaults.standardUserDefaults arrayForKey:@"ImmortalForegroundBundleIDs"];
    [self setSelected:enabled && app.bundleIdentifier.length && [apps containsObject:app.bundleIdentifier]];
}

- (instancetype)initWithNibName:(NSString *)name bundle:(NSBundle *)bundle {
    self = [super initWithNibName:name bundle:bundle];
    if (!self) return nil;
    __weak typeof(self) owner = self;
    _observing = notify_register_dispatch("com.sergy.immortalizer.updatecc", &_updateToken,
                                         dispatch_get_main_queue(), ^(int token) {
        [owner refreshSelection];
    }) == NOTIFY_STATUS_OK;
    UIImageSymbolConfiguration *config = [UIImageSymbolConfiguration configurationWithPointSize:30 weight:UIImageSymbolWeightRegular];
    self.glyphImage = [[UIImage systemImageNamed:@"hourglass.bottomhalf.fill"] imageByApplyingSymbolConfiguration:config];
    self.selectedGlyphImage = self.glyphImage;
    self.selectedGlyphColor = UIColor.blueColor;
    self.title = localizer(@"IMMORTALIZER_TITLE");
    return self;
}

- (void)dealloc {
    if (_observing) notify_cancel(_updateToken);
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self refreshSelection];
}

- (void)showMessage:(NSString *)message {
    if (!self.viewIfLoaded.window || self.presentedViewController) return;
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:localizer(@"IMMORTALIZER_TITLE")
        message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:localizer(@"OKAY") style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

// UI state is captured on main; disk-backed preferences are updated off-main with a nonblocking process lock.
- (void)changeMembershipFor:(SBApplication *)app key:(NSString *)key desired:(NSNumber *)desired {
    NSString *identifier = [app.bundleIdentifier copy];
    NSString *displayName = [app.displayName copy] ?: identifier;
    SBApplication *current = [(SpringBoard *)UIApplication.sharedApplication _accessibilityFrontMostApplication];
    if (!identifier.length || ![current.bundleIdentifier isEqual:identifier]) {
        [self refreshSelection];
        [self showMessage:localizer(@"IMMORTALIZER_CC_TOGGLE_FOOTER")];
        return;
    }
    NSUserDefaults *prefs = [[NSUserDefaults alloc] initWithSuiteName:@"com.sergy.immortalizer.prefs"];
    if ([prefs objectForKey:@"isEnabled"] && ![prefs boolForKey:@"isEnabled"]) {
        [self showMessage:localizer(@"IMMORTALIZER_CC_ON_FOOTER")];
        return;
    }

    NSNumber *requested = [desired copy];
    NSString *listKey = [key copy];
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        __block BOOL enabled = NO;
        BOOL changed = NO;
        BOOL ok = ImmortalizerUpdateAppList(listKey, ^BOOL(NSMutableArray<NSString *> *items) {
            BOOL contains = [items containsObject:identifier];
            enabled = requested ? requested.boolValue : !contains;
            if (enabled && !contains) [items addObject:identifier];
            if (!enabled) [items removeObject:identifier];
            return YES;
        }, &changed);

        dispatch_async(dispatch_get_main_queue(), ^{
            typeof(self) owner = weakSelf;
            if (!owner) return;
            if (!ok) {
                [owner refreshSelection];
                [owner showMessage:localizer(@"LIST_UPDATE_FAILED")];
                return;
            }
            [owner refreshSelection];
            if (!changed) return;

            notify_post("com.sergy.immortalizer.preferenceschanged");
            notify_post("com.sergy.immortalizer.updatecc");
            Immortalizer *engine = [objc_getClass("Immortalizer") sharedInstance];
            [engine updateAccessoryForBundle:identifier];
            if ([prefs objectForKey:@"isToastEnabled"] && ![prefs boolForKey:@"isToastEnabled"]) return;
            BOOL locking = [listKey isEqualToString:@"LockedBundleIDs"];
            NSString *message = locking ? (enabled ? localizer(@"JAILEDE") : localizer(@"RELEASED"))
                                        : (enabled ? localizer(@"IMMORTALIZED") : localizer(@"AT_REST"));
            NSString *symbol = locking ? (enabled ? @"lock.fill" : @"lock.open.fill")
                                       : (enabled ? @"hourglass.bottomhalf.fill" : @"arrow.uturn.left.circle.fill");
            [engine showToastWithTitle:displayName subtitle:message icon:[UIImage systemImageNamed:symbol] autoHide:3];
        });
    });
}

- (CGFloat)preferredExpandedContentWidth{
	return CCUIDefaultExpandedContentModuleWidth();
}
- (void)buttonTapped:(id)sender forEvent:(UIEvent *)event {
    SBApplication *app = [(SpringBoard *)UIApplication.sharedApplication _accessibilityFrontMostApplication];
    [self changeMembershipFor:app key:@"ImmortalForegroundBundleIDs" desired:nil];
}

- (BOOL)_canShowWhileLocked{
	return YES;
}

- (void)populateActions {
    [self removeAllActions];
    Immortalizer *immortalizer = [objc_getClass("Immortalizer") sharedInstance];
    NSArray *immortalBundleIDs = [[NSUserDefaults standardUserDefaults] arrayForKey:@"ImmortalForegroundBundleIDs"] ?: @[];
    SBApplication *frontMostApp = [(SpringBoard *)UIApplication.sharedApplication _accessibilityFrontMostApplication];
    NSUserDefaults *prefs = [[NSUserDefaults alloc] initWithSuiteName:@"com.sergy.immortalizer.prefs"];
    NSArray *lockedBundleIDs = [[NSUserDefaults standardUserDefaults] arrayForKey:@"LockedBundleIDs"] ?: @[];
    __block BOOL isToastEnabled = [prefs objectForKey:@"isToastEnabled"] ? [prefs boolForKey:@"isToastEnabled"] : YES;
    __block BOOL immortalizerStatus = [prefs objectForKey:@"isEnabled"] ? [prefs boolForKey:@"isEnabled"] : YES;
    NSString *frontBundleID = frontMostApp.bundleIdentifier;
    __block BOOL isFrontAppImmortalized = frontBundleID && [immortalBundleIDs containsObject:frontBundleID];
    __block BOOL isFrontAppLocked = frontBundleID && [lockedBundleIDs containsObject:frontBundleID];
    __block BOOL isFrontAppNotifEnabled = frontBundleID && [immortalizer isNotificationEnabledForBundleIdentifier:frontBundleID];
    __weak typeof(self) weakSelf = self;

    if (frontBundleID.length && immortalizerStatus) {
        [self addActionWithTitle:(isFrontAppImmortalized ? localizer(@"DISABLE_IMMORTAL_FOREGROUND") : localizer(@"ENABLE_IMMORTAL_FOREGROUND")) subtitle:[NSString stringWithFormat:(localizer(@"FOR_APPS")),  frontMostApp.displayName] glyph:[UIImage systemImageNamed:@"hourglass.bottomhalf.fill"] handler:^{
            dispatch_async(dispatch_get_main_queue(), ^{
                [weakSelf changeMembershipFor:frontMostApp key:@"ImmortalForegroundBundleIDs" desired:@(!isFrontAppImmortalized)];
            });
        }];

        [self addActionWithTitle:[NSString stringWithFormat:(isFrontAppLocked ? localizer(@"UNLOCK") : localizer(@"LOCK")), frontMostApp.displayName]
            subtitle:(isFrontAppLocked ? localizer(@"SWITCHER_CLOSE_FOOTER") : localizer(@"SWITCHER_LOCK_FOOTER"))
            glyph:[UIImage systemImageNamed:(isFrontAppLocked ? @"lock.open.fill" : @"lock.fill")] handler:^{
            dispatch_async(dispatch_get_main_queue(), ^{
                [weakSelf changeMembershipFor:frontMostApp key:@"LockedBundleIDs" desired:@(!isFrontAppLocked)];
            });
        }];

        [self addActionWithTitle:[NSString stringWithFormat:(isFrontAppNotifEnabled ? localizer(@"DISABLE_NOTIFICATION") : localizer(@"ENABLE_NOTIFICATION")), frontMostApp.displayName]
            subtitle:(isFrontAppNotifEnabled ? localizer(@"DISABLE_NOTIFICATION_FOOTER") : localizer(@"ENABLE_NOTIFICATION_FOOTER"))
            glyph:[UIImage systemImageNamed:(isFrontAppNotifEnabled ? @"bell.slash.fill" : @"bell.fill")] handler:^{
            dispatch_async(dispatch_get_main_queue(), ^{
                NSMutableArray *enabledAppNotifsList = [[immortalizer getNotificationEnabledApps] mutableCopy];
                if (!enabledAppNotifsList) enabledAppNotifsList = [NSMutableArray array];
                if (isFrontAppNotifEnabled) {
                    [enabledAppNotifsList removeObject:frontMostApp.bundleIdentifier];
                    if (isToastEnabled)
                        [immortalizer showToastWithTitle:frontMostApp.displayName subtitle:localizer(@"DISABLE") icon:[UIImage systemImageNamed:@"bell.slash.fill"] autoHide:3.0];
                    [prefs setObject:enabledAppNotifsList forKey:@"selectedApplications"];
                    [prefs synchronize];
                        notify_post("com.sergy.immortalizer.preferenceschanged.notifs");
                } else {
                    if (![enabledAppNotifsList containsObject:frontBundleID]) [enabledAppNotifsList addObject:frontBundleID];
                    if (isToastEnabled)
                        [immortalizer showToastWithTitle:frontMostApp.displayName subtitle:localizer(@"ENABLE") icon:[UIImage systemImageNamed:@"bell.fill"] autoHide:3.0];
                    [prefs setObject:enabledAppNotifsList forKey:@"selectedApplications"];
                    [prefs synchronize];
                    notify_post("com.sergy.immortalizer.preferenceschanged.notifs");
                }
            });
        }];   
    }

    if (immortalizerStatus && !frontMostApp)
        [self addActionWithTitle:localizer(@"NO_APP_OPEN")  subtitle:localizer(@"OPEN_APP_IMMORTALIZE")  glyph:[UIImage systemImageNamed:@"questionmark.circle.fill"] handler:^{}];

    [self addActionWithTitle:(immortalizerStatus ? localizer(@"DISABLE_TWEAK")  : localizer(@"ENABLE_TWEAK") ) subtitle:(immortalizerStatus ? localizer(@"DISABLE_FOOTER")  : localizer(@"ENABLE_FOOTER"))  glyph:[UIImage systemImageNamed:@"hammer.fill"] handler:^{
        dispatch_async(dispatch_get_main_queue(), ^{
            BOOL newStatus = !immortalizerStatus;
            [prefs setBool:newStatus forKey:@"isEnabled"];
            [prefs synchronize];
            notify_post("com.sergy.immortalizer.preferenceschanged");
        });

    }];
    [self addActionWithTitle:localizer(@"IMMORTALIZER_SETTINGS")  subtitle:localizer(@"IMMORTALIZER_SETTINGS_FOOTER") glyph:[UIImage systemImageNamed:@"gear"] handler:^{
        dispatch_async(dispatch_get_main_queue(), ^{
            NSURL *url = [NSURL URLWithString:@"prefs:root=Immortalizer"];
            [[UIApplication sharedApplication] _openURL:url];
        });
    }];

}

- (void)viewWillTransitionToSize:(CGSize)size withTransitionCoordinator:(id<UIViewControllerTransitionCoordinator>)coordinator{
	[super viewWillTransitionToSize:size withTransitionCoordinator:coordinator];
	
	[coordinator animateAlongsideTransition:^(id <UIViewControllerTransitionCoordinatorContext>context)
	{
		[self.view setNeedsLayout];
		[self.view layoutIfNeeded];
	} completion:nil];
}

-(BOOL)shouldBeginTransitionToExpandedContentModule{
    [self populateActions];
    return true;
}
@end

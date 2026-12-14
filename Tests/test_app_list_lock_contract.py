"""Check integration in source. These tests do not execute SpringBoard."""
from pathlib import Path
import plistlib
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]
cc = (ROOT/'ImmortalizerCC/ImmortalizerCCMenu.m').read_text()
cli = (ROOT/'ImmortalizerCLI/main.m').read_text()
tweak = (ROOT/'Tweak.xm').read_text()
h = (ROOT/'ImmortalizerListLock.h').read_text()


class ListWriters(unittest.TestCase):
    def test_shared_writers(self):
        for code in (cc, cli, tweak):
            self.assertEqual(code.count('ImmortalizerUpdateAppList('), 1)
            self.assertNotRegex(code, r'setObject:[^;]+forKey:@"(?:ImmortalForegroundBundleIDs|LockedBundleIDs)"')
            self.assertNotIn('save(Board,', code)
        self.assertEqual(h.count('CFPreferencesSetValue('), 1)
        self.assertIn('CFSTR("com.apple.springboard")', h)
        self.assertIn('isEqualToArray:next', h)
        self.assertIn('kCFPreferencesCurrentUser', h)
        self.assertIn('kCFPreferencesAnyHost', h)

    def test_fail_fast_release(self):
        self.assertIn('flock(fd, LOCK_EX | LOCK_NB)', h)
        self.assertNotIn('flock(fd, LOCK_EX)', h)
        self.assertLess(h.index('LOCK_NB'), h.index('return transaction()'))
        self.assertLess(h.index('@finally'), h.index('LOCK_UN'))
        self.assertIn('O_NOFOLLOW', h)
        self.assertIn('if (geteuid() != 0 || fchown(fd, mobile->pw_uid, mobile->pw_gid) != 0', h)
        self.assertIn('info.st_uid != mobile->pw_uid', h)
        self.assertNotIn('unlink(', h)

    def test_explicit_menu_intent(self):
        self.assertIn('desired:@(!isFrontAppImmortalized)', cc)
        self.assertIn('desired:@(!isFrontAppLocked)', cc)
        self.assertIn('desired:nil', cc)
        self.assertIn('requested ? requested.boolValue : !contains', cc)
        self.assertNotRegex(cc, r'\[(?:immortalBundleIDs|lockedBundleIDs) (?:addObject|removeObject)')
        self.assertIn('item.userInfo[@"enable"]', tweak)
        self.assertLess(tweak.index('if (!committed)'), tweak.index('openApplication:bundleID'))

    def test_control_center_does_preference_io_off_main(self):
        method = cc.split('- (void)changeMembershipFor:', 1)[1].split('\n- (CGFloat)', 1)[0]
        self.assertIn('dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0)', method)
        self.assertIn('dispatch_async(dispatch_get_main_queue()', method)
        self.assertIn('notify_post("com.sergy.immortalizer.preferenceschanged")', method)
        self.assertIn('notify_post("com.sergy.immortalizer.updatecc")', method)

    def test_old_strings_and_strict_new_ids(self):
        self.assertIn('isKindOfClass:NSString.class', h)
        self.assertIn('if (!validID(bundle))', cli)
        self.assertNotIn('validID(item)', cli)
        self.assertIn('for (NSString *app in apps) printID(app);', cli)
        self.assertIn('!enable) [next removeObject:bundle]', cli)
        self.assertIn('!changed', cli)
        self.assertNotIn('openApplication:', cli)

    def test_refresh_has_no_preference_writes(self):
        part = cli.split('!strcmp(argv[1], "refresh")', 1)[1].split('BOOL status =', 1)[0]
        self.assertIn('isMobile()', part)
        self.assertEqual(part.count('notify_post(Changed)'), 1)
        self.assertNotRegex(part, r'readValue\(|save\(|CFPreferences|UpdateAppList')
        for code in (cli, tweak):
            self.assertIn('"com.sergy.immortalizer.preferenceschanged"', code)
        self.assertIn('"com.sergy.immortalizer.updatecc"', tweak)

    def test_scope_and_identity(self):
        self.assertIn('getuid() != user->pw_uid', cli)
        self.assertIn('geteuid() != user->pw_uid', cli)
        self.assertIn('realpath(user->pw_dir, passwdHome)', cli)
        self.assertIn('strcmp(passwdHome, processHome) == 0', cli)
        expected = {'platform-application', 'com.apple.private.security.no-sandbox',
                    'com.apple.private.security.storage.AppBundles',
                    'com.apple.private.security.storage.AppDataContainers'}
        claims = plistlib.loads((ROOT/'ImmortalizerCLI/Resources/entitlements.plist').read_bytes())
        self.assertEqual(claims, dict.fromkeys(expected, True))
        for path in ['Makefile','ImmortalizerPrefs/Makefile','ImmortalizerCC/Makefile']:
            self.assertNotIn('CODESIGN_FLAGS', (ROOT/path).read_text())
        self.assertIn('immortalizer_CODESIGN_FLAGS = -SResources/entitlements.plist',
                      (ROOT/'ImmortalizerCLI/Makefile').read_text())
        self.assertIn('com.apple.springboard', (ROOT/'Immortalizer.plist').read_text())

    def test_no_unrelated_scene_changes(self):
        body = tweak.split('%hook FBScene\n',1)[1].split('%end',1)[0]
        self.assertIn('immortalizerEnabled && process', body)
        self.assertIn('[immortalBundleIDs containsObject:bundleIdentifier] && arg2 == nil', body)
        self.assertEqual(body.count('%orig'),1)
        self.assertEqual(tweak.count('%hook FBScene\n'),1)


if __name__ == '__main__':
    unittest.main()

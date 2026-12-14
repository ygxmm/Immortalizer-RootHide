// SPDX-License-Identifier: GPL-3.0-or-later
// Shared cross-process transaction contract for SpringBoard app lists.
#import <Foundation/Foundation.h>
#import <CoreFoundation/CoreFoundation.h>
#include <errno.h>
#include <fcntl.h>
#include <sys/file.h>
#include <sys/stat.h>
#include <unistd.h>
// Theos/hooks may run in SpringBoard as root, while the CLI is mobile. The lock is always mobile-owned; the app-list directory is writable by mobile, and root can safely chown a newly-created file.
#include <pwd.h>


static CFStringRef const ImmortalizerListPreferencesDomain = CFSTR("com.apple.springboard");
static const char ImmortalizerListLockPath[] = "/var/mobile/Library/Preferences/com.sergy.immortalizer.app-list.lock";

// The lock file is shared by SpringBoard/Control Center and the mobile CLI.
// Always synchronize the exact SpringBoard domain while holding the same flock;
// do not nest these transactions. Fail closed if lock or preferences I/O fails.
static inline BOOL ImmortalizerPerformAppListTransaction(BOOL (^transaction)(void)) {
    if (!transaction) return NO;

    int fd = open(ImmortalizerListLockPath, O_CREAT | O_RDWR | O_CLOEXEC | O_NOFOLLOW, S_IRUSR | S_IWUSR);
    if (fd < 0) return NO;
    struct passwd *mobile = getpwnam("mobile");
    struct stat info;
    if (!mobile || fstat(fd, &info) != 0 || !S_ISREG(info.st_mode) || info.st_nlink != 1) {
        close(fd);
        return NO;
    }
    if (info.st_uid != mobile->pw_uid) {
        // SpringBoard is normally root; make first-use ownership consistent for the mobile CLI.
        if (geteuid() != 0 || fchown(fd, mobile->pw_uid, mobile->pw_gid) != 0 || fstat(fd, &info) != 0 ||
            info.st_uid != mobile->pw_uid || !S_ISREG(info.st_mode) || info.st_nlink != 1) {
            close(fd);
            return NO;
        }
    }

    // UI callers must never wait for a different process to release this lock.
    if (flock(fd, LOCK_EX | LOCK_NB) != 0) {
        close(fd);
        return NO;
    }
    @try {
        if (!CFPreferencesSynchronize(ImmortalizerListPreferencesDomain,
                                      kCFPreferencesCurrentUser, kCFPreferencesAnyHost)) return NO;
        return transaction(); // The writer synchronizes before checking its readback.
    } @finally {
        (void)flock(fd, LOCK_UN);
        close(fd);
    }
}

// Mutate one SpringBoard app-list key from a fresh snapshot while serialized.
// The block returns NO to abort. A missing key is treated as an empty list;
// malformed values are rejected, never silently replaced. changedOut is true
// only after the changed list has been synchronized and read back successfully.
static inline BOOL ImmortalizerUpdateAppList(NSString *key,
                                              BOOL (^mutation)(NSMutableArray<NSString *> *apps),
                                              BOOL *changedOut) {
    if (changedOut) *changedOut = NO;
    if (![key isKindOfClass:NSString.class] || !key.length || !mutation) return NO;

    __block BOOL didWrite = NO;
    BOOL success = ImmortalizerPerformAppListTransaction(^BOOL{
        CFPropertyListRef raw = CFPreferencesCopyValue((__bridge CFStringRef)key,
                                                        ImmortalizerListPreferencesDomain,
                                                        kCFPreferencesCurrentUser,
                                                        kCFPreferencesAnyHost);
        id current = raw ? CFBridgingRelease(raw) : nil;
        if (current && ![current isKindOfClass:NSArray.class]) return NO;
        for (id item in (NSArray *)current) {
            if (![item isKindOfClass:NSString.class]) return NO;
        }

        NSArray<NSString *> *before = current ?: @[];
        NSMutableArray<NSString *> *next = [before mutableCopy];
        if (!mutation(next)) return NO;
        if ([before isEqualToArray:next]) return YES;

        CFPreferencesSetValue((__bridge CFStringRef)key,
                              (__bridge CFPropertyListRef)[next copy],
                              ImmortalizerListPreferencesDomain,
                              kCFPreferencesCurrentUser,
                              kCFPreferencesAnyHost);
        if (!CFPreferencesSynchronize(ImmortalizerListPreferencesDomain,
                                      kCFPreferencesCurrentUser,
                                      kCFPreferencesAnyHost)) return NO;

        CFPropertyListRef savedRaw = CFPreferencesCopyValue((__bridge CFStringRef)key,
                                                             ImmortalizerListPreferencesDomain,
                                                             kCFPreferencesCurrentUser,
                                                             kCFPreferencesAnyHost);
        id saved = savedRaw ? CFBridgingRelease(savedRaw) : nil;
        if (![saved isKindOfClass:NSArray.class] || ![saved isEqualToArray:next]) return NO;
        didWrite = YES;
        return YES;
    });
    if (success && changedOut) *changedOut = didWrite;
    return success;
}

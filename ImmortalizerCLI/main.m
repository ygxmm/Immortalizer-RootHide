// SPDX-License-Identifier: GPL-3.0-or-later
#import <Foundation/Foundation.h>
#import <CoreFoundation/CoreFoundation.h>
#include <notify.h>
#include <pwd.h>
#include <stdio.h>
#include <string.h>
#include <sys/param.h>
#include <unistd.h>
#import "../ImmortalizerListLock.h"

static NSString *const Board = @"com.apple.springboard";
static NSString *const Apps = @"ImmortalForegroundBundleIDs";
static NSString *const Suite = @"com.sergy.immortalizer.prefs";
static NSString *const Feature = @"isEnabled";
static const char Changed[] = "com.sergy.immortalizer.preferenceschanged";

enum { Usage = 2, WrongUser, ReadError, BadData, WriteError, NotifyError, LockError = 8 };

static int fail(int code, const char *reason) {
    fprintf(stderr, "错误 %d：%s\n", code, reason);
    return code;
}

static int help(void) {
    puts("Immortalizer 配置工具（请以 mobile 用户运行）\n"
         "用法\n"
         "  immortalizer help                     显示帮助\n"
         "  immortalizer status                   查看全局开关与名单数量\n"
         "  immortalizer list                     列出已配置的应用\n"
         "  immortalizer enable <bundle-id>       加入名单，不启动应用\n"
         "  immortalizer disable <bundle-id>      移出名单\n"
         "  immortalizer feature enable|disable   开启或关闭全局功能\n"
         "  immortalizer refresh                  重发刷新通知，不修改配置\n"
         "示例\n"
         "  immortalizer enable com.example.reader\n"
         "  immortalizer disable com.example.reader\n"
         "  immortalizer feature disable");
    return 0;
}

static BOOL isMobile(void) {
    struct passwd *user = getpwnam("mobile");
    if (!user || !user->pw_uid || !user->pw_dir ||
        getuid() != user->pw_uid || geteuid() != user->pw_uid ||
        ![NSUserName() isEqualToString:@"mobile"]) return NO;

    // RootHide may give the mobile process a jbroot-qualified CFFIXED_USER_HOME.
    // Compare resolved filesystem paths rather than their different logical spellings.
    char passwdHome[MAXPATHLEN], processHome[MAXPATHLEN];
    const char *configuredHome = [NSHomeDirectory() fileSystemRepresentation];
    return realpath(user->pw_dir, passwdHome) != NULL &&
           realpath(configuredHome, processHome) != NULL &&
           strcmp(passwdHome, processHome) == 0;
}

static BOOL validID(id value) {
    if (![value isKindOfClass:NSString.class]) return NO;
    NSString *name = value;
    if (!name.length || name.length > 255) return NO;
    NSString *pattern = @"\\A[A-Za-z0-9][A-Za-z0-9-]*(?:\\.[A-Za-z0-9][A-Za-z0-9-]*)+\\z";
    return [name rangeOfString:pattern options:NSRegularExpressionSearch].location != NSNotFound;
}

static BOOL validValue(NSString *key, id value) {
    if (!value) return YES;
    if ([key isEqualToString:Feature])
        return CFGetTypeID((__bridge CFTypeRef)value) == CFBooleanGetTypeID();
    if (![value isKindOfClass:NSArray.class]) return NO;
    for (id item in value) if (![item isKindOfClass:NSString.class]) return NO;
    return YES;
}

// 原样保留历史值，仅在展示时转义控制字符、反斜杠和非 ASCII 字符。
static void printID(NSString *name) {
    if (!name.length) {
        puts("\"\"");
        return;
    }
    for (NSUInteger i = 0; i < name.length; i++) {
        unichar c = [name characterAtIndex:i];
        if (c >= 0x21 && c <= 0x7e && c != '\\' && c != '"') putchar(c);
        else printf("\\u%04X", (unsigned int)c);
    }
    putchar('\n');
}

// NSUserDefaults 的单键写入对应指定域、当前用户、任意主机。
// 只读取指定键。显式域和具名 defaults 读到的有效值必须一致。
static int readValue(NSString *domain, NSString *key, id *out) {
    CFStringRef app = (__bridge CFStringRef)domain;
    if (!CFPreferencesSynchronize(app, kCFPreferencesCurrentUser, kCFPreferencesAnyHost))
        return ReadError;
    NSDictionary *snapshot = CFBridgingRelease(CFPreferencesCopyMultiple(
        (__bridge CFArrayRef)@[key], app, kCFPreferencesCurrentUser, kCFPreferencesAnyHost));
    NSUserDefaults *defaults = [[NSUserDefaults alloc] initWithSuiteName:domain];
    if (!snapshot || !defaults || [defaults objectIsForcedForKey:key]) return ReadError;
    id raw = snapshot[key], effective = [defaults objectForKey:key];
    if (!validValue(key, raw) || !validValue(key, effective)) return BadData;
    if (raw != effective && ![raw isEqual:effective]) return ReadError;
    *out = raw;
    return 0;
}

static int save(NSString *domain, NSString *key, id before, id after) {
    id current = nil;
    if (readValue(domain, key, &current) || (current != before && ![current isEqual:before]))
        return fail(ReadError, "偏好读取失败或已发生变化，未写入。请重新查询。");
    CFPreferencesSetValue((__bridge CFStringRef)key, (__bridge CFPropertyListRef)after,
                          (__bridge CFStringRef)domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
    // readValue 先同步同一域，再逐键读回。写后失败时不可盲目回滚。
    id result = nil;
    if (readValue(domain, key, &result) || ![after isEqual:result])
        return fail(WriteError, "写后同步或读回失败，结果未确认，请重新查询。");
    if (notify_post(Changed) != NOTIFY_STATUS_OK)
        return fail(NotifyError, "配置已写入并读回，但刷新通知发送失败。");
    puts("配置已更新，已发送刷新通知。");
    return 0;
}

static int run(int argc, char **argv) {
    if (argc == 2 && !strcmp(argv[1], "help")) return help();
    if (argc == 2 && !strcmp(argv[1], "refresh")) {
        if (!isMobile()) return fail(WrongUser, "请在 mobile 用户的正常主目录环境运行。");
        if (notify_post(Changed) != NOTIFY_STATUS_OK)
            return fail(NotifyError, "刷新通知发送失败。");
        puts("已重发刷新通知。");
        return 0;
    }
    BOOL status = argc == 2 && !strcmp(argv[1], "status");
    BOOL list = argc == 2 && !strcmp(argv[1], "list");
    BOOL feature = argc == 3 && !strcmp(argv[1], "feature");
    const char *action = argc == 3 ? argv[feature ? 2 : 1] : "";
    BOOL enable = !strcmp(action, "enable");
    if (!status && !list && !enable && strcmp(action, "disable"))
        return fail(Usage, "命令或参数有误，请查看 immortalizer help。");
    NSString *bundle = nil;
    if (argc == 3 && !feature) {
        bundle = [NSString stringWithUTF8String:argv[2]];
        if (!validID(bundle)) return fail(Usage, "应用标识无效，例如 com.example.reader。");
    }
    if (!isMobile()) return fail(WrongUser, "请以 mobile 用户在其正常主目录环境运行。");

    id storedApps = nil, storedFeature = nil;
    int error = (status || list) ? readValue(Board, Apps, &storedApps) : 0;
    if (!error && (status || feature)) error = readValue(Suite, Feature, &storedFeature);
    if (error == BadData) return fail(error, "偏好格式异常，拒绝覆盖。");
    if (error) return fail(error, "偏好读取或同步失败、受管理或域不一致，未写入。");

    NSArray<NSString *> *apps = storedApps ?: @[];
    BOOL enabled = storedFeature ? [storedFeature boolValue] : YES;
    if (status) {
        printf("全局功能已%s，名单共 %lu 项。\n", enabled ? "开启" : "关闭", (unsigned long)apps.count);
    } else if (list) {
        if (!apps.count) puts("名单为空。");
        for (NSString *app in apps) printID(app);
    } else if (feature) {
        if (enable != enabled) return save(Suite, Feature, storedFeature, @(enable));
        puts("全局开关已是所需状态，未写入。");
    } else {
        BOOL changed = NO;
        __block int errorCode = LockError;
        BOOL ok = ImmortalizerUpdateAppList(Apps, ^BOOL(NSMutableArray<NSString *> *next) {
            id snapshot = nil;
            int validation = readValue(Board, Apps, &snapshot);
            if (validation || ![next isEqualToArray:(snapshot ?: @[])]) {
                errorCode = validation ?: ReadError;
                return NO;
            }
            if (enable && ![next containsObject:bundle]) [next addObject:bundle];
            if (!enable) [next removeObject:bundle];
            errorCode = WriteError;
            return YES;
        }, &changed);
        if (!ok) {
            if (errorCode == LockError) return fail(LockError, "名单锁、初始同步或名单格式检查失败，未写入。");
            if (errorCode == WriteError) return fail(WriteError, "名单写后确认失败，请重新查询。");
            return fail(errorCode, "名单读取或校验失败，未写入。");
        }
        if (!changed) {
            puts("名单已是所需状态，未写入。");
            return 0;
        }
        id finalList = nil;
        if (readValue(Board, Apps, &finalList) || [finalList containsObject:bundle] != enable)
            return fail(WriteError, "写后名单未确认或又发生了变化，请重新查询并刷新。");
        if (notify_post(Changed) != NOTIFY_STATUS_OK)
            return fail(NotifyError, "名单已写入，通知发送失败，请运行 immortalizer refresh。");
        puts("名单已更新，已发送刷新通知。");
    }
    return 0;
}

int main(int argc, char **argv) {
    @autoreleasepool {
        return run(argc, argv);
    }
}

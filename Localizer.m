#import "Localizer.h"
#import <roothide.h>

NSString *localizer(NSString *key) {
    NSString *bundlePath = jbroot(@"/Library/Application Support/Immortalizer.bundle");
    if (!bundlePath.length) return key;
    NSBundle *tweakBundle = [NSBundle bundleWithPath:bundlePath];
    if (!tweakBundle) return key;

    NSString *localizedString = [tweakBundle localizedStringForKey:key value:key table:nil];
    if ([localizedString isEqualToString:key]) {
        NSString *englishPath = [bundlePath stringByAppendingPathComponent:@"en.lproj"];
        NSBundle *englishBundle = [NSBundle bundleWithPath:englishPath];
        localizedString = [englishBundle localizedStringForKey:key value:key table:nil];
    }
    return localizedString ?: key;
}

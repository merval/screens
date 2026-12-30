#import "ScreensCompatibility.h"
#include <string.h>

// The source kernel works with the CPU renderer and Metal devices that lack dynamic libraries.
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
CIColorKernel *screensColorKernel(NSString *source) {
    return [CIColorKernel kernelWithString:source];
}

// A per-query authentication context cannot suppress prompts from file-based keychains.
// https://developer.apple.com/documentation/security/seckeychainsetuserinteractionallowed(_:)
OSStatus screensGetKeychainInteraction(Boolean *allowed) {
    return SecKeychainGetUserInteractionAllowed(allowed);
}

OSStatus screensSetKeychainInteraction(Boolean allowed) {
    return SecKeychainSetUserInteractionAllowed(allowed);
}

OSStatus screensCreateTestKeychain(const char *path, const char *password, SecKeychainRef *keychain) {
    return SecKeychainCreate(path, (UInt32)strlen(password), password, false, NULL, keychain);
}

OSStatus screensLockTestKeychain(SecKeychainRef keychain) {
    return SecKeychainLock(keychain);
}

void screensDeleteTestKeychain(SecKeychainRef keychain, const char *password) {
    SecKeychainUnlock(keychain, (UInt32)strlen(password), password, true);
    SecKeychainDelete(keychain);
}
#pragma clang diagnostic pop

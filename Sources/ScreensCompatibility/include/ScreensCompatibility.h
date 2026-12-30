#pragma once

#import <CoreImage/CoreImage.h>
#import <Security/Security.h>

CIColorKernel * _Nullable screensColorKernel(NSString * _Nonnull source);

OSStatus screensGetKeychainInteraction(Boolean * _Nonnull allowed);
OSStatus screensSetKeychainInteraction(Boolean allowed);

// The credential self-test uses a disposable file-based keychain.
OSStatus screensCreateTestKeychain(const char * _Nonnull path, const char * _Nonnull password,
                                   SecKeychainRef _Nullable * _Nonnull CF_RETURNS_RETAINED keychain);
OSStatus screensLockTestKeychain(SecKeychainRef _Nonnull keychain);
void screensDeleteTestKeychain(SecKeychainRef _Nonnull keychain, const char * _Nonnull password);

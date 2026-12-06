#pragma once
#import <Foundation/Foundation.h>
#import <Security/Security.h>

// App-scoped, non-synchronizable credentials. Never grants authorization itself.
static NSMutableDictionary* PTGKeychainQuery(){
    return [@{(__bridge id)kSecClass:(__bridge id)kSecClassGenericPassword,
              (__bridge id)kSecAttrService:@"PTG.License.v1",
              (__bridge id)kSecAttrAccount:@"activation",
              (__bridge id)kSecAttrSynchronizable:@NO} mutableCopy];
}
static OSStatus PTGReadCredentials(NSDictionary**record){
    *record=nil;
    NSMutableDictionary*q=PTGKeychainQuery();
    q[(__bridge id)kSecReturnData]=@YES;
    q[(__bridge id)kSecMatchLimit]=(__bridge id)kSecMatchLimitOne;
    CFTypeRef result=nullptr;
    OSStatus status=SecItemCopyMatching((__bridge CFDictionaryRef)q,&result);
    if(status!=errSecSuccess){if(result)CFRelease(result);return status;}
    id data=CFBridgingRelease(result);
    if(![data isKindOfClass:NSData.class])return errSecDecode;
    id parsed=[NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    if(![parsed isKindOfClass:NSDictionary.class])return errSecDecode;
    *record=parsed;
    return errSecSuccess;
}
static OSStatus PTGWriteCredentials(NSDictionary*record){
    NSData*data=[NSJSONSerialization dataWithJSONObject:record options:0 error:nil];
    if(!data)return errSecParam;
    NSMutableDictionary*q=PTGKeychainQuery();
    NSDictionary*values=@{(__bridge id)kSecValueData:data,
        (__bridge id)kSecAttrAccessible:(__bridge id)kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly};
    OSStatus status=SecItemUpdate((__bridge CFDictionaryRef)q,(__bridge CFDictionaryRef)values);
    if(status==errSecItemNotFound){
        [q addEntriesFromDictionary:values];
        status=SecItemAdd((__bridge CFDictionaryRef)q,nullptr);
        if(status==errSecDuplicateItem)
            status=SecItemUpdate((__bridge CFDictionaryRef)PTGKeychainQuery(),(__bridge CFDictionaryRef)values);
    }
    return status;
}

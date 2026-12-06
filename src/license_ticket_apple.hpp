#pragma once
#import <Foundation/Foundation.h>
#import <Security/Security.h>
#import <CommonCrypto/CommonDigest.h>
#include <mach/mach_time.h>
#include <algorithm>
#include <cmath>
#include <cstring>
#include <limits>
namespace vt::license {
// Count device sleep as well as foreground runtime; never use wall-clock changes
// to extend an already-issued grant.
inline double continuousSeconds(){
    static const double scale=[](){
        mach_timebase_info_data_t info{};
        if(mach_timebase_info(&info)!=KERN_SUCCESS||!info.denom)return std::numeric_limits<double>::quiet_NaN();
        return (double(info.numer)/double(info.denom))*1e-9;
    }();
    return double(mach_continuous_time())*scale;
}
struct Proof { bool valid=false; double ttl=0; NSDictionary* claims=nil; };
inline bool integer(id value,long long* out){
    if(![value isKindOfClass:NSNumber.class]||CFGetTypeID((__bridge CFTypeRef)value)==CFBooleanGetTypeID())return false;
    double x=[value doubleValue];if(!std::isfinite(x)||std::floor(x)!=x||std::fabs(x)>9007199254740991.)return false;
    *out=[value longLongValue];return true;
}
inline bool truth(id value){return value&&CFGetTypeID((__bridge CFTypeRef)value)==CFBooleanGetTypeID()&&[value boolValue];}
inline NSData* base64url(id input,NSUInteger max){
    if(![input isKindOfClass:NSString.class]||![input length]||[input length]>max)return nil;
    NSString*s=input;
    if([s rangeOfCharacterFromSet:[[NSCharacterSet characterSetWithCharactersInString:@"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"] invertedSet]].location!=NSNotFound||s.length%4==1)return nil;
    s=[[s stringByReplacingOccurrencesOfString:@"-" withString:@"+"]stringByReplacingOccurrencesOfString:@"_" withString:@"/"];
    while(s.length%4)s=[s stringByAppendingString:@"="];
    return [[NSData alloc]initWithBase64EncodedString:s options:0];
}
inline NSString* tokenHash(NSString* token){
    NSData*d=[token dataUsingEncoding:NSASCIIStringEncoding];if(!d)return nil;
    unsigned char digest[CC_SHA256_DIGEST_LENGTH];CC_SHA256(d.bytes,(CC_LONG)d.length,digest);
    NSMutableString*s=[NSMutableString stringWithCapacity:64];for(auto b:digest)[s appendFormat:@"%02x",b];return s;
}
inline Proof verify(NSDictionary* response,NSDictionary* request,NSString* token,NSData* publicDER,double wall){
    Proof out;
    if(!response||!request||!token||token.length<40||token.length>100||!publicDER.length||!std::isfinite(wall)||!truth(response[@"ok"]))return out;
    id error=response[@"error"];
    if(error&&error!=NSNull.null&&(![error isKindOfClass:NSString.class]||[(NSString*)error length]>0))return out;
    NSData*raw=base64url(response[@"ticket"],16384);NSData*signature=base64url(response[@"signature"],1024);
    if(!raw.length||signature.length!=384)return out;
    NSDictionary*attrs=@{(__bridge id)kSecAttrKeyType:(__bridge id)kSecAttrKeyTypeRSA,
        (__bridge id)kSecAttrKeyClass:(__bridge id)kSecAttrKeyClassPublic,(__bridge id)kSecAttrKeySizeInBits:@3072};
    SecKeyRef key=SecKeyCreateWithData((__bridge CFDataRef)publicDER,(__bridge CFDictionaryRef)attrs,nullptr);
    if(!key)return out;
    const char domain[]="keydesk-license-v1"; // sizeof includes the required NUL domain separator.
    NSMutableData*message=[NSMutableData dataWithBytes:domain length:sizeof(domain)];[message appendData:raw];
    bool signedOK=SecKeyIsAlgorithmSupported(key,kSecKeyOperationTypeVerify,kSecKeyAlgorithmRSASignatureMessagePSSSHA256)&&
        SecKeyVerifySignature(key,kSecKeyAlgorithmRSASignatureMessagePSSSHA256,(__bridge CFDataRef)message,(__bridge CFDataRef)signature,nullptr);
    CFRelease(key);if(!signedOK)return out;
    id parsed=[NSJSONSerialization JSONObjectWithData:raw options:0 error:nil];
    if(![parsed isKindOfClass:NSDictionary.class])return out;
    NSDictionary*c=parsed;long long schema=0,issued=0,until=0,protocol=0,license=0;
    if(!integer(c[@"schema"],&schema)||schema!=1||!truth(c[@"ok"])||
       !integer(c[@"issued_at"],&issued)||!integer(c[@"valid_until"],&until)||
       !integer(c[@"security_protocol"],&protocol)||protocol!=2||
       !integer(c[@"license_id"],&license)||license<=0)return out;
    auto equal=[&](NSString*field,id expected){return [c[field] isKindOfClass:NSString.class]&&[expected isKindOfClass:NSString.class]&&[c[field] isEqualToString:expected];};
    if(!equal(@"issuer",@"keydesk-license-v1")||!equal(@"product",@"@khongcogilakhongthe")||
       !equal(@"nonce",request[@"nonce"])||!equal(@"device_id",request[@"device_id"])||
       !equal(@"build_id",request[@"build_id"])||!equal(@"image_sha256",request[@"image_sha256"])||
       !equal(@"token_sha256",tokenHash(token)))return out;
    if(issued>wall+60||issued<wall-300||until<=wall||until<=issued)return out;
    double ttl=std::min(300.,until-wall);
    id expiry=c[@"expires_at"];
    if(expiry&&expiry!=NSNull.null){long long expires=0;if(!integer(expiry,&expires)||expires<=wall)return out;ttl=std::min(ttl,expires-wall);}
    if(!std::isfinite(ttl)||ttl<=0)return out;
    out.valid=true;out.ttl=ttl;out.claims=c;return out;
}
}

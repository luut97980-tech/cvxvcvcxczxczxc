#import <Foundation/Foundation.h>
#include "license_ticket_apple.hpp"
#include <cstdio>
int main(int argc,char**argv){@autoreleasepool{
 if(argc!=2)return 2;
 NSData*file=[NSData dataWithContentsOfFile:[NSString stringWithUTF8String:argv[1]]];
 NSDictionary*fixture=[NSJSONSerialization JSONObjectWithData:file options:0 error:nil];
 NSData*key=[[NSData alloc]initWithBase64EncodedString:fixture[@"public_der"] options:0];
 int failed=0;
 for(NSDictionary*c in fixture[@"cases"]){
  auto proof=vt::license::verify(c[@"response"],c[@"request"],c[@"token"],key,[c[@"wall"] doubleValue]);
  if(proof.valid!=[c[@"accept"] boolValue]){std::fprintf(stderr,"Mismatch: %s\n",[c[@"name"] UTF8String]);++failed;}
 }
 return failed?1:0;
}}

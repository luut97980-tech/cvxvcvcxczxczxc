#import <UIKit/UIKit.h>
#import <UIKit/UIGestureRecognizerSubclass.h>
#import <Metal/Metal.h>
#import <MetalKit/MetalKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#include "mobile_menu.hpp"
#include "floating_features.hpp"
#include "license_policy.hpp"
#include "license_ticket_apple.hpp"
#include "license_trust.hpp"
static_assert(vt::licenseTrust::configured,"Run python app.py export-ios-public on hosting; copy data/ios_license_public_key.der into source root before building.");
#include "license_keychain.hpp"
#include "game_backend.hpp"
#include "ios_build_guard.hpp"
#include "app_metadata_apple.hpp"
#include "generated_font.hpp"
#include "stealth.hpp"
#include <dlfcn.h>
#include <mach-o/dyld.h>
#include <mach-o/loader.h>
#include <sys/socket.h>
#include <netinet/in.h>
#include <arpa/inet.h>
#include <netdb.h>
#include <unistd.h>
#include <fcntl.h>
#include <sys/select.h>
#include <signal.h>
#include <sys/ucontext.h>
#include <cerrno>
#include <cstring>
#include <cstdio>
#include <cstdlib>
#include <memory>
#include <vector>
#include <algorithm>
#include "imgui_impl_metal.h"
#include <cfloat>
#include <cmath>
#include <limits>

// --- crash journal ---------------------------------------------------------
// stealth.hpp marks a breadcrumb before every step that touches a MethodInfo
// slot, a code page or a managed object header. If one of those faults, this
// handler writes the ring to Documents/vtmenu_crash.txt with write(2) and then
// re-raises with SIG_DFL, so iOS still writes its own .ips afterwards.
//
// SIGABRT is included on purpose: an uncaught C++ exception ends in abort() and
// that path is invisible to a SIGSEGV-only handler.
static char VTCrashPath[768]={0};
static volatile sig_atomic_t VTCrashBusy=0;
static char VTCrashAltStack[64*1024];

static void VTCrashResolvePath(){
    // Never write into $HOME/Documents (which is Unity's Application.persistentDataPath
    // and is scanned by game/anti-cheat file checks). Use $TMPDIR with a neutral Metal cache name.
    const char*tmp=getenv("TMPDIR");
    if(tmp&&tmp[0]){
        snprintf(VTCrashPath,sizeof(VTCrashPath),"%s/com.apple.mtk.pipeline.diag",tmp);
        return;
    }
    const char*home=getenv("HOME");
    if(home&&home[0]){
        snprintf(VTCrashPath,sizeof(VTCrashPath),"%s/Library/Caches/com.apple.mtk.pipeline.diag",home);
    }
}

// Async-signal-safe by construction: no allocation, no ObjC message send, no
// stdio. Only open/write/close/sigaction/raise, all on the POSIX safe list.
static void VTCrashHandler(int sig,siginfo_t*info,void*ctx){
    if(VTCrashBusy){
        signal(sig,SIG_DFL);
        raise(sig);
        return;
    }
    VTCrashBusy=1;
    std::uintptr_t pc=0,lr=0,sp=0;
    if(ctx){
        const auto*uc=static_cast<const ucontext_t*>(ctx);
        pc=static_cast<std::uintptr_t>(uc->uc_mcontext->__ss.__pc);
        lr=static_cast<std::uintptr_t>(uc->uc_mcontext->__ss.__lr);
        sp=static_cast<std::uintptr_t>(uc->uc_mcontext->__ss.__sp);
    }
    const std::uintptr_t far=info?reinterpret_cast<std::uintptr_t>(info->si_addr):0;
    if(VTCrashPath[0]){
        const int fd=open(VTCrashPath,O_WRONLY|O_CREAT|O_TRUNC,0600);
        if(fd>=0){
            static char report[24576];
            const std::size_t n=vt::ios::journal::formatReport(report,sizeof report,sig,pc,lr,far,sp);
            std::size_t off=0;
            while(off<n){
                const ssize_t w=write(fd,report+off,n-off);
                if(w<=0)break;
                off+=static_cast<std::size_t>(w);
            }
            close(fd);
        }
    }
    struct sigaction sa;
    memset(&sa,0,sizeof sa);
    sa.sa_handler=SIG_DFL;
    sigemptyset(&sa.sa_mask);
    sigaction(sig,&sa,nullptr);
    raise(sig);
}

static void VTInstallCrashJournal(){
    VTCrashResolvePath();
    // Alternate stack so a stack-overflow fault still reaches the handler.
    stack_t ss;
    memset(&ss,0,sizeof ss);
    ss.ss_sp=VTCrashAltStack;
    ss.ss_size=sizeof(VTCrashAltStack);
    ss.ss_flags=0;
    sigaltstack(&ss,nullptr);
    struct sigaction sa;
    memset(&sa,0,sizeof sa);
    sa.sa_sigaction=VTCrashHandler;
    sa.sa_flags=SA_SIGINFO|SA_ONSTACK|SA_RESETHAND;
    sigemptyset(&sa.sa_mask);
    const int signals[]={SIGSEGV,SIGBUS,SIGILL,SIGFPE,SIGTRAP,SIGABRT};
    for(int s:signals)sigaction(s,&sa,nullptr);
}

static NSData* VTCrashReadRaw(){
    if(!VTCrashPath[0])return nil;
    const int fd=open(VTCrashPath,O_RDONLY);
    if(fd<0)return nil;
    NSMutableData*data=[NSMutableData data];
    char buf[4096];
    ssize_t n=0;
    while((n=read(fd,buf,sizeof buf))>0)[data appendBytes:buf length:(NSUInteger)n];
    close(fd);
    return data.length>0?data:nil;
}

// Move the report aside so it is shown exactly once, while keeping the full
// text on disk for the user to pull with the Files app or a copy of the container.
static void VTCrashArchive(){
    if(!VTCrashPath[0])return;
    // Remove the temporary diagnostic file once read so no residual file remains on disk.
    unlink(VTCrashPath);
}

// Returns YES once the report is presented or there was nothing to present.
static BOOL VTShowCrashReportIfAny(){
    static BOOL presenting=NO;
    if(presenting)return NO;
    NSData*raw=VTCrashReadRaw();
    if(!raw)return YES;
    NSString*text=[[NSString alloc]initWithData:raw encoding:NSUTF8StringEncoding];
    if(!text||text.length==0){VTCrashArchive();return YES;}
    UIWindow*host=nil;
    for(UIScene*scene in UIApplication.sharedApplication.connectedScenes){
        if(![scene isKindOfClass:UIWindowScene.class])continue;
        for(UIWindow*w in ((UIWindowScene*)scene).windows){if(w.isKeyWindow){host=w;break;}}
        if(host)break;
    }
    UIViewController*root=host.rootViewController;
    while(root.presentedViewController)root=root.presentedViewController;
    if(!root)return NO;
    presenting=YES;
    NSString*shown=text.length>2600?
        [[text substringToIndex:2600] stringByAppendingString:@"\n… (đầy đủ trong Documents/vtmenu_crash.txt)"]:text;
    UIAlertController*alert=[UIAlertController alertControllerWithTitle:@"VTMenu — lần chạy trước bị văng"
                                                              message:shown
                                                       preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Chép toàn bộ" style:UIAlertActionStyleDefault handler:^(UIAlertAction*a){
        UIPasteboard.generalPasteboard.string=text;
        VTCrashArchive();
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Đóng" style:UIAlertActionStyleCancel handler:^(UIAlertAction*a){
        VTCrashArchive();
    }]];
    [root presentViewController:alert animated:YES completion:nil];
    return YES;
}

@interface NSBundle (NSBundleLookupCache)
-(NSString*)_nsb_cachedBundleIdentifier;
-(id)_nsb_cachedObjectForInfoKey:(NSString*)key;
-(NSDictionary<NSString*,id>*)_nsb_cachedInfoDictionary;
@end

static NSString* VTTargetBundleIdentifier(NSString* currentId){
    if(currentId && [currentId rangeOfString:@"haegin" options:NSCaseInsensitiveSearch].location != NSNotFound){
        return @"com.haegin.playtogether";
    }
    return @"com.vng.playtogether";
}

@implementation NSBundle (NSBundleLookupCache)
-(NSString*)_nsb_cachedBundleIdentifier{
    if(self==NSBundle.mainBundle){
        NSString* orig = [self _nsb_cachedBundleIdentifier];
        return VTTargetBundleIdentifier(orig);
    }
    return [self _nsb_cachedBundleIdentifier];
}
-(id)_nsb_cachedObjectForInfoKey:(NSString*)key{
    if(self==NSBundle.mainBundle&&[key isKindOfClass:NSString.class]){
        if([key isEqualToString:@"CFBundleIdentifier"])return [self bundleIdentifier];
        if([key isEqualToString:@"NSAppTransportSecurity"])return @{@"NSAllowsArbitraryLoads":@YES};
    }
    return [self _nsb_cachedObjectForInfoKey:key];
}
-(NSDictionary<NSString*,id>*)_nsb_cachedInfoDictionary{
    NSDictionary<NSString*,id>*dict=[self _nsb_cachedInfoDictionary];
    if(self==NSBundle.mainBundle&&dict){
        id cur=dict[@"CFBundleIdentifier"];
        id ats=dict[@"NSAppTransportSecurity"];
        NSString* target=VTTargetBundleIdentifier([cur isKindOfClass:NSString.class] ? (NSString*)cur : nil);
        BOOL needBundle=![cur isKindOfClass:NSString.class]||![(NSString*)cur isEqualToString:target];
        BOOL needAts=![ats isKindOfClass:NSDictionary.class]||![ats[@"NSAllowsArbitraryLoads"] boolValue];
        if(needBundle||needAts){
            NSMutableDictionary<NSString*,id>*copy=[dict mutableCopy];
            copy[@"CFBundleIdentifier"]=target;
            copy[@"NSAppTransportSecurity"]=@{@"NSAllowsArbitraryLoads":@YES};
            return copy;
        }
    }
    return dict;
}
@end

static void VTSwizzleMethod(Class cls,SEL origSel,SEL swizSel){
    Method origMethod=class_getInstanceMethod(cls,origSel);
    Method swizMethod=class_getInstanceMethod(cls,swizSel);
    if(!origMethod||!swizMethod)return;
    if(class_addMethod(cls,origSel,method_getImplementation(swizMethod),method_getTypeEncoding(swizMethod))){
        class_replaceMethod(cls,swizSel,method_getImplementation(origMethod),method_getTypeEncoding(origMethod));
    }else{
        method_exchangeImplementations(origMethod,swizMethod);
    }
}

static void VTSpoofBundleIdentifier(){
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken,^{
        // Only swizzle NSBundle when the installed Info.plist uses a repack/custom
        // bundle identifier (e.g. "ptg.vng"). When the IPA keeps the official
        // "com.vng.playtogether" or "com.haegin.playtogether" bundle ID, leave
        // NSBundle completely unhooked so no Objective-C IMP points into VTMenu.dylib.
        const auto meta=vt::ios::readAppMetadata();
        const auto& obs=meta.disk.present?meta.disk:meta.bundle;
        if(obs.present &&
           (obs.bundle=="com.vng.playtogether" || obs.bundle=="com.haegin.playtogether")){
            return;
        }
        Class cls=NSBundle.class;
        VTSwizzleMethod(cls,@selector(bundleIdentifier),@selector(_nsb_cachedBundleIdentifier));
        VTSwizzleMethod(cls,@selector(objectForInfoDictionaryKey:),@selector(_nsb_cachedObjectForInfoKey:));
        VTSwizzleMethod(cls,@selector(infoDictionary),@selector(_nsb_cachedInfoDictionary));
        @try{
            CFBundleRef mainCF=CFBundleGetMainBundle();
            if(mainCF){
                CFDictionaryRef cfDict=CFBundleGetInfoDictionary(mainCF);
                if(cfDict){
                    NSDictionary*nsDict=(__bridge NSDictionary*)cfDict;
                    if([nsDict isKindOfClass:NSMutableDictionary.class]){
                        id cur=nsDict[@"CFBundleIdentifier"];
                        NSString* target=VTTargetBundleIdentifier([cur isKindOfClass:NSString.class]?(NSString*)cur:nil);
                        ((NSMutableDictionary*)nsDict)[@"CFBundleIdentifier"]=target;
                        ((NSMutableDictionary*)nsDict)[@"NSAppTransportSecurity"]=@{@"NSAllowsArbitraryLoads":@YES};
                    }
                }
            }
        }@catch(id){}
    });
}

static NSString* VTNormalizeLicenseKey(NSString*raw){
    if(!raw||raw.length==0)return @"";
    NSString*upper=raw.uppercaseString;
    upper=[upper stringByReplacingOccurrencesOfString:@"\u2010" withString:@"-"];
    upper=[upper stringByReplacingOccurrencesOfString:@"\u2011" withString:@"-"];
    upper=[upper stringByReplacingOccurrencesOfString:@"\u2012" withString:@"-"];
    upper=[upper stringByReplacingOccurrencesOfString:@"\u2013" withString:@"-"];
    upper=[upper stringByReplacingOccurrencesOfString:@"\u2014" withString:@"-"];
    upper=[upper stringByReplacingOccurrencesOfString:@"\u2015" withString:@"-"];
    upper=[upper stringByReplacingOccurrencesOfString:@"\u2212" withString:@"-"];

    NSRegularExpression*re=[NSRegularExpression regularExpressionWithPattern:@"(?<![A-Z0-9])[A-Z0-9]{3}-[0-9A-F]{8}-[0-9A-F]{8}-[0-9A-F]{8}-[0-9A-F]{8}(?![A-Z0-9])" options:0 error:nil];
    NSTextCheckingResult*match=[re firstMatchInString:upper options:0 range:NSMakeRange(0,upper.length)];
    if(match&&match.range.location!=NSNotFound){
        return [upper substringWithRange:match.range];
    }

    // Preserve the three-character prefix when pasting a compact or spaced key.
    NSRegularExpression*reCompact=[NSRegularExpression regularExpressionWithPattern:@"(?<![A-Z0-9])([A-Z0-9]{3})[\\s\\-_]*([0-9A-F]{8})[\\s\\-_]*([0-9A-F]{8})[\\s\\-_]*([0-9A-F]{8})[\\s\\-_]*([0-9A-F]{8})(?![A-Z0-9])" options:0 error:nil];
    NSTextCheckingResult*m2=[reCompact firstMatchInString:upper options:0 range:NSMakeRange(0,upper.length)];
    if(m2&&m2.numberOfRanges==6){
        return [NSString stringWithFormat:@"%@-%@-%@-%@-%@",
            [upper substringWithRange:[m2 rangeAtIndex:1]],
            [upper substringWithRange:[m2 rangeAtIndex:2]],
            [upper substringWithRange:[m2 rangeAtIndex:3]],
            [upper substringWithRange:[m2 rangeAtIndex:4]],
            [upper substringWithRange:[m2 rangeAtIndex:5]]];
    }

    NSMutableString*cleaned=[NSMutableString stringWithCapacity:upper.length];
    for(NSUInteger i=0;i<upper.length;i++){
        unichar c=[upper characterAtIndex:i];
        if((c>='0'&&c<='9')||(c>='A'&&c<='Z')||c=='-')[cleaned appendFormat:@"%C",c];
    }
    if(cleaned.length==32){
        BOOL allHex=YES;
        for(NSUInteger i=0;i<32;i++){
            unichar c=[cleaned characterAtIndex:i];
            if(!((c>='0'&&c<='9')||(c>='A'&&c<='F'))){allHex=NO;break;}
        }
        if(allHex){
            return [NSString stringWithFormat:@"KCT-%@-%@-%@-%@",
                [cleaned substringWithRange:NSMakeRange(0,8)],
                [cleaned substringWithRange:NSMakeRange(8,8)],
                [cleaned substringWithRange:NSMakeRange(16,8)],
                [cleaned substringWithRange:NSMakeRange(24,8)]];
        }
    }
    return cleaned;
}

static BOOL VTIsValidLicenseKeyFormat(NSString*key){
    if(!key||key.length!=39)return NO;
    NSRegularExpression*re=[NSRegularExpression regularExpressionWithPattern:@"^[A-Z0-9]{3}-[0-9A-F]{8}-[0-9A-F]{8}-[0-9A-F]{8}-[0-9A-F]{8}$" options:0 error:nil];
    return [re numberOfMatchesInString:key options:0 range:NSMakeRange(0,key.length)]==1;
}

// Direct POSIX TCP HTTP/1.1 client that completely bypasses iOS App Transport Security (ATS)
static NSData* VTHttpPostSocket(const char*host,const char*port,NSString*path,NSData*bodyData,NSInteger*outStatus,NSString**outErr){
    if(outStatus)*outStatus=0;
    if(outErr)*outErr=nil;
    struct addrinfo hints{};
    hints.ai_family=AF_UNSPEC;
    hints.ai_socktype=SOCK_STREAM;
    hints.ai_protocol=IPPROTO_TCP;
    struct addrinfo*res=nullptr;
    int gai=getaddrinfo(host,port,&hints,&res);
    if(gai!=0||!res){
        if(outErr)*outErr=[NSString stringWithFormat:@"DNS/Addr error (%d)",gai];
        return nil;
    }
    int sock=-1;
    for(struct addrinfo*p=res;p!=nullptr;p=p->ai_next){
        int s=socket(p->ai_family,p->ai_socktype,p->ai_protocol);
        if(s<0)continue;
        int one=1;
        setsockopt(s,SOL_SOCKET,SO_NOSIGPIPE,&one,sizeof(one));
        int flags=fcntl(s,F_GETFL,0);
        if(flags>=0)fcntl(s,F_SETFL,flags|O_NONBLOCK);
        int rc=connect(s,p->ai_addr,p->ai_addrlen);
        if(rc<0&&errno==EINPROGRESS){
            fd_set wfds;FD_ZERO(&wfds);FD_SET(s,&wfds);
            struct timeval tv{6,0};
            if(select(s+1,nullptr,&wfds,nullptr,&tv)>0){
                int soErr=0;socklen_t slen=sizeof(soErr);
                if(getsockopt(s,SOL_SOCKET,SO_ERROR,&soErr,&slen)==0&&soErr==0)rc=0;
            }
        }
        if(rc==0){
            if(flags>=0)fcntl(s,F_SETFL,flags);
            struct timeval tv{6,0};
            setsockopt(s,SOL_SOCKET,SO_SNDTIMEO,&tv,sizeof(tv));
            setsockopt(s,SOL_SOCKET,SO_RCVTIMEO,&tv,sizeof(tv));
            sock=s;
            break;
        }
        close(s);
    }
    freeaddrinfo(res);
    if(sock<0){
        if(outErr)*outErr=@"Không kết nối được máy chủ bản quyền";
        return nil;
    }

    NSString*header=[NSString stringWithFormat:
        @"POST %@ HTTP/1.1\r\n"
        @"Host: %s:%s\r\n"
        @"Content-Type: application/json\r\n"
        @"Accept: application/json\r\n"
        @"Content-Length: %lu\r\n"
        @"Connection: close\r\n\r\n",
        path,host,port,(unsigned long)bodyData.length];
    NSData*headerData=[header dataUsingEncoding:NSUTF8StringEncoding];
    NSMutableData*reqData=[NSMutableData dataWithCapacity:headerData.length+bodyData.length];
    [reqData appendData:headerData];
    [reqData appendData:bodyData];

    const uint8_t*bytes=(const uint8_t*)reqData.bytes;
    size_t total=reqData.length,sent=0;
    while(sent<total){
        ssize_t n=send(sock,bytes+sent,total-sent,0);
        if(n<=0){close(sock);if(outErr)*outErr=@"Lỗi gửi dữ liệu tới máy chủ";return nil;}
        sent+=(size_t)n;
    }

    NSMutableData*respData=[NSMutableData dataWithCapacity:2048];
    uint8_t buf[2048];
    while(respData.length<65536){
        ssize_t n=recv(sock,buf,sizeof(buf),0);
        if(n<=0)break;
        [respData appendBytes:buf length:(NSUInteger)n];
    }
    close(sock);
    if(respData.length<12){
        if(outErr)*outErr=@"Máy chủ không phản hồi";
        return nil;
    }

    const char*rawBytes=(const char*)respData.bytes;
    size_t rawLen=respData.length;
    const char*sep=nullptr;
    for(size_t i=0;i+3<rawLen;++i){
        if(rawBytes[i]=='\r'&&rawBytes[i+1]=='\n'&&rawBytes[i+2]=='\r'&&rawBytes[i+3]=='\n'){
            sep=rawBytes+i;break;
        }
    }
    if(!sep){
        if(outErr)*outErr=@"Phản hồi HTTP không hợp lệ";
        return nil;
    }
    int status=0;
    sscanf(rawBytes,"HTTP/%*d.%*d %d",&status);
    if(outStatus)*outStatus=status;
    size_t bodyOffset=(size_t)(sep-rawBytes)+4;
    if(bodyOffset>=rawLen)return [NSData data];
    return [NSData dataWithBytes:rawBytes+bodyOffset length:rawLen-bodyOffset];
}


static void VTLoadFloatingSettings(vt::ios::Model&model,id value){
    if(![value isKindOfClass:NSArray.class])return;
    NSArray*items=value;
    for(NSUInteger i=0;i<items.count&&i<vt::FeatureCount;++i){
        id item=items[i];if(![item isKindOfClass:NSDictionary.class])continue;
        id enabled=item[@"enabled"],x=item[@"x"],y=item[@"y"];
        if([enabled isKindOfClass:NSNumber.class])model.floatingEnabled[i]=[enabled boolValue];
        if([x isKindOfClass:NSNumber.class]&&[y isKindOfClass:NSNumber.class]){
            const double px=[x doubleValue],py=[y doubleValue];
            if(std::isfinite(px)&&std::isfinite(py))model.floatingPos[i]={float(px),float(py)};
        }
    }
}
static NSArray* VTFloatingSettings(const vt::ios::Model&model){
    NSMutableArray*items=[NSMutableArray arrayWithCapacity:vt::FeatureCount];
    for(int i=0;i<vt::FeatureCount;++i){ImVec2 p=model.floatingPos[i];
        if(!std::isfinite(p.x)||!std::isfinite(p.y))p={-1,-1};
        [items addObject:@{@"enabled":@(model.floatingEnabled[i]),@"x":@(p.x),@"y":@(p.y)}];
    }return items;
}

static NSString* VTCurrentMenuSHA256(){
    static NSString* value=nil;static dispatch_once_t once;
    dispatch_once(&once,^{
        Dl_info info{};
        if(!dladdr((const void*)&VTCurrentMenuSHA256,&info)||!info.dli_fname)return;
        NSFileHandle*file=[NSFileHandle fileHandleForReadingAtPath:[NSString stringWithUTF8String:info.dli_fname]];
        if(!file)return;
        @try{
            CC_SHA256_CTX ctx;CC_SHA256_Init(&ctx);
            for(;;){NSData*part=[file readDataOfLength:1024*1024];if(!part.length)break;CC_SHA256_Update(&ctx,part.bytes,(CC_LONG)part.length);}
            unsigned char digest[CC_SHA256_DIGEST_LENGTH];CC_SHA256_Final(digest,&ctx);
            NSMutableString*hex=[NSMutableString stringWithCapacity:64];for(auto b:digest)[hex appendFormat:@"%02x",b];value=hex;
        }@catch(NSException*exception){value=nil;}@finally{[file closeFile];}
    });
    return value;
}

static void VTHttpPostJson(NSString*path,NSDictionary*payload,void(^completion)(NSInteger status,NSDictionary*json,NSString*errMsg)){
    NSData*bodyData=[NSJSONSerialization dataWithJSONObject:payload options:0 error:nil];
    if(!bodyData){
        dispatch_async(dispatch_get_main_queue(),^{completion(0,nil,@"Lỗi tạo JSON");});
        return;
    }
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^{
        NSInteger sockStatus=0;
        NSString*sockErr=nil;
        NSData*respBody=VTHttpPostSocket("40.160.135.244","10005",path,bodyData,&sockStatus,&sockErr);
        if(respBody&&sockStatus>0){
            id parsed=[NSJSONSerialization JSONObjectWithData:respBody options:0 error:nil];
            NSDictionary*dict=[parsed isKindOfClass:NSDictionary.class]?(NSDictionary*)parsed:nil;
            dispatch_async(dispatch_get_main_queue(),^{
                completion(sockStatus,dict,nil);
            });
            return;
        }
        // Fallback to NSURLSession if direct socket did not connect (e.g. system HTTP proxy)
        NSURL*url=[NSURL URLWithString:[NSString stringWithFormat:@"http://40.160.135.244:10005%@",path]];
        NSMutableURLRequest*req=[NSMutableURLRequest requestWithURL:url cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:8.0];
        req.HTTPMethod=@"POST";
        [req setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
        req.HTTPBody=bodyData;
        NSURLSessionDataTask*task=[[NSURLSession sharedSession] dataTaskWithRequest:req completionHandler:^(NSData*data,NSURLResponse*response,NSError*error){
            dispatch_async(dispatch_get_main_queue(),^{
                if(error){
                    completion(0,nil,sockErr?sockErr:@"Không kết nối được máy chủ bản quyền");
                    return;
                }
                NSHTTPURLResponse*httpResp=(NSHTTPURLResponse*)response;
                id parsed=data?[NSJSONSerialization JSONObjectWithData:data options:0 error:nil]:nil;
                NSDictionary*dict=[parsed isKindOfClass:NSDictionary.class]?(NSDictionary*)parsed:nil;
                completion(httpResp.statusCode,dict,nil);
            });
        }];
        [task resume];
    });
}

static void* VTUnityHandle=nullptr;
static std::string VTGuardMessage,VTGuardDetails;
static bool VTGuardMayRetry=true;
static bool VTCheckBuild(){
    VTGuardMayRetry=true;
    const auto metadata=vt::ios::readAppMetadata();
    const auto& observed=metadata.disk.present?metadata.disk:metadata.bundle;
    const std::string source=metadata.disk.present?"installed Info.plist":(metadata.bundle.present?"NSBundle fallback":"metadata unavailable");
    VTGuardDetails=vt::ios::metadataReport(metadata)+"\nMetadata source: "+source;
    if(!observed.present){
        VTGuardMayRetry=true;
        VTGuardMessage="Waiting for app metadata";
        return false;
    }
    if(!vt::ios::bundleAccepted(observed.bundle)){
        VTGuardMayRetry=false;
        VTGuardMessage="App bundle mismatch: "+vt::ios::metadataLine("observed",observed);
        return false;
    }
    if(!vt::ios::matchesExpected(observed)){
        VTGuardMayRetry=false;
        VTGuardMessage="Unsupported version/build: "+vt::ios::metadataLine("observed",observed);
        return false;
    }
    for(uint32_t i=0;i<_dyld_image_count();++i){
        const char*name=_dyld_get_image_name(i);if(!name||!strstr(name,"/UnityFramework.framework/UnityFramework"))continue;
        const auto*h=reinterpret_cast<const mach_header_64*>(_dyld_get_image_header(i));
        if(!h||h->magic!=MH_MAGIC_64||h->cputype!=CPU_TYPE_ARM64||h->ncmds>4096||h->sizeofcmds>1048576){VTGuardMayRetry=false;VTGuardMessage="Invalid UnityFramework Mach-O header";return false;}
        const auto*base=reinterpret_cast<const unsigned char*>(h);const unsigned char*cmd=base+sizeof(*h),*end=cmd+h->sizeofcmds;
        std::string uuid;uint64_t textStart=0,textEnd=0;
        for(uint32_t j=0;j<h->ncmds;++j){
            if(cmd+sizeof(load_command)>end){VTGuardMayRetry=false;VTGuardMessage="Invalid Mach-O command table";return false;}
            const auto*lc=reinterpret_cast<const load_command*>(cmd);if(lc->cmdsize<sizeof(*lc)||cmd+lc->cmdsize>end){VTGuardMayRetry=false;VTGuardMessage="Invalid Mach-O command";return false;}
            if(lc->cmd==LC_UUID&&lc->cmdsize>=sizeof(uuid_command)){auto*u=reinterpret_cast<const uuid_command*>(cmd);char hex[33];for(int k=0;k<16;k++)snprintf(hex+k*2,3,"%02x",u->uuid[k]);uuid=hex;}
            if(lc->cmd==LC_SEGMENT_64&&lc->cmdsize>=sizeof(segment_command_64)){auto*seg=reinterpret_cast<const segment_command_64*>(cmd);if(strncmp(seg->segname,"__TEXT",16)==0){textStart=seg->vmaddr;textEnd=textStart+seg->vmsize;}}
            cmd+=lc->cmdsize;
        }
        VTGuardDetails+="\nUnityFramework UUID: "+uuid+"\nClient: "+std::string("VNG")+" "+observed.version+" ("+observed.build+")";
        const auto*profile=vt::ios::nativeProfile(observed.bundle);
        if(!profile||uuid!=profile->uuid){
            VTGuardMayRetry=false;VTGuardMessage="UnityFramework UUID mismatch: supply 2.34.1 framework for native audit";return false;
        }
        if(textStart!=0||textEnd==0||!vt::ios::verifyNativeSpans(*profile,textEnd,
            [&](std::uintptr_t rva,unsigned char*out,std::size_t size){std::memcpy(out,base+rva,size);return true;})){
            VTGuardMayRetry=false;VTGuardMessage="UnityFramework method bytes mismatch";return false;
        }
        if(!VTUnityHandle)VTUnityHandle=dlopen(name,RTLD_LAZY|RTLD_NOLOAD);
        if(!VTUnityHandle){VTGuardMessage="UnityFramework is not loaded";return false;}
        VTGuardMessage=std::string("Play Together VNG ")+observed.version+" ("+observed.build+") confirmed";
        return true;
    }
    VTGuardMessage="Waiting for UnityFramework (will retry)";return false;
}

@class MTKDisplayLinkObserver;
@class MTKOverlayContainerView;

// This factory never enters a UIWindow or participates in keyboard focus.
// Only its secure render canvas is installed in the overlay hierarchy.
@interface VTOverlayCanvasFactory : UITextField
@end
@implementation VTOverlayCanvasFactory
-(BOOL)canBecomeFirstResponder{return NO;}
-(BOOL)becomeFirstResponder{return NO;}
-(BOOL)canPerformAction:(SEL)action withSender:(id)sender{return NO;}
@end

static UIView* VTFindSecureCanvas(UIView*view,int depth){
    if(depth>4)return nil;
    for(UIView*child in view.subviews){
        NSString*name=NSStringFromClass(child.class);
        if([name isEqualToString:@"_UITextLayoutCanvasView"]||
           [name isEqualToString:@"_UITextFieldCanvasView"]||
           [name isEqualToString:@"_UITextFieldContentView"])return child;
        UIView*found=VTFindSecureCanvas(child,depth+1);
        if(found)return found;
    }
    return nil;
}

@interface MTKRenderSurfaceView : MTKView
@property(nonatomic,weak) id touchOwner;
@end

@interface MTKOverlayContainerView : UIView
@property(nonatomic,weak) MTKDisplayLinkObserver* menuController;
@end

// Plain NSObject controller (not a UIViewController) so its overlay view is a
// pure UIView with no _viewDelegate. This prevents UIViewControllerHierarchyInconsistency
// without creating any extra UIWindow that would interfere with PassSDK/login flows.
@interface MTKDisplayLinkObserver : NSObject<MTKViewDelegate> {
    ImGuiContext* _context;
    vt::ios::Model _model;
    vt::ios::Actions _actions;
    std::unique_ptr<vt::ios::GameBackend> _backend;
    CFTimeInterval _nextMonitorReport;
    BOOL _monitorInFlight;
    UITouch* _primaryTouch;
    CGPoint _touchStart,_touchPrevious;
    CGFloat _touchMaxDistance;
    BOOL _panning;
    BOOL _draggingWindow;
    int _floatingTouchFeature;
    vt::license::Session _licenseSession;
    NSString* _licenseDeviceID;
    BOOL _keychainReady;
    CFTimeInterval _lastFrame,_nextBuildCheck,_resumeAfter,_nextLicenseCheck;
    CGSize _lastLayoutSize;
    BOOL _isScreenCaptured;
    VTOverlayCanvasFactory* _captureFactory;
    UIView* _captureCanvas;
    NSArray<NSLayoutConstraint*>* _overlayConstraints;
    BOOL _keyAlertShowing;
    BOOL _activatingKey;
    uint64_t _frameCounter;
    uint64_t _touchDownFrame;
    BOOL _pendingMouseUp;
    CGPoint _pendingMouseUpPos;
}
@property(nonatomic,strong) MTKOverlayContainerView* view;
@property(nonatomic,strong) MTKRenderSurfaceView* metalView;
@property(nonatomic,strong) id<MTLDevice> device;
@property(nonatomic,strong) id<MTLCommandQueue> commandQueue;
@property(nonatomic,readonly) BOOL keyAlertShowing;
-(instancetype)initWithFrame:(CGRect)frame;
-(NSURL*)settingsURL;
-(void)restoreSettings;
-(void)saveSettings;
-(void)setupView;
-(void)beginTouches:(NSSet<UITouch*>*)touches;
-(void)moveTouches:(NSSet<UITouch*>*)touches;
-(void)endTouches:(NSSet<UITouch*>*)touches cancelled:(BOOL)cancelled;
-(void)cancelMouse;
-(void)setRenderingActive:(BOOL)active;
-(BOOL)acceptsPoint:(CGPoint)point;
-(void)tryStartBackend:(CFTimeInterval)now;
-(void)handleLayoutChange:(CGSize)size;
-(void)setJumpHeld:(BOOL)held;
-(CGPoint)jumpButtonNormalizedCenter;
-(void)handleScreenCaptureChanged:(BOOL)captured;
-(void)updateAntiCaptureState;
-(NSString*)sha256Hex:(NSString*)input;
-(NSString*)randomHex64;
-(NSString*)deviceIdentifier;
-(BOOL)persistLicense;
-(void)revealMenu;
-(void)handleLicenseSuccessWithKey:(NSString*)cleanKey json:(NSDictionary*)json silent:(BOOL)silent;
-(void)handleLicenseFailureWithStatus:(NSInteger)status json:(NSDictionary*)json errMsg:(NSString*)errMsg;
-(void)requestLicenseKey:(NSString*)clean token:(NSString*)token silent:(BOOL)silent;
-(void)activateKeyString:(NSString*)rawKey;
-(void)checkOrActivateKey:(NSString*)key token:(NSString*)token;
-(void)promptKeyInputAlert;
@end

// One passive recognizer on the common game/overlay container.
@interface PTGRevealRecognizer : UITapGestureRecognizer <UIGestureRecognizerDelegate>
@property(nonatomic,weak) MTKDisplayLinkObserver* menuController;
@end
@implementation PTGRevealRecognizer
-(instancetype)init{
    self=[super initWithTarget:nil action:nil];
    if(self){
        self.numberOfTouchesRequired=2;
        self.numberOfTapsRequired=3;
        self.cancelsTouchesInView=NO;
        self.delaysTouchesBegan=NO;
        self.delaysTouchesEnded=NO;
        self.delegate=self;
        [self addTarget:self action:@selector(reveal:)];
    }
    return self;
}
-(void)reveal:(UITapGestureRecognizer*)recognizer{
    if(recognizer.state==UIGestureRecognizerStateRecognized)[self.menuController revealMenu];
}
-(BOOL)canPreventGestureRecognizer:(UIGestureRecognizer*)other{return NO;}
-(BOOL)canBePreventedByGestureRecognizer:(UIGestureRecognizer*)other{return NO;}
-(BOOL)gestureRecognizer:(UIGestureRecognizer*)gesture shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer*)other{return YES;}
@end

@interface PTGMenuTouchRecognizer : UIGestureRecognizer <UIGestureRecognizerDelegate>
@property(nonatomic,weak) MTKDisplayLinkObserver* menuController;
-(instancetype)initWithTarget:(id)target action:(SEL)action;
@end

@implementation PTGMenuTouchRecognizer {
    NSMutableSet<UITouch*>* _menuTouches;
}
-(instancetype)initWithTarget:(id)target action:(SEL)action{
    if(self=[super initWithTarget:target action:action]){
        self.cancelsTouchesInView=NO;
        self.delaysTouchesBegan=NO;
        self.delaysTouchesEnded=NO;
        self.delegate=self;
        _menuTouches=[NSMutableSet setWithCapacity:4];
    }
    return self;
}
-(instancetype)init{
    return [self initWithTarget:nil action:nil];
}
-(BOOL)canPreventGestureRecognizer:(UIGestureRecognizer*)preventedGestureRecognizer{return NO;}
-(BOOL)canBePreventedByGestureRecognizer:(UIGestureRecognizer*)preventingGestureRecognizer{return NO;}
-(BOOL)gestureRecognizer:(UIGestureRecognizer*)gestureRecognizer shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer*)otherGestureRecognizer{return YES;}

-(void)touchesBegan:(NSSet<UITouch*>*)touches withEvent:(UIEvent*)event{
    [super touchesBegan:touches withEvent:event];
    NSMutableSet<UITouch*>* forwardedMenuTouches=nil;
    for(UITouch*t in touches){
        if(self.menuController&&self.menuController.metalView){
            CGPoint menuPt=[t locationInView:self.menuController.metalView];
            if([self.menuController acceptsPoint:menuPt]){
                [_menuTouches addObject:t];
                if(t.view!=self.menuController.metalView){
                    if(!forwardedMenuTouches)forwardedMenuTouches=[NSMutableSet setWithCapacity:2];
                    [forwardedMenuTouches addObject:t];
                }
                continue;
            }
        }

    }
    if(forwardedMenuTouches.count>0){
        [self.menuController beginTouches:forwardedMenuTouches];
    }
}
-(void)touchesMoved:(NSSet<UITouch*>*)touches withEvent:(UIEvent*)event{
    [super touchesMoved:touches withEvent:event];
    NSMutableSet<UITouch*>* forwardedMenuTouches=nil;
    for(UITouch*t in touches){
        if([_menuTouches containsObject:t]){
            if(t.view!=self.menuController.metalView){
                if(!forwardedMenuTouches)forwardedMenuTouches=[NSMutableSet setWithCapacity:2];
                [forwardedMenuTouches addObject:t];
            }
            continue;
        }

    }
    if(forwardedMenuTouches.count>0){
        [self.menuController moveTouches:forwardedMenuTouches];
    }
}
-(void)touchesEnded:(NSSet<UITouch*>*)touches withEvent:(UIEvent*)event{
    [super touchesEnded:touches withEvent:event];
    NSMutableSet<UITouch*>* forwardedMenuTouches=nil;
    for(UITouch*t in touches){
        if([_menuTouches containsObject:t]){
            if(t.view!=self.menuController.metalView){
                if(!forwardedMenuTouches)forwardedMenuTouches=[NSMutableSet setWithCapacity:2];
                [forwardedMenuTouches addObject:t];
            }
            [_menuTouches removeObject:t];
        }
    }
    if(forwardedMenuTouches.count>0){
        [self.menuController endTouches:forwardedMenuTouches cancelled:NO];
    }
}
-(void)touchesCancelled:(NSSet<UITouch*>*)touches withEvent:(UIEvent*)event{
    [super touchesCancelled:touches withEvent:event];
    NSMutableSet<UITouch*>* forwardedMenuTouches=nil;
    for(UITouch*t in touches){
        if([_menuTouches containsObject:t]){
            if(t.view!=self.menuController.metalView){
                if(!forwardedMenuTouches)forwardedMenuTouches=[NSMutableSet setWithCapacity:2];
                [forwardedMenuTouches addObject:t];
            }
            [_menuTouches removeObject:t];
        }
    }
    if(forwardedMenuTouches.count>0){
        [self.menuController endTouches:forwardedMenuTouches cancelled:YES];
    }
}
-(void)reset{
    [super reset];
    [_menuTouches removeAllObjects];
}
@end

@implementation MTKOverlayContainerView
-(UIView*)hitTest:(CGPoint)point withEvent:(UIEvent*)event{
    if(self.hidden||self.alpha<.01||!self.userInteractionEnabled||![self pointInside:point withEvent:event]||!self.menuController.metalView)return nil;
    if(self.menuController.keyAlertShowing)return nil;
    CGPoint local=[self.menuController.metalView convertPoint:point fromView:self];
    if(![self.menuController acceptsPoint:local])return nil;
    return self.menuController.metalView;
}
-(void)layoutSubviews{
    [super layoutSubviews];
    [self.menuController handleLayoutChange:self.bounds.size];
}
@end

@implementation MTKRenderSurfaceView
-(void)touchesBegan:(NSSet<UITouch*>*)touches withEvent:(UIEvent*)event{[(MTKDisplayLinkObserver*)self.touchOwner beginTouches:touches];}
-(void)touchesMoved:(NSSet<UITouch*>*)touches withEvent:(UIEvent*)event{[(MTKDisplayLinkObserver*)self.touchOwner moveTouches:touches];}
-(void)touchesEnded:(NSSet<UITouch*>*)touches withEvent:(UIEvent*)event{[(MTKDisplayLinkObserver*)self.touchOwner endTouches:touches cancelled:NO];}
-(void)touchesCancelled:(NSSet<UITouch*>*)touches withEvent:(UIEvent*)event{[(MTKDisplayLinkObserver*)self.touchOwner endTouches:touches cancelled:YES];}
@end

@implementation MTKDisplayLinkObserver
-(BOOL)keyAlertShowing{return _keyAlertShowing;}
-(void)setJumpHeld:(BOOL)held{
    _model.jumpPressed=false; // removed feature; retained lifecycle compatibility
}
-(CGPoint)jumpButtonNormalizedCenter{
    return CGPointMake(_model.jumpButtonPos.x,_model.jumpButtonPos.y);
}
-(void)updateAntiCaptureState{
    // Never hide the physical display in response to a capture notification.
    // Canvas discovery is only a capability hint, not proof of stream exclusion.
    _model.captureProtectionUnavailable=_model.antiCapture&&!_captureCanvas;
    UIView*host=(_model.antiCapture&&_captureCanvas)?_captureCanvas:self.view;
    if(self.metalView&&self.metalView.superview!=host){
        [self cancelMouse];_primaryTouch=nil;_panning=NO;_draggingWindow=NO;
        if(_overlayConstraints)[NSLayoutConstraint deactivateConstraints:_overlayConstraints];
        [self.metalView removeFromSuperview];
        [host addSubview:self.metalView];
        UIView*g=self.view;
        _overlayConstraints=@[
            [self.metalView.leadingAnchor constraintEqualToAnchor:g.leadingAnchor],
            [self.metalView.trailingAnchor constraintEqualToAnchor:g.trailingAnchor],
            [self.metalView.topAnchor constraintEqualToAnchor:g.topAnchor],
            [self.metalView.bottomAnchor constraintEqualToAnchor:g.bottomAnchor]
        ];
        [NSLayoutConstraint activateConstraints:_overlayConstraints];
    }
    _captureCanvas.hidden=!_model.antiCapture;
    self.metalView.hidden=NO;
}
-(void)handleScreenCaptureChanged:(BOOL)captured{
    _isScreenCaptured=captured;
    [self updateAntiCaptureState];
}
-(NSString*)sha256Hex:(NSString*)input{
    const char*str=[input UTF8String];
    if(!str)str="";
    const uint8_t*data=reinterpret_cast<const uint8_t*>(str);
    size_t len=strlen(str);
    static const uint32_t K[64]={
        0x428a2f98u,0x71374491u,0xb5c0fbcfu,0xe9b5dba5u,0x3956c25bu,0x59f111f1u,0x923f82a4u,0xab1c5ed5u,
        0xd807aa98u,0x12835b01u,0x243185beu,0x550c7dc3u,0x72be5d74u,0x80deb1feu,0x9bdc06a7u,0xc19bf174u,
        0xe49b69c1u,0xefbe4786u,0x0fc19dc6u,0x240ca1ccu,0x2de92c6fu,0x4a7484aau,0x5cb0a9dcu,0x76f988dau,
        0x983e5152u,0xa831c66du,0xb00327c8u,0xbf597fc7u,0xc6e00bf3u,0xd5a79147u,0x06ca6351u,0x14292967u,
        0x27b70a85u,0x2e1b2138u,0x4d2c6dfc,0x53380d13u,0x650a7354u,0x766a0abbu,0x81c2c92eu,0x92722c85u,
        0xa2bfe8a1u,0xa81a664bu,0xc24b8b70u,0xc76c51a3u,0xd192e819u,0xd6990624u,0xf40e3585u,0x106aa070u,
        0x19a4c116u,0x1e376c08u,0x2748774cu,0x34b0bcb5u,0x391c0cb3u,0x4ed8aa4au,0x5b9cca4fu,0x682e6ff3u,
        0x748f82eeu,0x78a5636fu,0x84c87814u,0x8cc70208u,0x90befffau,0xa4506cebu,0xbef9a3f7u,0xc67178f2u
    };
    auto rotr=[](uint32_t x,uint32_t n)->uint32_t{return (x>>n)|(x<<(32u-n));};
    uint32_t H[8]={
        0x6a09e667u,0xbb67ae85u,0x3c6ef372u,0xa54ff53au,
        0x510e527fu,0x9b05688cu,0x1f83d9abu,0x5be0cd19u
    };
    size_t paddedLen=((len+9+63)/64)*64;
    std::vector<uint8_t> buf(paddedLen,0);
    if(len>0)memcpy(buf.data(),data,len);
    buf[len]=0x80;
    uint64_t bitLen=static_cast<uint64_t>(len)*8ull;
    for(int i=0;i<8;++i)buf[paddedLen-1-i]=static_cast<uint8_t>((bitLen>>(i*8))&0xffu);
    for(size_t off=0;off<paddedLen;off+=64){
        uint32_t W[64];
        for(int i=0;i<16;++i){
            W[i]=(uint32_t(buf[off+i*4])<<24)|(uint32_t(buf[off+i*4+1])<<16)|(uint32_t(buf[off+i*4+2])<<8)|uint32_t(buf[off+i*4+3]);
        }
        for(int i=16;i<64;++i){
            uint32_t s0=rotr(W[i-15],7)^rotr(W[i-15],18)^(W[i-15]>>3);
            uint32_t s1=rotr(W[i-2],17)^rotr(W[i-2],19)^(W[i-2]>>10);
            W[i]=W[i-16]+s0+W[i-7]+s1;
        }
        uint32_t a=H[0],b=H[1],c=H[2],d=H[3],e=H[4],f=H[5],g=H[6],h=H[7];
        for(int i=0;i<64;++i){
            uint32_t S1=rotr(e,6)^rotr(e,11)^rotr(e,25);
            uint32_t ch=(e&f)^((~e)&g);
            uint32_t temp1=h+S1+ch+K[i]+W[i];
            uint32_t S0=rotr(a,2)^rotr(a,13)^rotr(a,22);
            uint32_t maj=(a&b)^(a&c)^(b&c);
            uint32_t temp2=S0+maj;
            h=g;g=f;f=e;e=d+temp1;d=c;c=b;b=a;a=temp1+temp2;
        }
        H[0]+=a;H[1]+=b;H[2]+=c;H[3]+=d;H[4]+=e;H[5]+=f;H[6]+=g;H[7]+=h;
    }
    NSMutableString*hex=[NSMutableString stringWithCapacity:64];
    for(int i=0;i<8;++i)[hex appendFormat:@"%08x",H[i]];
    return hex;
}
-(NSString*)randomHex64{
    unsigned char bytes[32];
    arc4random_buf(bytes,sizeof(bytes));
    NSMutableString*hex=[NSMutableString stringWithCapacity:64];
    for(int i=0;i<32;i++)[hex appendFormat:@"%02x",bytes[i]];
    return hex;
}
-(NSString*)deviceIdentifier{
    if(!_keychainReady)return nil;
    if(_licenseDeviceID.length>0)return _licenseDeviceID;
    // Preserve the old device binding on migration, then retain it in Keychain.
    NSString*vendor=UIDevice.currentDevice.identifierForVendor.UUIDString;
    if(!vendor.length)vendor=NSUUID.UUID.UUIDString;
    _licenseDeviceID=[self sha256Hex:[NSString stringWithFormat:@"keydesk-device-v1:%@",vendor.lowercaseString]];
    if(![self persistLicense]){_licenseDeviceID=nil;return nil;}
    return _licenseDeviceID;
}
-(BOOL)persistLicense{
    if(!_keychainReady)return NO;
    NSDictionary*record=@{@"device_id":_licenseDeviceID?:@"",
        @"key":[NSString stringWithUTF8String:_model.license.key.c_str()],
        @"token":[NSString stringWithUTF8String:_model.license.token.c_str()]};
    OSStatus status=PTGWriteCredentials(record);
    if(status!=errSecSuccess){
        _model.status=[NSString stringWithFormat:@"Không lưu được Keychain (%d); có thể cần nhập lại key",(int)status].UTF8String;
        return NO;
    }
    return YES;
}
-(void)revealMenu{
    if(_keyAlertShowing||UIApplication.sharedApplication.applicationState!=UIApplicationStateActive)return;
    [self cancelMouse];
    _model.visible=true;
    _model.suppressActions=false;
    _model.showDetails=false;
}
-(void)promptKeyInputAlert{
    if(_keyAlertShowing)return;
    [self cancelMouse];
    _primaryTouch=nil;_panning=NO;_draggingWindow=NO;
    __weak MTKDisplayLinkObserver*weakSelf=self;
    dispatch_async(dispatch_get_main_queue(),^{
        MTKDisplayLinkObserver*strong=weakSelf;
        if(!strong||strong->_keyAlertShowing)return;
        UIWindow*hostWin=strong.view.window;
        if(!hostWin){
            for(UIScene*scene in UIApplication.sharedApplication.connectedScenes){
                if(![scene isKindOfClass:UIWindowScene.class])continue;
                for(UIWindow*w in ((UIWindowScene*)scene).windows){
                    if(w.isKeyWindow){hostWin=w;break;}
                }
                if(hostWin)break;
            }
        }
        UIViewController*topVC=hostWin.rootViewController;
        while(topVC.presentedViewController&&!topVC.presentedViewController.isBeingDismissed){
            topVC=topVC.presentedViewController;
        }
        if(!topVC||[topVC isKindOfClass:UIAlertController.class])return;

        strong->_keyAlertShowing=YES;
        UIAlertController*alert=[UIAlertController alertControllerWithTitle:@"Nhập Key Bản Quyền"
                                                                    message:@"Nhập hoặc dán mã Key ABC-XXXXXXXX-XXXXXXXX-XXXXXXXX-XXXXXXXX"
                                                             preferredStyle:UIAlertControllerStyleAlert];
        [alert addTextFieldWithConfigurationHandler:^(UITextField*textField){
            MTKDisplayLinkObserver*s=weakSelf;
            textField.placeholder=@"ABC-XXXXXXXX-XXXXXXXX-XXXXXXXX-XXXXXXXX";
            textField.autocapitalizationType=UITextAutocapitalizationTypeAllCharacters;
            textField.autocorrectionType=UITextAutocorrectionTypeNo;
            textField.clearButtonMode=UITextFieldViewModeWhileEditing;
            if(s&&s->_model.keyInput[0]!='\0'){
                textField.text=[NSString stringWithUTF8String:s->_model.keyInput];
            }else{
                NSString*clip=VTNormalizeLicenseKey(UIPasteboard.generalPasteboard.string);
                if(VTIsValidLicenseKeyFormat(clip)){
                    textField.text=clip;
                }
            }
        }];
        [alert addAction:[UIAlertAction actionWithTitle:@"Dán & Kích hoạt" style:UIAlertActionStyleDefault handler:^(UIAlertAction*action){
            MTKDisplayLinkObserver*s=weakSelf;
            if(!s)return;
            s->_keyAlertShowing=NO;
            NSString*entered=alert.textFields.firstObject.text;
            NSString*clip=UIPasteboard.generalPasteboard.string;
            NSString*candidate=(clip&&clip.length>0)?clip:entered;
            [s activateKeyString:candidate];
        }]];
        [alert addAction:[UIAlertAction actionWithTitle:@"Kích hoạt" style:UIAlertActionStyleDefault handler:^(UIAlertAction*action){
            MTKDisplayLinkObserver*s=weakSelf;
            if(!s)return;
            s->_keyAlertShowing=NO;
            NSString*entered=alert.textFields.firstObject.text;
            [s activateKeyString:entered];
        }]];
        [alert addAction:[UIAlertAction actionWithTitle:@"Hủy" style:UIAlertActionStyleCancel handler:^(UIAlertAction*action){
            MTKDisplayLinkObserver*s=weakSelf;
            if(s)s->_keyAlertShowing=NO;
        }]];
        [topVC presentViewController:alert animated:YES completion:nil];
    });
}
-(void)handleLicenseSuccessWithKey:(NSString*)cleanKey json:(NSDictionary*)json silent:(BOOL)silent{
    _activatingKey=NO;
    if(!_licenseSession.valid(vt::license::continuousSeconds()))return;
    _model.license.valid=true;
    _model.license.key=cleanKey.UTF8String;
    strncpy(_model.keyInput,cleanKey.UTF8String,sizeof(_model.keyInput)-1);
    _model.keyInput[sizeof(_model.keyInput)-1]='\0';
    if([json[@"token"] isKindOfClass:NSString.class])_model.license.token=[json[@"token"] UTF8String];
    if([json[@"expires_at"] isKindOfClass:NSNumber.class])_model.license.expiresAt=[json[@"expires_at"] longLongValue];
    if([json[@"remaining_seconds"] isKindOfClass:NSNumber.class]){
        _model.license.remainingSeconds=[json[@"remaining_seconds"] longLongValue];
        long long rem=_model.license.remainingSeconds;
        long days=(long)(rem/86400);
        long hours=(long)((rem%86400)/3600);
        long mins=(long)((rem%3600)/60);
        if(days>0)_model.license.statusText=[NSString stringWithFormat:@"Key Hợp Lệ • Còn %ld ngày %ld giờ",days,hours].UTF8String;
        else _model.license.statusText=[NSString stringWithFormat:@"Key Hợp Lệ • Còn %ld giờ %ld phút",hours,mins].UTF8String;
    }else if(_model.license.statusText.empty()||!silent){
        _model.license.statusText="Key Hợp Lệ • Đang hoạt động";
    }
    if(!silent){
        _model.toast="Đã kích hoạt Key thành công!";
        _model.toastUntil=_model.time+2.5;
    }
    _nextLicenseCheck=CACurrentMediaTime()+120.0;
    if([self persistLicense])[self saveSettings];
}
-(void)handleLicenseFailureWithStatus:(NSInteger)status json:(NSDictionary*)json errMsg:(NSString*)errMsg{
    _activatingKey=NO;
    _licenseSession.revoke();
    _nextLicenseCheck=std::numeric_limits<double>::infinity();
    _model.license.token.clear();
    _model.license.valid=false;
    for(int i=0;i<vt::FeatureCount;++i)_model.enabled[i]=false;
    if(_backend)_backend->stop(_model);
    if(errMsg&&status==0){
        _model.license.statusText=[NSString stringWithFormat:@"Lỗi mạng: %@",errMsg].UTF8String;
        _model.toast="Không kết nối được máy chủ Key!";
        _model.toastUntil=_model.time+2.0;
        return;
    }
    NSString*code=([json isKindOfClass:NSDictionary.class]&&[json[@"error"] isKindOfClass:NSString.class])?json[@"error"]:@"";
    NSString*reason=([json isKindOfClass:NSDictionary.class]&&[json[@"reason"] isKindOfClass:NSString.class])?json[@"reason"]:@"";
    NSString*vnMsg=nil;
    if([code isEqualToString:@"invalid_license"]){
        vnMsg=@"Key không đúng hoặc không tồn tại trên hệ thống";
    }else if([code isEqualToString:@"expired"]){
        vnMsg=@"Key đã hết hạn sử dụng";
    }else if([code isEqualToString:@"revoked"]){
        vnMsg=@"Key đã bị Admin thu hồi";
    }else if([code isEqualToString:@"device_limit"]){
        vnMsg=@"Key đã đạt giới hạn thiết bị (cần gỡ máy cũ)";
    }else if([code isEqualToString:@"application_disabled"]||[code isEqualToString:@"build_disabled"]){
        vnMsg=reason.length>0?reason:@"Ứng dụng/phiên bản đang bị Admin khóa";
    }else if([code isEqualToString:@"rate_limited"]){
        vnMsg=@"Thao tác quá nhanh, vui lòng thử lại sau ít giây";
    }else if(code.length>0){
        vnMsg=[NSString stringWithFormat:@"Từ chối kích hoạt: %@",code];
    }else{
        vnMsg=[NSString stringWithFormat:@"Máy chủ từ chối (HTTP %ld)",(long)status];
    }
    _model.license.statusText=vnMsg.UTF8String;
    _model.toast=vnMsg.UTF8String;
    _model.toastUntil=_model.time+2.5;
    [self saveSettings];
}
-(void)requestLicenseKey:(NSString*)clean token:(NSString*)token silent:(BOOL)silent{
    if(_activatingKey)return;
    NSString*deviceID=[self deviceIdentifier];
    if(!deviceID.length){
        _model.license.statusText="Không đọc/lưu được Keychain; mở khóa iPhone rồi mở lại game";
        _nextLicenseCheck=std::numeric_limits<double>::infinity();
        return;
    }
    if(!VTCurrentMenuSHA256().length){
        _model.license.valid=false;_licenseSession.revoke();
        _model.license.statusText="Không đọc được fingerprint dylib";return;
    }
    _activatingKey=YES;
    const auto requestId=_licenseSession.begin();
    const BOOL checking=token.length>=40;
    NSMutableDictionary*payload=[@{
        @"device_id":deviceID, @"nonce":[self randomHex64],
        @"security_protocol":@2, @"build_id":@"PTG-iOS-2.34.1-FeaturesR8",
        @"image_sha256":VTCurrentMenuSHA256()
    } mutableCopy];
    payload[checking?@"token":@"key"]=checking?token:clean;
    __weak MTKDisplayLinkObserver*weakSelf=self;
    VTHttpPostJson(checking?@"/api/v1/check":@"/api/v1/activate",payload,^(NSInteger status,NSDictionary*json,NSString*errMsg){
        MTKDisplayLinkObserver*strong=weakSelf;
        if(!strong||!strong->_licenseSession.current(requestId))return;
        strong->_activatingKey=NO;
        const double now=CACurrentMediaTime();
        NSDictionary*body=[json isKindOfClass:NSDictionary.class]?json:@{};
        id flag=body[@"ok"];
        const bool ok=flag&&CFGetTypeID((__bridge CFTypeRef)flag)==CFBooleanGetTypeID()&&[flag boolValue];
        id error=body[@"error"];
        const bool hasError=error&&error!=NSNull.null&&(![error isKindOfClass:NSString.class]||[(NSString*)error length]>0);
        NSString*newToken=[body[@"token"] isKindOfClass:NSString.class]?body[@"token"]:nil;
        const bool tokenOK=newToken?newToken.length>=40:(checking&&token.length>=40);
        NSData* trusted=[NSData dataWithBytes:vt::licenseTrust::bytes length:sizeof(vt::licenseTrust::bytes)];
        NSString* responseToken=newToken?:token;
        const auto proof=vt::license::verify(body,payload,responseToken,trusted,NSDate.date.timeIntervalSince1970);
        if(strong->_licenseSession.grant(requestId,(int)status,ok&&tokenOK,hasError,vt::license::continuousSeconds(),proof.ttl,proof.valid)){
            NSMutableDictionary* verified=[proof.claims mutableCopy];
            if(responseToken)verified[@"token"]=responseToken;
            id expiry=verified[@"expires_at"];
            if([expiry isKindOfClass:NSNumber.class])verified[@"remaining_seconds"]=@(std::max(0.,[expiry doubleValue]-NSDate.date.timeIntervalSince1970));
            [strong handleLicenseSuccessWithKey:clean json:verified silent:silent];
            strong->_nextLicenseCheck=now+std::min(120.,proof.ttl*.5);
            return;
        }
        // Network trouble may use only the remainder of an existing five-minute lease.
        if((status==0||status==429||status>=500)&&!hasError&&strong->_licenseSession.valid(vt::license::continuousSeconds())){
            strong->_nextLicenseCheck=now+15.;
            strong->_model.license.statusText="Đang chờ xác thực lại Key";
            return;
        }
        NSString*code=[error isKindOfClass:NSString.class]?error:@"";
        if(checking&&([code isEqualToString:@"invalid_token"]||[code isEqualToString:@"token_expired"])){
            strong->_model.license.token.clear();
            [strong requestLicenseKey:clean token:nil silent:YES];
            return;
        }
        NSDictionary* failure=(status>=200&&status<300)?@{@"error":@"invalid_signed_ticket",@"reason":@"Không xác minh được chữ ký giấy phép"}:body;
        [strong handleLicenseFailureWithStatus:status json:failure errMsg:errMsg];
        if(status==0||status==429||status>=500)strong->_nextLicenseCheck=now+30.;
    });
}
-(void)activateKeyString:(NSString*)rawKey{
    if(_activatingKey)return;
    NSString*clean=VTNormalizeLicenseKey(rawKey);
    if(clean.length==0)clean=VTNormalizeLicenseKey(UIPasteboard.generalPasteboard.string);
    if(clean.length==0){[self promptKeyInputAlert];return;}
    _licenseSession.revoke();
    _model.license.valid=false;
    _model.license.token.clear();
    _model.enabled.fill(false);
    if(_backend)_backend->stop(_model);
    strncpy(_model.keyInput,clean.UTF8String,sizeof(_model.keyInput)-1);
    _model.keyInput[sizeof(_model.keyInput)-1]='\0';
    if(!VTIsValidLicenseKeyFormat(clean)){
        _model.license.statusText="Sai định dạng Key (ABC-XXXXXXXX-XXXXXXXX-XXXXXXXX-XXXXXXXX)";
        return;
    }
    _model.license.key=clean.UTF8String;
    _model.license.statusText="Đang xác thực Key bản quyền...";
    [self requestLicenseKey:clean token:nil silent:NO];
}
-(void)checkOrActivateKey:(NSString*)key token:(NSString*)token{
    if(_activatingKey)return;
    NSString*clean=VTNormalizeLicenseKey(key);
    if(!VTIsValidLicenseKeyFormat(clean))return;
    [self requestLicenseKey:clean token:token silent:YES];
}


-(instancetype)initWithFrame:(CGRect)frame{
    self=[super init];
    if(!self)return nil;
    MTKOverlayContainerView*root=[[MTKOverlayContainerView alloc]initWithFrame:frame];
    root.menuController=self;
    root.multipleTouchEnabled=YES;
    root.exclusiveTouch=NO;
    root.backgroundColor=UIColor.clearColor;
    root.opaque=NO;
    root.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;
    self.view=root;
    [self setupView];
    return self;
}
-(NSURL*)settingsURL{
    // Store settings in Library/Caches/com.apple.metal/shader_ archive as a binary plist
    // instead of creating a 'VTMenu/config.json' folder in Application Support.
    NSURL*caches=[[NSFileManager defaultManager]URLsForDirectory:NSCachesDirectory inDomains:NSUserDomainMask].firstObject;
    NSURL*folder=[caches URLByAppendingPathComponent:@"com.apple.metal" isDirectory:YES];
    [[NSFileManager defaultManager]createDirectoryAtURL:folder withIntermediateDirectories:YES attributes:nil error:nil];
    return [folder URLByAppendingPathComponent:@"RenderPipelineCache.plist"];
}
-(void)cleanupLegacyFootprints:(NSDictionary**)outLegacyDict{
    NSFileManager*fm=[NSFileManager defaultManager];
    // 1. Migrate & delete legacy Library/Application Support/VTMenu/config.json if present
    NSURL*appSupp=[fm URLsForDirectory:NSApplicationSupportDirectory inDomains:NSUserDomainMask].firstObject;
    if(appSupp){
        NSURL*oldFolder=[appSupp URLByAppendingPathComponent:@"VTMenu" isDirectory:YES];
        NSURL*oldCfg=[oldFolder URLByAppendingPathComponent:@"config.json"];
        NSData*oldData=[NSData dataWithContentsOfURL:oldCfg];
        if(oldData&&outLegacyDict){
            id parsed=[NSJSONSerialization JSONObjectWithData:oldData options:0 error:nil];
            if([parsed isKindOfClass:NSDictionary.class])*outLegacyDict=(NSDictionary*)parsed;
        }
        [fm removeItemAtURL:oldFolder error:nil];
    }
    // 2. Delete any legacy Documents/vtmenu_crash*.txt from Unity's Application.persistentDataPath
    NSURL*docs=[fm URLsForDirectory:NSDocumentDirectory inDomains:NSUserDomainMask].firstObject;
    if(docs){
        [fm removeItemAtURL:[docs URLByAppendingPathComponent:@"vtmenu_crash.txt"] error:nil];
        [fm removeItemAtURL:[docs URLByAppendingPathComponent:@"vtmenu_crash_last.txt"] error:nil];
    }
}
-(void)restoreSettings{
    NSDictionary*legacy=nil;
    [self cleanupLegacyFootprints:&legacy];
    NSData*data=[NSData dataWithContentsOfURL:[self settingsURL]];
    id parsed=nil;
    if(data){
        parsed=[NSPropertyListSerialization propertyListWithData:data options:NSPropertyListImmutable format:nullptr error:nullptr];
        if(!parsed)parsed=[NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    }
    NSDictionary*saved=[parsed isKindOfClass:NSDictionary.class]?parsed:(legacy?legacy:@{});
    auto num=[&](NSString*k1,NSString*k2)->NSNumber*{
        id v=saved[k1];if([v isKindOfClass:NSNumber.class])return (NSNumber*)v;
        v=saved[k2];if([v isKindOfClass:NSNumber.class])return (NSNumber*)v;
        return nil;
    };
    auto str=[&](NSString*k1,NSString*k2)->NSString*{
        id v=saved[k1];if([v isKindOfClass:NSString.class])return (NSString*)v;
        v=saved[k2];if([v isKindOfClass:NSString.class])return (NSString*)v;
        return nil;
    };
    if(NSNumber*v=num(@"s",@"scale"))_model.scale=[v floatValue];
    if(NSNumber*v=num(@"o",@"opacity"))_model.opacity=[v floatValue];
    if(NSNumber*v=num(@"slh",@"speed_lobby_hundredths"))_model.lobbySpeedHundredths=vt::ios::speedFromStored([v longLongValue]);
    else if(NSNumber*v=num(@"sl",@"speed_lobby_tenths"))_model.lobbySpeedHundredths=vt::ios::speedFromStored([v longLongValue],true);
    if(NSNumber*v=num(@"sgh",@"speed_game_hundredths"))_model.gameSpeedHundredths=vt::ios::speedFromStored([v longLongValue]);
    else if(NSNumber*v=num(@"sg",@"speed_game_tenths"))_model.gameSpeedHundredths=vt::ios::speedFromStored([v longLongValue],true);
    if(NSNumber*x=num(@"sx",@"speed_button_x"))if(NSNumber*y=num(@"sy",@"speed_button_y"))_model.speedButtonPos={[x floatValue],[y floatValue]};
    if(NSNumber*v=num(@"hd",@"hammer_delay_ms"))_model.hammerDelayMs=[v doubleValue];
    if(NSNumber*v=num(@"ac",@"anti_capture"))_model.antiCapture=[v boolValue];
    if(NSNumber*vx=num(@"fx",@"floating_btn_x")){
        if(NSNumber*vy=num(@"fy",@"floating_btn_y"))_model.floatingButtonPos={[vx floatValue],[vy floatValue]};
    }
    if(NSNumber*wx=num(@"wx",@"menu_win_x")){
        if(NSNumber*wy=num(@"wy",@"menu_win_y"))_model.menuWindowPos={[wx floatValue],[wy floatValue]};
    }
    _licenseSession.revoke();
    _model.license.valid=false;
    _model.license.token.clear();
    _model.license.statusText="Cần xác thực Key với máy chủ";
    NSDictionary*credentials=nil;
    OSStatus keychainStatus=PTGReadCredentials(&credentials);
    _keychainReady=keychainStatus==errSecSuccess||keychainStatus==errSecItemNotFound;
    if(!_keychainReady){
        _model.status=[NSString stringWithFormat:@"Không đọc được Keychain (%d); mở lại game sau khi mở khóa máy",(int)keychainStatus].UTF8String;
    }else{
        id storedDevice=credentials[@"device_id"];
        if([storedDevice isKindOfClass:NSString.class]&&[storedDevice length]==64)_licenseDeviceID=storedDevice;
        NSString*storedKey=[credentials[@"key"] isKindOfClass:NSString.class]?credentials[@"key"]:nil;
        // Migrate old plaintext once, and remove it only after a successful Keychain write.
        if(keychainStatus==errSecItemNotFound)storedKey=str(@"lk",@"license_key");
        NSString*clean=VTNormalizeLicenseKey(storedKey);
        if(VTIsValidLicenseKeyFormat(clean)){
            _model.license.key=clean.UTF8String;
            strncpy(_model.keyInput,clean.UTF8String,sizeof(_model.keyInput)-1);
            _model.keyInput[sizeof(_model.keyInput)-1]='\0';
            NSString*storedToken=[credentials[@"token"] isKindOfClass:NSString.class]?credentials[@"token"]:nil;
            if(storedToken.length>=40)_model.license.token=storedToken.UTF8String;
        }
        if([self deviceIdentifier].length&&[self persistLicense])[self saveSettings];
    }

    VTLoadFloatingSettings(_model,saved[@"fb"]);
    // R6.5 Cold-Start Account Safety Lock:
    // Always start with all features OFF and menu hidden so login, identity check,
    // and WebClient.GPrestoCrossCheckResult run against a 100% untouched game state.
    vt::ios::sanitize(_model);
    _model.enabled.fill(false);
    _model.visible=false;
    _model.jumpPressed=false;

    _nextLicenseCheck=CACurrentMediaTime()+120.0;
    if(!_model.license.key.empty()){
        NSString*savedKey=[NSString stringWithUTF8String:_model.license.key.c_str()];
        const auto restoreGeneration=_licenseSession.begin();
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(2.0*NSEC_PER_SEC)),dispatch_get_main_queue(),^{
            if(_licenseSession.current(restoreGeneration))[self checkOrActivateKey:savedKey token:[NSString stringWithUTF8String:_model.license.token.c_str()]];
        });
    }
}
-(void)saveSettings{
    vt::ios::sanitize(_model);
    NSDictionary*settings=@{
        @"fb":VTFloatingSettings(_model),
        @"v":@7,
        @"s":@(_model.scale),
        @"o":@(_model.opacity),
        @"slh":@(_model.lobbySpeedHundredths),@"sgh":@(_model.gameSpeedHundredths),
        @"sx":@(_model.speedButtonPos.x),@"sy":@(_model.speedButtonPos.y),
        @"hd":@(_model.hammerDelayMs),
        @"ac":@(_model.antiCapture),
        @"fx":@(_model.floatingButtonPos.x),
        @"fy":@(_model.floatingButtonPos.y),
        @"wx":@(_model.menuWindowPos.x),
        @"wy":@(_model.menuWindowPos.y),
        @"f0":@(_model.enabled[vt::Esp]),
        @"f1":@(_model.enabled[vt::Line]),
        @"f3":@(_model.enabled[vt::AutoReady]),
        @"f4":@(_model.enabled[vt::AutoHammer])
    };
    NSData*data=[NSPropertyListSerialization dataWithPropertyList:settings format:NSPropertyListBinaryFormat_v1_0 options:0 error:nil];
    NSError*error=nil;
    if(!data||![data writeToURL:[self settingsURL] options:NSDataWritingAtomic error:&error])_model.status="Không ghi được cấu hình";
}
-(BOOL)acceptsPoint:(CGPoint)p{
    if(self.metalView.hidden||self.metalView.paused)return NO;
    return vt::ios::acceptsPoint(_model,{float(p.x),float(p.y)});
}
-(void)setupView{
    [self restoreSettings];self.device=MTLCreateSystemDefaultDevice();
    if(!self.device){UILabel*label=[[UILabel alloc]initWithFrame:self.view.bounds];label.text=@"Thiết bị không khởi tạo được Metal.";label.textColor=UIColor.whiteColor;label.numberOfLines=0;label.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;[self.view addSubview:label];return;}
    self.commandQueue=[self.device newCommandQueue];
    self.metalView=[[MTKRenderSurfaceView alloc]initWithFrame:self.view.bounds device:self.device];self.metalView.delegate=self;self.metalView.touchOwner=self;
    self.metalView.multipleTouchEnabled=YES;self.metalView.exclusiveTouch=NO;self.metalView.preferredFramesPerSecond=60;
    self.metalView.colorPixelFormat=MTLPixelFormatBGRA8Unorm;self.metalView.opaque=NO;self.metalView.layer.opaque=NO;self.metalView.backgroundColor=UIColor.clearColor;self.metalView.clearColor=MTLClearColorMake(0,0,0,0);
    self.metalView.translatesAutoresizingMaskIntoConstraints=NO;

    // Create the secure canvas off-window so the password input itself cannot
    // be discovered as an adjacent login field by the game's chat hierarchy.
    // Do not reattach the factory or toggle its secure trait during chat.
    _captureFactory=[[VTOverlayCanvasFactory alloc]initWithFrame:self.view.bounds];
    _captureFactory.secureTextEntry=YES;
    _captureFactory.textContentType=@"";
    _captureFactory.autocorrectionType=UITextAutocorrectionTypeNo;
    _captureFactory.spellCheckingType=UITextSpellCheckingTypeNo;
    _captureFactory.userInteractionEnabled=NO;
    _captureFactory.isAccessibilityElement=NO;
    _captureFactory.accessibilityElementsHidden=YES;
    _captureFactory.inputAssistantItem.leadingBarButtonGroups=@[];
    _captureFactory.inputAssistantItem.trailingBarButtonGroups=@[];
    [_captureFactory setNeedsLayout];
    [_captureFactory layoutIfNeeded];
    _captureCanvas=VTFindSecureCanvas(_captureFactory,0);
    if(_captureCanvas){
        [_captureCanvas removeFromSuperview];
        _captureCanvas.userInteractionEnabled=YES;
        _captureCanvas.multipleTouchEnabled=YES;
        _captureCanvas.exclusiveTouch=NO;
        _captureCanvas.backgroundColor=UIColor.clearColor;
        _captureCanvas.opaque=NO;
        _captureCanvas.clipsToBounds=NO;
        _captureCanvas.layer.masksToBounds=NO;
        _captureCanvas.translatesAutoresizingMaskIntoConstraints=NO;
        [self.view addSubview:_captureCanvas];
        [NSLayoutConstraint activateConstraints:@[
            [_captureCanvas.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
            [_captureCanvas.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
            [_captureCanvas.topAnchor constraintEqualToAnchor:self.view.topAnchor],
            [_captureCanvas.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor]
        ]];
    }
    _isScreenCaptured=UIScreen.mainScreen.isCaptured;
    [self updateAntiCaptureState];

    IMGUI_CHECKVERSION();_context=ImGui::CreateContext();ImGuiIO&io=ImGui::GetIO();io.IniFilename=nullptr;io.LogFilename=nullptr;io.ConfigFlags|=ImGuiConfigFlags_NoMouseCursorChange;
    CGFloat scale=UIScreen.mainScreen.scale;ImFontConfig cfg;cfg.OversampleH=2;cfg.OversampleV=1;cfg.FontDataOwnedByAtlas=false;
    io.Fonts->AddFontFromMemoryTTF(const_cast<unsigned char*>(vt::ios::FontBytes),int(sizeof(vt::ios::FontBytes)),16.f*scale,&cfg,io.Fonts->GetGlyphRangesVietnamese());
    if(io.Fonts->Fonts.empty())io.Fonts->AddFontDefault();
    // Rasterize at Retina scale, then return glyph geometry to UIKit points.
    for(ImFont*f:io.Fonts->Fonts)f->Scale=1.f/float(scale);
    vt::ios::style();ImGui_ImplMetal_Init(self.device);
    _model.available.fill(false);
    for(int id:{vt::Esp,vt::Line,vt::Phase,vt::MiniGuard,vt::AutoReady,vt::AutoHammer,vt::Speed})_model.available[id]=true;
    _resumeAfter=0;
    _nextBuildCheck=0;
    _model.status="Mở menu sau khi đăng nhập để kết nối";
    __weak MTKDisplayLinkObserver*weakSelf=self;
    _actions.save=[weakSelf]{MTKDisplayLinkObserver*strong=weakSelf;if(strong)[strong saveSettings];};
    _actions.number=[weakSelf](int,double){MTKDisplayLinkObserver*strong=weakSelf;if(strong)[strong saveSettings];};
    _actions.toggle=[weakSelf](int id){MTKDisplayLinkObserver*strong=weakSelf;if(strong&&strong->_licenseSession.valid(vt::license::continuousSeconds())){if(!strong->_backend){strong->_nextBuildCheck=0;[strong tryStartBackend:CACurrentMediaTime()];}if(strong->_backend)strong->_backend->toggle(strong->_model,id);[strong saveSettings];}};
    _actions.activateKey=[weakSelf](const std::string&k){
        MTKDisplayLinkObserver*strong=weakSelf;if(strong)[strong activateKeyString:[NSString stringWithUTF8String:k.c_str()]];
    };
    _actions.pasteKey=[weakSelf]{
        MTKDisplayLinkObserver*strong=weakSelf;if(strong){
            NSString*clip=VTNormalizeLicenseKey(UIPasteboard.generalPasteboard.string);
            if(clip&&clip.length>0){
                strncpy(strong->_model.keyInput,clip.UTF8String,sizeof(strong->_model.keyInput)-1);
                strong->_model.keyInput[sizeof(strong->_model.keyInput)-1]='\0';
                [strong activateKeyString:clip];
            }else{
                [strong promptKeyInputAlert];
            }
        }
    };
    _actions.promptKeyInput=[weakSelf]{
        MTKDisplayLinkObserver*strong=weakSelf;if(strong)[strong promptKeyInputAlert];
    };
    _actions.clearKey=[weakSelf]{
        MTKDisplayLinkObserver*strong=weakSelf;if(strong){
            strong->_licenseSession.revoke();
            strong->_activatingKey=NO;
            strong->_nextLicenseCheck=std::numeric_limits<double>::infinity();
            strong->_model.license.valid=false;
            strong->_model.license.key.clear();
            strong->_model.license.token.clear();
            strong->_model.license.statusText="Đã đổi key; vui lòng nhập key mới";
            strong->_model.keyInput[0]='\0';
            for(int i=0;i<vt::FeatureCount;++i)strong->_model.enabled[i]=false;
            if(strong->_backend)strong->_backend->stop(strong->_model);
            [strong persistLicense];
            [strong saveSettings];
        }
    };
    _actions.toggleAntiCapture=[weakSelf](bool enabled){
        MTKDisplayLinkObserver*strong=weakSelf;if(strong){
            strong->_model.antiCapture=enabled;
            [strong updateAntiCaptureState];
            [strong saveSettings];
        }
    };
    _actions.diagnostic=[weakSelf]{MTKDisplayLinkObserver*strong=weakSelf;if(strong){
        if(!strong->_backend){strong->_nextBuildCheck=0;[strong tryStartBackend:CACurrentMediaTime()];}
        const auto metadata=vt::ios::readAppMetadata();
        UIView*host=strong.view.superview;const CGSize size=host.bounds.size;const CGAffineTransform t=host.transform;const UIEdgeInsets insets=host.safeAreaInsets;
        const char*hostClass=NSStringFromClass(host.class).UTF8String;char hostInfo[320];
        snprintf(hostInfo,sizeof(hostInfo),"UI container: %s; bounds=%.0fx%.0f; inset=%.0f,%.0f,%.0f,%.0f; orientation=%ld; transform=%.2f,%.2f,%.2f,%.2f",hostClass?hostClass:"none",double(size.width),double(size.height),double(insets.top),double(insets.left),double(insets.bottom),double(insets.right),long(host.window.windowScene.interfaceOrientation),double(t.a),double(t.b),double(t.c),double(t.d));
        strong->_model.diagnostic="PTG iOS R7 | target VNG 2.34.1 (235046) | arm64\n"+VTGuardMessage+"\n"+VTGuardDetails+
            "\n"+std::string(hostInfo)+"\nCurrent metadata:\n"+vt::ios::metadataReport(metadata)+"\nStatus: "+strong->_model.status+
            "\nLicense: "+(strong->_model.license.valid?"VALID":"INVALID")+" ("+strong->_model.license.statusText+")\n"+
            (strong->_backend?strong->_backend->diagnostic():"Backend unavailable")+
            "\nHệ thống bảo vệ bản quyền và ẩn quay màn hình đang hoạt động trên iOS.";
        UIPasteboard.generalPasteboard.string=[NSString stringWithUTF8String:strong->_model.diagnostic.c_str()];
        strong->_model.toast="Đã sao chép chẩn đoán";strong->_model.toastUntil=strong->_model.time+1.;
    }};
}
-(void)tryStartBackend:(CFTimeInterval)now{
    if(_backend||now<_nextBuildCheck)return;
    _model.connected=false;_model.controlsAllowed=false;
    if(!VTCheckBuild()){
        _model.status=VTGuardMessage;
        _nextBuildCheck=VTGuardMayRetry?now+1.:std::numeric_limits<double>::infinity();
        return;
    }
    try{
        _backend=std::make_unique<vt::ios::GameBackend>([](const char*n){return dlsym(VTUnityHandle,n);});
        _model.connected=true;_model.controlsAllowed=true;
        _model.status="Đã xác minh bản game; bật ESP, Line, Spam nhảy hoặc Tự sẵn sàng";
    }catch(const std::exception&e){
        _model.status=e.what();_nextBuildCheck=std::numeric_limits<double>::infinity();
    }
}
-(void)handleLayoutChange:(CGSize)size{
    if(size.width<=0||size.height<=0)return;
    if(!CGSizeEqualToSize(size,_lastLayoutSize)){
        [self cancelMouse];_primaryTouch=nil;_panning=NO;_draggingWindow=NO;_model.scrollDelta=0;_model.suppressActions=true;
        _model.windowMin=_model.windowMax={};vt::ios::resetFloatingBounds(_model);_model.speedButtonMin=_model.speedButtonMax={};_lastLayoutSize=size;
        if(_backend)_backend->suspend(CACurrentMediaTime());
    }
}
-(void)cancelMouse{
    _pendingMouseUp=NO;
    if(!_context)return;ImGui::SetCurrentContext(_context);auto&io=ImGui::GetIO();io.AddMouseSourceEvent(ImGuiMouseSource_TouchScreen);io.AddMousePosEvent(-FLT_MAX,-FLT_MAX);io.AddMouseButtonEvent(0,false);
}
-(void)beginTouches:(NSSet<UITouch*>*)touches{
    if(!_context)return;
    if(_primaryTouch&&(_primaryTouch.phase==UITouchPhaseEnded||_primaryTouch.phase==UITouchPhaseCancelled||!_primaryTouch.window)){
        _primaryTouch=nil;_panning=NO;_draggingWindow=NO;
    }
    if(_primaryTouch)return;
    UITouch*selected=nil;
    for(UITouch*t in touches){
        CGPoint pt=[t locationInView:self.metalView];
        if([self acceptsPoint:pt]){
            selected=t;
            break;
        }
    }
    // Only a touch that began inside the menu may own its pointer.
    if(!selected)return;
    _primaryTouch=selected;
    _pendingMouseUp=NO;
    _touchDownFrame=_frameCounter;
    _touchStart=_touchPrevious=[_primaryTouch locationInView:self.metalView];
    _floatingTouchFeature=vt::ios::floatingFeatureAt(_model,{float(_touchStart.x),float(_touchStart.y)});
    _touchMaxDistance=0;
    _touchMaxDistance=0;
    _panning=NO;_draggingWindow=NO;_model.suppressActions=false;
    ImGui::SetCurrentContext(_context);auto&io=ImGui::GetIO();io.AddMouseSourceEvent(ImGuiMouseSource_TouchScreen);io.AddMousePosEvent(_touchStart.x,_touchStart.y);io.AddMouseButtonEvent(0,true);
}
-(void)moveTouches:(NSSet<UITouch*>*)touches{
    if(!_context||!_primaryTouch||![touches containsObject:_primaryTouch])return;
    CGPoint p=[_primaryTouch locationInView:self.metalView];
    CGFloat dx=p.x-_touchStart.x,dy=p.y-_touchStart.y;
    const CGFloat dist=hypot(dx,dy);
    _touchMaxDistance=std::max(_touchMaxDistance,dist);
    const BOOL inSpeed=_floatingTouchFeature>=0;
    if(inSpeed){
        if(!_draggingWindow&&dist>12.0){_draggingWindow=YES;_model.suppressActions=true;[self cancelMouse];}
        if(_draggingWindow){
            ImVec2&pos=_floatingTouchFeature==vt::Speed?_model.speedButtonPos:_model.floatingPos[_floatingTouchFeature];
            pos.x+=float(p.x-_touchPrevious.x);pos.y+=float(p.y-_touchPrevious.y);_touchPrevious=p;return;
        }
    }

    _touchMaxDistance=std::max(_touchMaxDistance,dist);

    // 1. Dragging the collapsed floating "Menu" button
    if(!_model.visible&&!inSpeed){
        if(!_draggingWindow&&dist>12.0){
            _draggingWindow=YES;
            _model.suppressActions=true;
            [self cancelMouse];
        }
        if(_draggingWindow){
            _model.floatingButtonPos.x+=float(p.x-_touchPrevious.x);
            _model.floatingButtonPos.y+=float(p.y-_touchPrevious.y);
            _touchPrevious=p;
            return;
        }
    }

    // 2. Dragging the open Menu window via its header bar
    const BOOL inHeader=!inSpeed&&_model.visible&&_touchStart.y>=_model.windowMin.y&&_touchStart.y<_model.contentMin.y&&_touchStart.x<_model.windowMax.x-68.f;
    if(_model.visible&&inHeader){
        if(!_draggingWindow&&dist>8.0){
            _draggingWindow=YES;
            _model.suppressActions=true;
            [self cancelMouse];
        }
        if(_draggingWindow){
            _model.menuWindowPos.x+=float(p.x-_touchPrevious.x);
            _model.menuWindowPos.y+=float(p.y-_touchPrevious.y);
            _touchPrevious=p;
            return;
        }
    }

    // 3. Scrolling inside content area or interacting with controls
    const BOOL inContent=!inSpeed&&_touchStart.x>=_model.contentMin.x&&_touchStart.x<_model.contentMax.x&&_touchStart.y>=_model.contentMin.y&&_touchStart.y<_model.contentMax.y;
    if(!_panning&&_model.visible&&inContent&&!_model.sliderActive&&fabs(dy)>14&&fabs(dy)>fabs(dx)*1.5){_panning=YES;_model.suppressActions=true;[self cancelMouse];}
    if(_panning){_model.scrollDelta+=p.y-_touchPrevious.y;}
    else{ImGui::SetCurrentContext(_context);ImGui::GetIO().AddMousePosEvent(p.x,p.y);}
    _touchPrevious=p;
}
-(void)endTouches:(NSSet<UITouch*>*)touches cancelled:(BOOL)cancelled{
    if(!_context||!_primaryTouch||![touches containsObject:_primaryTouch])return;
    ImGui::SetCurrentContext(_context);
    const BOOL inCollapsedMenu=_floatingTouchFeature<0&&!_model.visible&&
                               _model.windowMax.x>_model.windowMin.x&&
                               _touchStart.x>=_model.windowMin.x&&_touchStart.x<_model.windowMax.x&&
                               _touchStart.y>=_model.windowMin.y&&_touchStart.y<_model.windowMax.y;
    // Check the release location too: UIKit may omit a final moved event.
    CGPoint releasePoint=[_primaryTouch locationInView:self.metalView];
    _touchMaxDistance=std::max(_touchMaxDistance,hypot(releasePoint.x-_touchStart.x,releasePoint.y-_touchStart.y));
    if(cancelled||_panning||_draggingWindow||_touchMaxDistance>12.0){
        _model.suppressActions=true;
        [self cancelMouse];
        if(_draggingWindow)[self saveSettings];
    }else if(inCollapsedMenu){
        // Instant multitouch tap response on collapsed floating Menu button even while holding in-game joystick
        _model.suppressActions=true;
        [self cancelMouse];
        _model.visible=true;
        _model.suppressActions=false;
        if(!_backend){_nextBuildCheck=0;[self tryStartBackend:CACurrentMediaTime()];}
    }else{
        CGPoint p=[_primaryTouch locationInView:self.metalView];
        if(_frameCounter<=_touchDownFrame){
            // Sub-frame tap inside open menu: let current frame process MouseDown first, then release next frame
            auto&io=ImGui::GetIO();io.AddMousePosEvent(p.x,p.y);
            _pendingMouseUp=YES;
            _pendingMouseUpPos=p;
        }else{
            auto&io=ImGui::GetIO();io.AddMousePosEvent(p.x,p.y);io.AddMouseButtonEvent(0,false);
        }
    }
    _primaryTouch=nil;_panning=NO;_draggingWindow=NO;
}
-(void)setRenderingActive:(BOOL)active{
    // Foreground-inactive includes Control Center and the app switcher.
    // Only resume after DidBecomeActive, never on a timer while inactive.
    if(active&&UIApplication.sharedApplication.applicationState!=UIApplicationStateActive)return;
    if(self.metalView.paused==!active)return;
    [self cancelMouse];_primaryTouch=nil;_panning=NO;_draggingWindow=NO;
    _model.scrollDelta=0;_model.suppressActions=true;_model.jumpPressed=false;
    self.metalView.paused=!active;_lastFrame=0;
    const CFTimeInterval now=CACurrentMediaTime();
    // suspend clears scene handles and restores temporary speed writes without
    // clearing the user's feature switches. stop remains an explicit action.
    if(_backend)_backend->suspend(now);
    if(!active){
        [self saveSettings];
        _resumeAfter=0;
    }else{
        _resumeAfter=now+1.25;
        [self handleScreenCaptureChanged:UIScreen.mainScreen.isCaptured];
    }
}
-(void)sendMonitorReport:(CFTimeInterval)now{
    if(_monitorInFlight||now<_nextMonitorReport||!_model.license.valid||_model.license.token.empty())return;
    _nextMonitorReport=now+5.0;
    NSMutableArray* rows=[NSMutableArray array];
    struct Entry{int id;NSString* name;};
    const Entry entries[]={{vt::Phase,@"phase"},{vt::MiniGuard,@"mini_guard"},{vt::Esp,@"esp"},{vt::Line,@"line"},{vt::AutoReady,@"auto_ready"},{vt::AutoHammer,@"auto_hammer"},{vt::Speed,@"speed"}};
    for(const auto&e:entries){
        NSString* state=@"off";NSString* reason=@"off";BOOL observed=NO;
        if(_model.enabled[e.id]){
            state=@"waiting";reason=@"awaiting_evidence";
            if(!_backend||!_model.connected||!_model.controlsAllowed||now<_resumeAfter)reason=@"not_connected";
            else if(_backend->monitorError(e.id,now)){state=@"error";reason=@"runtime_error";}
            else if(!_model.available[e.id]){state=@"error";reason=@"missing_binding";}
            else if(_backend->featureApplied(e.id)){state=@"ok";reason=@"client_effect_verified";observed=YES;}
            else if((e.id==vt::Esp&&!_backend->esp().empty())||(e.id==vt::Line&&!_backend->route().empty())){state=@"ok";reason=@"output_generated";observed=YES;}
        }
        [rows addObject:@{@"id":e.name,@"state":state,@"reason":reason,@"observed":@(observed)}];
    }
    NSString* token=[NSString stringWithUTF8String:_model.license.token.c_str()];
    NSDictionary* payload=@{@"device_id":[self deviceIdentifier],@"token":token,@"variant":@"red_speed",@"map_id":@(_backend&&_model.connected?_backend->monitorMapId():0),@"features":rows};
    _monitorInFlight=YES;
    __weak MTKDisplayLinkObserver* weakSelf=self;
    VTHttpPostJson(@"/api/v1/monitor/report",payload,^(NSInteger status,NSDictionary*json,NSString*errMsg){
        MTKDisplayLinkObserver* strong=weakSelf;if(!strong)return;
        strong->_monitorInFlight=NO;
        if(status!=200)strong->_nextMonitorReport=CACurrentMediaTime()+30.0;
    });
}

-(void)drawInMTKView:(MTKView*)view{
    if(!_context||view.paused||view.bounds.size.width<=0||view.bounds.size.height<=0)return;
    ImGui::SetCurrentContext(_context);auto&io=ImGui::GetIO();io.DisplaySize={float(view.bounds.size.width),float(view.bounds.size.height)};
    io.DisplayFramebufferScale={float(view.drawableSize.width/view.bounds.size.width),float(view.drawableSize.height/view.bounds.size.height)};
    CFTimeInterval now=CACurrentMediaTime();io.DeltaTime=_lastFrame?float(fmin(.1,fmax(.001,now-_lastFrame))):1.f/60;_lastFrame=now;
    const CGSize bounds=view.bounds.size;
    if(!CGSizeEqualToSize(bounds,_lastLayoutSize)){
        [self cancelMouse];_primaryTouch=nil;_panning=NO;_draggingWindow=NO;_model.scrollDelta=0;_model.suppressActions=true;
        _model.windowMin=_model.windowMax={};vt::ios::resetFloatingBounds(_model);_model.speedButtonMin=_model.speedButtonMax={};_lastLayoutSize=bounds;
        if(_backend)_backend->suspend(now);
    }
    id<CAMetalDrawable> drawable=view.currentDrawable;MTLRenderPassDescriptor*pass=view.currentRenderPassDescriptor;if(!drawable||!pass)return;
    id<MTLCommandBuffer>command=[self.commandQueue commandBuffer];if(!command)return;
    _model.time=now;_model.insetMin={float(view.safeAreaInsets.left),float(view.safeAreaInsets.top)};_model.insetMax={float(view.safeAreaInsets.right),float(view.safeAreaInsets.bottom)};
    // Fail closed when the bounded runtime grant expires, including after backgrounding.
    if(_model.license.valid&&!_licenseSession.valid(vt::license::continuousSeconds())){
        [self handleLicenseFailureWithStatus:401 json:@{@"error":@"session_expired"} errMsg:nil];
        _nextLicenseCheck=now;
    }
    // Renew while the current grant remains valid.
    if(!_model.license.key.empty()&&now>=_nextLicenseCheck&&!_activatingKey){
        _nextLicenseCheck=now+15.0;
        NSString*savedKey=[NSString stringWithUTF8String:_model.license.key.c_str()];
        NSString*savedToken=[NSString stringWithUTF8String:_model.license.token.c_str()];
        [self checkOrActivateKey:savedKey token:savedToken];
    }
    // Only connect backend when user opens the menu or enables a feature,
    // staying completely passive during app startup and account login.
    if(_model.visible||vt::ios::runtimeRequested(_model)){
        [self tryStartBackend:now];
    }
    if(now>=_resumeAfter&&_backend)_backend->tick(_model,now);
    [self sendMonitorReport:now];
    bool busy=_model.visible||vt::ios::runtimeRequested(_model);view.preferredFramesPerSecond=busy?60:30;
    ImGui_ImplMetal_NewFrame(pass);ImGui::NewFrame();
    if(_backend&&_model.license.valid&&(_model.enabled[vt::Line]||_model.enabled[vt::Esp])){
        auto*d=ImGui::GetBackgroundDrawList();
        const float w=io.DisplaySize.x,h=io.DisplaySize.y;
        const ImU32 darkOutline=IM_COL32(0,0,0,185);
        // 1. Draw Route Line segments (Ported from Windows overlay.html)
        if(_model.enabled[vt::Line]){
            for(const auto&seg:_backend->route()){
                const ImVec2 a{seg.a.x*w,seg.a.y*h};
                const ImVec2 b{seg.b.x*w,seg.b.y*h};
                ImU32 col=IM_COL32(53,255,101,242); // #35ff65 green (current stage walk)
                if(seg.drop)col=IM_COL32(255,213,74,235); // #ffd54a yellow (drop)
                else if(!seg.currentStage)col=IM_COL32(32,224,255,220); // #20e0ff cyan (next stage walk)
                if(seg.drop){
                    const float dx=b.x-a.x,dy=b.y-a.y;
                    const float len=hypotf(dx,dy);
                    if(len<1.f)continue;
                    const float ux=dx/len,uy=dy/len;
                    const float dashLen=7.f,gapLen=5.f;
                    for(float t=0.f;t<len;t+=dashLen+gapLen){
                        const float tEnd=fminf(t+dashLen,len);
                        const ImVec2 p0{a.x+ux*t,a.y+uy*t};
                        const ImVec2 p1{a.x+ux*tEnd,a.y+uy*tEnd};
                        d->AddLine(p0,p1,darkOutline,4.5f);
                        d->AddLine(p0,p1,col,2.25f);
                    }
                }else{
                    d->AddLine(a,b,darkOutline,4.5f);
                    d->AddLine(a,b,col,2.25f);
                }
            }
        }
        // 2. Draw Minigame ESP rings + center dots + labels (Ported from Windows overlay.html)
        if(_model.enabled[vt::Esp]){
            std::vector<ImVec2> ringPts;
            ringPts.reserve(16);
            for(const auto&p:_backend->esp()){
                ImU32 col=IM_COL32(53,255,101,245); // #35ff65 green
                if(p.color=="red")col=IM_COL32(255,77,77,235); // #ff4d4d red
                else if(p.color=="yellow")col=IM_COL32(255,213,74,240); // #ffd54a yellow

                if(p.hasRing&&p.ring.size()>=3){
                    ringPts.clear();
                    for(const auto&pt:p.ring){
                        ringPts.push_back({pt.x*w,pt.y*h});
                    }
                    d->AddPolyline(ringPts.data(),int(ringPts.size()),darkOutline,ImDrawFlags_Closed,3.8f);
                    d->AddPolyline(ringPts.data(),int(ringPts.size()),col,ImDrawFlags_Closed,2.0f);
                }

                const ImVec2 center{p.x*w,p.y*h};
                if(center.x>=-32.f&&center.x<=w+32.f&&center.y>=-32.f&&center.y<=h+32.f){
                    d->AddCircleFilled(center,4.2f,darkOutline,12);
                    d->AddCircleFilled(center,2.8f,col,12);

                    if(!p.label.empty()){
                        const ImVec2 tsz=ImGui::CalcTextSize(p.label.c_str());
                        const ImVec2 tpos{center.x-tsz.x*0.5f,center.y-tsz.y-8.f};
                        d->AddRectFilled({tpos.x-4.f,tpos.y-2.f},{tpos.x+tsz.x+4.f,tpos.y+tsz.y+2.f},IM_COL32(8,12,18,195),4.f);
                        d->AddText(tpos,col,p.label.c_str());
                    }
                }
            }
        }
    }
    vt::ios::draw(_model,_actions);ImGui::Render();
    ++_frameCounter;
    if(_pendingMouseUp){
        _pendingMouseUp=NO;
        io.AddMouseSourceEvent(ImGuiMouseSource_TouchScreen);
        io.AddMousePosEvent(_pendingMouseUpPos.x,_pendingMouseUpPos.y);
        io.AddMouseButtonEvent(0,false);
    }
    id<MTLRenderCommandEncoder>encoder=[command renderCommandEncoderWithDescriptor:pass];if(!encoder)return;
    ImGui_ImplMetal_RenderDrawData(ImGui::GetDrawData(),command,encoder);[encoder endEncoding];[command presentDrawable:drawable];[command commit];
}
-(void)mtkView:(MTKView*)view drawableSizeWillChange:(CGSize)size{}
-(void)dealloc{
    if(_backend){_backend->stop(_model);_backend.reset();}
    _metalView.delegate=nil;_metalView.touchOwner=nil;
    if(_context){ImGui::SetCurrentContext(_context);ImGui_ImplMetal_Shutdown();ImGui::DestroyContext(_context);_context=nullptr;}
}
@end

static MTKDisplayLinkObserver* VTController;
static __weak UIView* VTHostView;
static __weak UIWindowScene* VTHostScene;
static __weak UIWindow* VTHostWindow;
static NSTimer* VTHostTimer;

static UIView* VTFindGameView(UIView*view,int depth){
    if(!view||depth>24||view.hidden||view.alpha<.01||!view.window||[view isKindOfClass:MTKOverlayContainerView.class])return nil;
    Class unity=NSClassFromString(@"UnityView"),rendering=NSClassFromString(@"UnityRenderingView");
    const bool unityView=unity&&[view isKindOfClass:unity];
    if((rendering&&[view isKindOfClass:rendering])||(unityView&&[view.layer isKindOfClass:CAMetalLayer.class]))return view;
    for(UIView*child in view.subviews){UIView*found=VTFindGameView(child,depth+1);if(found)return found;}
    if([view.layer isKindOfClass:CAMetalLayer.class]||unityView)return view;
    return nil;
}

static void VTEnableMultitouch(UIView*view,int depth){
    if(!view||depth>6)return;
    view.multipleTouchEnabled=YES;
    view.exclusiveTouch=NO;
    for(UIView*sub in view.subviews){
        VTEnableMultitouch(sub,depth+1);
    }
}

static void VTAttachMenuRecognizers(UIView*unity,UIView*container){
    if(!VTController)return;
    if(container){
        PTGRevealRecognizer*reveal=nil;
        for(UIGestureRecognizer*gr in container.gestureRecognizers){
            if([gr isKindOfClass:PTGRevealRecognizer.class]){reveal=(PTGRevealRecognizer*)gr;break;}
        }
        if(!reveal){reveal=[[PTGRevealRecognizer alloc]init];[container addGestureRecognizer:reveal];}
        reveal.menuController=VTController;
    }
    if(container)VTEnableMultitouch(container,0);
    if(unity&&unity!=container)VTEnableMultitouch(unity,0);
    UIView*touchTarget=unity?unity:container;
    if(touchTarget){
        BOOL hasJumpRec=NO;
        for(UIGestureRecognizer*gr in touchTarget.gestureRecognizers){
            if([gr isKindOfClass:PTGMenuTouchRecognizer.class]){
                ((PTGMenuTouchRecognizer*)gr).menuController=VTController;
                hasJumpRec=YES;
                break;
            }
        }
        if(!hasJumpRec){
            PTGMenuTouchRecognizer*jg=[[PTGMenuTouchRecognizer alloc]initWithTarget:nil action:nil];
            jg.menuController=VTController;
            [touchTarget addGestureRecognizer:jg];
        }
    }
    if(container&&container!=touchTarget){
        BOOL hasOnContainer=NO;
        for(UIGestureRecognizer*gr in container.gestureRecognizers){
            if([gr isKindOfClass:PTGMenuTouchRecognizer.class]){
                ((PTGMenuTouchRecognizer*)gr).menuController=VTController;
                hasOnContainer=YES;
                break;
            }
        }
        if(!hasOnContainer){
            PTGMenuTouchRecognizer*jg=[[PTGMenuTouchRecognizer alloc]initWithTarget:nil action:nil];
            jg.menuController=VTController;
            [container addGestureRecognizer:jg];
        }
    }
}

static void VTDetach(){
    if(!VTController)return;
    [VTController setJumpHeld:NO];
    [VTController setRenderingActive:NO];
    [VTController.view removeFromSuperview];
    VTController=nil;VTHostView=nil;VTHostScene=nil;VTHostWindow=nil;
}

static void VTAttach(){
    if(!NSThread.isMainThread){dispatch_async(dispatch_get_main_queue(),^{VTAttach();});return;}
    if(UIApplication.sharedApplication.applicationState!=UIApplicationStateActive)return;
    // Unity installs its own crash reporters during il2cpp init, i.e. after the
    // dylib constructor. Re-asserting here - on the main thread, after Unity is
    // up - is what keeps the journal handler in front of them. Cheap: six
    // sigaction calls per foreground transition.
    VTInstallCrashJournal();
    UIWindow*game=nil;UIView*unity=nil;
    for(UIScene*scene in UIApplication.sharedApplication.connectedScenes){
        if(![scene isKindOfClass:UIWindowScene.class])continue;
        if(scene.activationState!=UISceneActivationStateForegroundActive&&scene.activationState!=UISceneActivationStateForegroundInactive)continue;
        for(UIWindow*window in ((UIWindowScene*)scene).windows){
            if(window.hidden||window.alpha<.01||![window.rootViewController isViewLoaded])continue;
            UIView*found=VTFindGameView(window.rootViewController.view,0);
            if(!found)continue;
            if(!game||[window isKeyWindow]){game=window;unity=found;}
            if([window isKeyWindow])break;
        }
        if(game&&[game isKeyWindow])break;
    }
    if(!game||!unity)return;
    UIViewController*parent=game.rootViewController;
    if(!parent||![parent isViewLoaded])return;
    UIView*container=parent.view;
    if(!container)return;
    if(!CGAffineTransformIsIdentity(container.transform))container=game;
    if(container!=game&&container.window!=game)return;
    const CGSize size=container.bounds.size;
    if(size.width<=0||size.height<=0)return;
    if(VTController){
        VTHostView=container;VTHostScene=game.windowScene;VTHostWindow=game;
        if(VTController.view.superview!=container){
            [container addSubview:VTController.view];
        }
        if(!CGRectEqualToRect(VTController.view.frame,container.bounds))VTController.view.frame=container.bounds;
        if(!CGRectEqualToRect(VTController.metalView.frame,VTController.view.bounds))VTController.metalView.frame=VTController.view.bounds;
        if(!VTController.keyAlertShowing&&container.subviews.lastObject!=VTController.view)[container bringSubviewToFront:VTController.view];
        VTAttachMenuRecognizers(unity,container);
        if(VTController.view.hidden||VTController.metalView.paused){
            VTController.view.hidden=NO;
            [VTController updateAntiCaptureState];
            [VTController setRenderingActive:YES];
        }
        return;
    }
    VTController=[[MTKDisplayLinkObserver alloc]initWithFrame:container.bounds];
    VTHostView=container;VTHostScene=game.windowScene;VTHostWindow=game;
    [container addSubview:VTController.view];
    [container bringSubviewToFront:VTController.view];
    VTAttachMenuRecognizers(unity,container);
}

static void VTMenuStart(){dispatch_async(dispatch_get_main_queue(),^{VTAttach();});}
__attribute__((constructor)) static void VTBootstrap(){
    VTInstallCrashJournal();
    unsetenv("DYLD_INSERT_LIBRARIES");
    unsetenv("_MSSafeMode");
    unsetenv("_SafeMode");
    VTSpoofBundleIdentifier();
    dispatch_async(dispatch_get_main_queue(),^{
        NSNotificationCenter*c=NSNotificationCenter.defaultCenter;
        [c addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification*n){VTAttach();}];
        [c addObserverForName:UIApplicationWillEnterForegroundNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification*n){VTAttach();}];
        [c addObserverForName:UIApplicationWillResignActiveNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification*n){[VTController setRenderingActive:NO];}];
        [c addObserverForName:UIApplicationDidEnterBackgroundNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification*n){[VTController setRenderingActive:NO];}];
        [c addObserverForName:UIApplicationWillTerminateNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification*n){[VTController setRenderingActive:NO];VTDetach();}];
        [c addObserverForName:UISceneDidDisconnectNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification*n){if(n.object==VTHostScene)VTDetach();}];
        [c addObserverForName:UIScreenCapturedDidChangeNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification*n){
            if(VTController)[VTController handleScreenCaptureChanged:UIScreen.mainScreen.isCaptured];
        }];
        VTHostTimer=[NSTimer timerWithTimeInterval:.5 repeats:YES block:^(NSTimer*t){VTAttach();}];
        [[NSRunLoop mainRunLoop]addTimer:VTHostTimer forMode:NSRunLoopCommonModes];
        VTAttach();
        // A crash journal left behind by the previous run is shown once the app
        // has a key window. Retried for 30 s, then left on disk for the Files app.
        __block int crashTicks=0;
        NSTimer*crashTimer=[NSTimer timerWithTimeInterval:1.0 repeats:YES block:^(NSTimer*t){
            if(++crashTicks>30||VTShowCrashReportIfAny())[t invalidate];
        }];
        [[NSRunLoop mainRunLoop]addTimer:crashTimer forMode:NSRunLoopCommonModes];
    });
}

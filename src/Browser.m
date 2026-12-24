#import "Mando.h"
#import <dlfcn.h>

NSString *MTBrowser(NSString *identifier) {
    static NSDictionary *names;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        names=@{@"com.apple.Safari":@"Safari", @"com.apple.SafariTechnologyPreview":@"Safari",
          @"com.duckduckgo.macos.browser":@"DuckDuckGo", @"com.google.Chrome":@"Chrome",
          @"com.google.Chrome.beta":@"Chrome Beta", @"org.chromium.Chromium":@"Chromium",
          @"org.mozilla.firefox":@"Firefox", @"org.mozilla.firefoxdeveloperedition":@"Firefox",
          @"com.microsoft.edgemac":@"Edge", @"com.brave.Browser":@"Brave",
          @"com.operasoftware.Opera":@"Opera", @"com.vivaldi.Vivaldi":@"Vivaldi",
          @"company.thebrowser.Browser":@"Arc", @"app.zen-browser.zen":@"Zen"};
    });
    return names[identifier?:@""];
}

static BOOL hostMatches(NSString *host,NSString *name) {
    return [host isEqual:name] || [host hasSuffix:[@"." stringByAppendingString:name]];
}
NSString *MTService(NSString *urlString) {
    if(![urlString isKindOfClass:NSString.class]) return nil;
    NSURL *url=[NSURL URLWithString:urlString];
    NSString *h=url.host.lowercaseString, *p=url.path.lowercaseString;
    if(![url.scheme.lowercaseString isEqual:@"https"] || !h.length || !p.length) return nil;
    if(hostMatches(h,@"youtube.com") && ([p isEqual:@"/watch"] || [p hasPrefix:@"/embed/"] ||
        [p hasPrefix:@"/live/"] || [p hasPrefix:@"/shorts/"])) return @"YouTube";
    if(hostMatches(h,@"disneyplus.com") && ([p containsString:@"/play/"] || [p containsString:@"/video/"])) return @"Disney+";
    if((hostMatches(h,@"hbomax.com") || hostMatches(h,@"max.com")) && [p containsString:@"/watch/"]) return @"HBO Max";
    if(hostMatches(h,@"netflix.com") && [p containsString:@"/watch/"]) return @"Netflix";
    if((hostMatches(h,@"primevideo.com") || hostMatches(h,@"amazon.com") || hostMatches(h,@"amazon.com.mx") ||
        hostMatches(h,@"amazon.es")) && ([p containsString:@"/detail/"] || [p containsString:@"/video/"] ||
        [p containsString:@"/gp/video/"])) return @"Prime Video";
    if(hostMatches(h,@"tv.apple.com") && ([p containsString:@"/movie/"]||[p containsString:@"/episode/"])) return @"Apple TV";
    if(hostMatches(h,@"vimeo.com") && [p rangeOfCharacterFromSet:NSCharacterSet.decimalDigitCharacterSet].location!=NSNotFound) return @"Vimeo";
    return nil;
}
NSDictionary *MTKey(NSString *service, NSString *operation) {
    if (!service) return nil;
    NSDictionary *keys=[service isEqual:@"YouTube"] ?
        @{@"toggle":@40,@"back":@38,@"next":@37,@"up":@126,@"down":@125,@"mute":@46} :
        @{@"toggle":@49,@"back":@123,@"next":@124,@"up":@126,@"down":@125,@"mute":@46};
    NSNumber *code=keys[operation];
    if (!code) return nil;
    int delta=[service isEqual:@"Disney+"] || [service isEqual:@"Netflix"] ? 10 : 5;
    return @{@"code":code,@"step":@(delta)};
}
BOOL MTAllowed(NSString *bundle, BOOL prompt) {
    if(!MTBrowser(bundle)) return NO;
    NSMutableDictionary *options=[@{(__bridge NSString *)kAXTrustedCheckOptionPrompt:@(prompt)} mutableCopy];
    // Look up the per-app key at runtime, including when built with an older SDK.
    CFStringRef const *targetKey=dlsym(RTLD_DEFAULT,"kAXTrustedCheckOptionTargetBundleIdentifier");
    if(targetKey && *targetKey) options[(__bridge NSString *)*targetKey]=bundle;
    return AXIsProcessTrustedWithOptions((__bridge CFDictionaryRef)options);
}
static id attr(AXUIElementRef node,CFStringRef key) {
    if(!node) return nil;
    CFTypeRef value=NULL;
    if(AXUIElementCopyAttributeValue(node,key,&value)!=kAXErrorSuccess) return nil;
    return CFBridgingRelease(value);
}
static NSString *serviceForNode(AXUIElementRef node) {
    id url=attr(node,kAXURLAttribute)?:attr(node,kAXDocumentAttribute);
    return MTService([url description]);
}
static NSNumber *percentage(NSString *label) {
    if(![label isKindOfClass:NSString.class] || ![label containsString:@"%"]) return nil;
    NSScanner *s=[NSScanner scannerWithString:label];
    [s scanUpToCharactersFromSet:NSCharacterSet.decimalDigitCharacterSet intoString:NULL];
    int n;
    if([s scanInt:&n] && n>=0 && n<=100) return @(n);
    return nil;
}

// Only look inside the main document of a supported streaming site. Never export URLs.
static void explore(AXUIElementRef node,NSMutableDictionary *state,int depth,int *left,double until,BOOL inside) {
    if(!node || depth>24 || --*left<0 || NSProcessInfo.processInfo.systemUptime>until) return;
    NSString *role=attr(node,kAXRoleAttribute);
    if([role isEqual:@"AXWebArea"]) {
        if(inside || state[@"service"]) return;
        NSString *service=serviceForNode(node);
        if(!service) return;
        state[@"service"]=service;
        inside=YES;
        NSString *title=attr(node,kAXTitleAttribute)?:attr(node,kAXDescriptionAttribute);
        if(title.length && title.length<=180) state[@"title"]=title;
    }
    if([role isEqual:@"AXTextField"] || [role isEqual:@"AXTextArea"] || [role isEqual:@"AXToolbar"] ||
       [role isEqual:@"AXStaticText"] || [role isEqual:@"AXMenu"] || [role isEqual:@"AXTabGroup"] ||
       [role isEqual:@"AXLink"] || [role isEqual:@"AXList"] || [role isEqual:@"AXImage"]) return;
    if(inside && ([role isEqual:@"AXButton"] || [role isEqual:@"AXSlider"] || [role isEqual:@"AXGroup"])) {
        NSString *label=attr(node,kAXDescriptionAttribute)?:attr(node,kAXTitleAttribute)?:@"";
        NSString *lower=label.lowercaseString;
        if([lower containsString:@"volume"] || [lower containsString:@"volumen"]){
            NSNumber *v=percentage(label)?:percentage(attr(node,kAXValueDescriptionAttribute));
            if(!v && [role isEqual:@"AXSlider"]){
                NSNumber *value=attr(node,kAXValueAttribute), *max=attr(node,kAXMaxValueAttribute);
                if([value isKindOfClass:NSNumber.class] && max.doubleValue>0)
                    v=@(lround(fmin(100,fmax(0,value.doubleValue*100/max.doubleValue))));
            }
            if(v) state[@"playerVolume"]=v;
        }
        if([lower hasPrefix:@"pausar"] || [lower hasPrefix:@"pause"]) state[@"playing"]=@YES;
        if([lower hasPrefix:@"reproducir"] || [lower isEqual:@"play"] || [lower hasPrefix:@"play ("]) state[@"playing"]=@NO;
        if([role isEqual:@"AXGroup"] && [label length] && [label length]<180 &&
           [[attr(node,kAXURLAttribute) description] hasPrefix:@"blob:https://www.hbomax.com/"]) state[@"title"]=label;
    }
    if([role isEqual:@"AXButton"] || [role isEqual:@"AXSlider"]) return;
    for(id child in attr(node,kAXChildrenAttribute)){
        if(*left<=0 || NSProcessInfo.processInfo.systemUptime>until || (state[@"service"]&&!inside)) break;
        explore((__bridge AXUIElementRef)child,state,depth+1,left,until,inside);
    }
}
NSDictionary *MTInspect(NSRunningApplication *browser) {
    NSString *bundle=browser.bundleIdentifier;
    if(!browser.active || !MTBrowser(bundle) || !MTAllowed(bundle,NO)) return @{};
    AXUIElementRef app=AXUIElementCreateApplication(browser.processIdentifier);
    AXUIElementSetMessagingTimeout(app,.16);
    id focus=attr(app,kAXFocusedUIElementAttribute);
    NSString *role=attr((__bridge AXUIElementRef)focus,kAXRoleAttribute);
    if(!focus || !role || [@[@"AXTextField",@"AXTextArea",@"AXSearchField",@"AXComboBox",@"AXMenuItem",
        @"AXSecureTextField",@"AXMenu"] containsObject:role] ||
        [attr((__bridge AXUIElementRef)focus,CFSTR("AXEditable")) boolValue]){
        CFRelease(app);return @{@"typing":@YES};
    }
    id window=attr(app,kAXFocusedWindowAttribute)?:attr(app,kAXMainWindowAttribute);
    NSMutableDictionary *state=[NSMutableDictionary dictionary];
    double deadline=NSProcessInfo.processInfo.systemUptime+.28;
    int left=170;
    explore((__bridge AXUIElementRef)window,state,0,&left,deadline,NO);
    if (!state[@"service"]) {
        NSString *site=serviceForNode((__bridge AXUIElementRef)window);
        if(site) state[@"service"]=site;
    }
    CFRelease(app);
    return state;
}

#import "../src/Mando.h"
#import <CoreImage/CoreImage.h>
#define check(test) do { if (!(test)){fprintf(stderr,"Failed at line %d\n",__LINE__);return 1;} } while (0)

static int accessChecks(void) {
    NSString *duck=@"com.duckduckgo.macos.browser";
    check(MTShouldShowAccess(duck,NO,NO,NO));
    check(!MTShouldShowAccess(duck,NO,YES,NO));
    check(MTShouldShowAccess(duck,NO,YES,YES));
    check(!MTShouldShowAccess(duck,YES,NO,YES));
    check(!MTShouldShowAccess(@"com.apple.Terminal",NO,NO,YES));
    check([MTAccessURL().absoluteString hasSuffix:@"com.apple.preference.security?Privacy_Accessibility"]);
    check([MTAccessURL().scheme isEqual:@"x-apple.systempreferences"]);
    check([NSWorkspace.sharedWorkspace URLForApplicationToOpenURL:MTAccessURL()]!=nil);
    if(@available(macOS 27.3,*)) check(MTScopedAccess());
    // Create the same alert as the real app, without presenting it or requesting access.
    NSAlert *scoped=MTAccessAlert(duck,YES);
    check([scoped.messageText containsString:@"DuckDuckGo"]);
    check([scoped.informativeText containsString:@"solo DuckDuckGo"]);
    check([scoped.buttons[0].title isEqual:@"Abrir Ajustes"]);
    check([scoped.buttons[1].title isEqual:@"Ahora no"]);
    check([MTAccessAlert(duck,NO).informativeText containsString:@"acceso general"]);
    check(!MTAccessAlert(@"com.apple.Terminal",YES));
    puts("Scoped and legacy permission dialogs, Settings link and repeat suppression OK");
    return 0;
}

// Simulated accessibility trees, including a separate WebKit full-screen window,
// a focused child in a Chromium tab group and a document URL on the window.
static NSDictionary *fixture(NSString *browser,NSString *url) {
    NSDictionary *doc=@{@"AXRole":@"AXWebArea",@"AXURL":[NSURL URLWithString:url]};
    NSDictionary *window=@{@"AXRole":@"AXWindow",@"AXChildren":@[doc]};
    if([browser isEqual:@"DuckDuckGo"])
        return @{@"AXFocusedWindow":@{@"AXSubrole":@"AXDialog",@"AXChildren":@[doc]}};
    if([browser isEqual:@"Safari"])
        return @{@"AXFocusedUIElement":doc,@"AXMainWindow":window};
    if([browser isEqual:@"Firefox"])
        return @{@"AXFocusedUIElement":@{@"AXRole":@"AXGroup"},
                 @"AXFocusedWindow":@{@"AXRole":@"AXWindow",@"AXDocument":url}};
    return @{@"AXFocusedUIElement":@{@"AXRole":@"AXButton",@"AXParent":doc},
             @"AXFocusedWindow":@{@"AXRole":@"AXTabGroup"}};
}

static int playbackChecks(void) {
    NSArray *browsers=@[@"com.duckduckgo.macos.browser",@"com.microsoft.edgemac",
        @"com.google.Chrome",@"com.apple.Safari",@"com.brave.Browser",@"org.mozilla.firefox"];
    NSDictionary *urls=@{@"Netflix":@"https://www.netflix.com/watch/123?track=1",
        @"Prime Video":@"https://www.primevideo.com/region/na/detail/abc",
        @"HBO Max":@"https://play.hbomax.com/video/watch/123",
        @"Crunchyroll":@"https://www.crunchyroll.com/es/watch/ABC/episode",
        @"Disney+":@"https://www.disneyplus.com/es-419/play/123",
        @"Apple TV":@"https://tv.apple.com/mx/episode/a/umc.123"};
    NSDictionary *media=@{@"bundle":browsers.firstObject,@"seek":@YES,@"elapsed":@60,@"duration":@120,
                          @"item":@"1",@"timed":@YES,@"title":@"Test"};
    for(NSString *bundle in browsers){
        for(NSString *name in urls){
            NSDictionary *tree=fixture(MTBrowser(bundle),urls[name]);
            NSString *site=MTInspectFixture(bundle,tree)[@"service"];
            check([site isEqual:name]);
            check(MTSeekStep(site,media)==10);
            NSMutableDictionary *typing=tree.mutableCopy;
            typing[@"AXFocusedUIElement"]=@{@"AXRole":@"AXTextField"};
            check(!MTInspectFixture(bundle,typing)[@"service"]);
            typing[@"AXFocusedUIElement"]=@{@"AXRole":@"AXGroup",@"AXEditable":@YES};
            check(!MTInspectFixture(bundle,typing)[@"service"]);
            for(NSString *op in @[@"back",@"next"]){
                BOOL back=[op isEqual:@"back"];
                __block int presses=0,reads=0,writes=0;
                BOOL (^key)(void)=^BOOL{
                    presses++;
                    return [MTKey(site,op)[@"code"] intValue]==(back?123:124);
                };
                double target=back?50:70;
                NSMutableDictionary *after=media.mutableCopy;
                after[@"elapsed"]=@(target);
                NSDictionary *result=MTSeek(op,site,media,key,^NSDictionary *{reads++;return after;},
                                               ^BOOL(double t){writes++;return NO;});
                check([result[@"elapsed"] doubleValue]==target && presses==1 && reads==1 && !writes);
                result=MTSeek(op,site,@{},key,^NSDictionary *{reads++;return @{};},
                              ^BOOL(double t){writes++;return NO;});
                check(!result[@"error"] && presses==2 && reads==1 && !writes);
            }
        }
    }
    check(!MTService(@"https://www.crunchyroll.com/series/123"));
    check(!MTService(@"https://www.crunchyroll.com.invalid/watch/ABC"));
    check([MTService(@"https://tv.apple.com/us/show/example/abc?playableId=123") isEqual:@"Apple TV"]);
    check(MTSeekStep(nil,media)==15);
    check(MTSeekStep(nil,@{@"bundle":@"com.apple.TV"})==10);
    __block int sends=0,writes=0,reads=0;
    BOOL (^key)(void)=^BOOL{sends++;return YES;};
    NSMutableDictionary *moved=media.mutableCopy;
    moved[@"elapsed"]=@70;
    NSDictionary *result=MTSeek(@"next",@"Netflix",media,key,^NSDictionary *{
        return ++reads==1?media:moved;
    },^BOOL(double t){writes++;return t==70;});
    check(!result[@"error"] && sends==1 && writes==1 && reads==2);
    moved[@"item"]=@"2";
    result=MTSeek(@"next",@"Netflix",media,key,^NSDictionary *{return moved;},^BOOL(double t){writes++;return YES;});
    check(sends==2 && writes==1);
    result=MTSeek(@"next",@"Netflix",media,key,^NSDictionary *{return media;},^BOOL(double t){writes++;return YES;});
    check(result[@"error"] && sends==3 && writes==2);
    result=MTSeek(@"next",nil,media,key,^NSDictionary *{return media;},^BOOL(double t){writes++;return YES;});
    check(result[@"error"] && sends==3 && writes==3);
    puts("Simulated 6 browsers x 6 sites, both directions with/without timing, text fields and seek fallback OK");
    return 0;
}

int main(int argc, char **argv) { @autoreleasepool {
    [NSApplication sharedApplication];
    [NSApp setActivationPolicy:NSApplicationActivationPolicyProhibited];
    if(accessChecks() || playbackChecks()) return 1;
    for(NSString *bundle in @[@"com.apple.Safari",@"com.duckduckgo.macos.browser",@"com.google.Chrome",
        @"org.mozilla.firefox",@"com.microsoft.edgemac",@"com.brave.Browser",@"company.thebrowser.Browser"])
        check(MTBrowser(bundle)!=nil);
    check(!MTBrowser(@"com.apple.Terminal"));
    NSDictionary *sites=@{@"https://www.hbomax.com/video/watch/a":@"HBO Max",
        @"https://play.max.com/video/watch/test":@"HBO Max", @"https://www.youtube.com/watch?v=abc":@"YouTube",
        @"https://www.youtube.com/shorts/abc":@"YouTube", @"https://www.disneyplus.com/es-419/play/a":@"Disney+",
        @"https://www.netflix.com/watch/123":@"Netflix",@"https://www.primevideo.com/detail/abc":@"Prime Video",
        @"https://tv.apple.com/mx/episode/a":@"Apple TV",@"https://player.vimeo.com/video/123":@"Vimeo"};
    for(NSString *url in sites) check([MTService(url) isEqual:sites[url]]);
    for(NSString *url in @[@"https://notyoutube.com/watch",@"https://youtube.com.invalid/watch",
        @"https://youtube.com@other.invalid/watch",@"http://netflix.com/watch/1",@"https://www.netflix.com/browse",
        @"https://www.youtube.com/results?search_query=video"])
        check(MTService(url)==nil);
    check([MTKey(@"YouTube",@"toggle")[@"code"] intValue]==40);
    check([MTKey(@"YouTube",@"next")[@"code"] intValue]==37);
    check([MTKey(@"Disney+",@"up")[@"step"] intValue]==10);
    check([MTKey(@"HBO Max",@"down")[@"step"] intValue]==5);
    check(!MTKey(@"YouTube",@"unsupported"));
    NSString *sample=@"http://192.168.1.100:8080/#abcdefghijklmnopqrstuvwx123";
    CIImage *image=[CIImage imageWithData:MTCode(sample).TIFFRepresentation];
    CIDetector *reader=[CIDetector detectorOfType:CIDetectorTypeQRCode context:nil options:@{CIDetectorAccuracy:CIDetectorAccuracyHigh}];
    CIQRCodeFeature *code=(CIQRCodeFeature*)[reader featuresInImage:image].firstObject;
    check([code.messageString isEqual:sample]);
    check(MTAudio(@"state",nil)[@"output"]!=nil);
    puts("Browser profiles, URL validation, shortcuts, QR and audio OK");
    if (argc!=2) return 0;
    NSDictionary *network=MTInterfaces().firstObject;
    check(network!=nil);
    MTServer *s=[MTServer new];
    check([s start:network]);
    check([s.pin length]==6);
    NSData *data=[NSJSONSerialization dataWithJSONObject:@{@"url":s.link,@"pin":s.pin} options:0 error:nil];
    check([data writeToFile:@(argv[1]) atomically:YES]);
    s.endSession=^{[NSApp terminate:nil];};
    [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:90]];
    [s stop];
    return 0;
}}

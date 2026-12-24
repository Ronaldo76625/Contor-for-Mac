#import "../src/Mando.h"
#import <CoreImage/CoreImage.h>
#define check(test) do { if (!(test)){fprintf(stderr,"Failed at line %d\n",__LINE__);return 1;} } while (0)

int main(int argc, char **argv) { @autoreleasepool {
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

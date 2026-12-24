#import "Mando.h"

// The optional adapter is isolated from the UI. It reports only the active media session.
static NSData *invoke(NSArray *arguments) {
    NSBundle *bundle=NSBundle.mainBundle;
    NSString *path=[bundle pathForResource:@"mediaremote-adapter" ofType:@"pl"];
    NSString *framework=[bundle.privateFrameworksPath stringByAppendingPathComponent:@"MediaRemoteAdapter.framework"];
    if(!path || !framework || ![NSFileManager.defaultManager isExecutableFileAtPath:@"/usr/bin/perl"]) return nil;
    NSTask *task=[NSTask new];
    task.executableURL=[NSURL fileURLWithPath:@"/usr/bin/perl"];
    task.environment=@{@"PATH":@"/usr/bin:/bin",@"LANG":@"en_US.UTF-8",@"HOME":NSHomeDirectory()};
    task.arguments=[@[path,framework] arrayByAddingObjectsFromArray:arguments];
    NSPipe *pipe=[NSPipe pipe];
    task.standardOutput=pipe;
    task.standardError=NSFileHandle.fileHandleWithNullDevice;
    if(![task launchAndReturnError:nil]) return nil;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,900*NSEC_PER_MSEC),dispatch_get_global_queue(QOS_CLASS_UTILITY,0),^{
        if(task.running) [task terminate];
    });
    NSData *output=[pipe.fileHandleForReading readDataToEndOfFile];
    [task waitUntilExit];
    return task.terminationStatus==0?output:nil;
}
static BOOL supports(NSDictionary *info,int command) {
    for(NSDictionary *c in info[@"supportedCommands"])
        if([c[@"id"] intValue]==command && [c[@"enabled"] boolValue]) return YES;
    return NO;
}
NSDictionary *MTMedia(void) {
    NSData *raw=invoke(@[@"get",@"--no-artwork",@"--now",@"--allow-missing-title"]);
    if(!raw.length) return @{};
    NSDictionary *info=[NSJSONSerialization JSONObjectWithData:raw options:0 error:nil];
    if(![info isKindOfClass:NSDictionary.class]) return @{};
    NSString *app=info[@"parentApplicationBundleIdentifier"];
    if(![app isKindOfClass:NSString.class]||!app.length) app=info[@"bundleIdentifier"];
    if(![app isKindOfClass:NSString.class] || !app.length) return @{};
    NSString *name=MTBrowser(app);
    if(!name.length) {
        NSRunningApplication *native=[NSRunningApplication runningApplicationsWithBundleIdentifier:app].firstObject;
        name=native.localizedName?:@"Multimedia";
    }
    NSString *title=info[@"title"];
    if(![title isKindOfClass:NSString.class] || !title.length) title=name;
    if(title.length>180) title=[title substringToIndex:[title rangeOfComposedCharacterSequencesForRange:NSMakeRange(0,179)].length];
    NSNumber *d=info[@"duration"], *e=info[@"elapsedTimeNow"]?:info[@"elapsedTime"];
    if(![d isKindOfClass:NSNumber.class] || d.doubleValue<0) d=@0;
    BOOL hasTime=[e isKindOfClass:NSNumber.class] && e.doubleValue>=0;
    id identifier=info[@"contentItemIdentifier"]?:info[@"uniqueIdentifier"]?:title;
    return @{@"item":identifier,@"timed":@(hasTime),@"bundle":app, @"source":name, @"title":title,@"active":@YES,@"duration":d,@"elapsed":hasTime?e:@0,
             @"playing":@([info[@"playing"] boolValue]),@"seek":@(hasTime&&d.doubleValue>0&&supports(info,24)),
             @"toggle":@(supports(info,2)),@"direct":@(supports(info,0)&&supports(info,1))};
}
BOOL MTToggle(NSDictionary *media) {
    if([media[@"direct"] boolValue])
        return invoke(@[@"send",[media[@"playing"] boolValue]?@"1":@"0"])!=nil;
    if([media[@"toggle"] boolValue]) return invoke(@[@"send",@"2"])!=nil;
    return NO;
}
BOOL MTSeekTo(double seconds) {
    return invoke(@[@"seek",@(llround(seconds*1000000)).stringValue])!=nil;
}

int MTSeekStep(NSString *site,NSDictionary *media) {
    if(site || [media[@"bundle"] isEqual:@"com.apple.TV"]) return 10;
    return 15;
}

// Sending an event or completing the adapter process does not confirm playback moved.
// Retry only at the original absolute destination, never with a second relative jump.
NSDictionary *MTSeek(NSString *op,NSString *site,NSDictionary *media,BOOL (^shortcut)(void),
                     NSDictionary *(^readPosition)(void),BOOL (^seekTo)(double)) {
    BOOL canSet=[media[@"seek"] boolValue];
    double start=[media[@"elapsed"] doubleValue], duration=[media[@"duration"] doubleValue];
    int step=MTSeekStep(site,media);
    int sign=[op isEqual:@"back"]?-1:1;
    double target=fmin(fmax(0,duration-.15),fmax(0,start+sign*step));
    if(site){
        if(!shortcut()) return @{@"error":@"Vuelve al vídeo y haz clic en el reproductor."};
        if(![media[@"timed"] boolValue] || duration<=0) return @{};
    } else if(!canSet || !seekTo(target)){
        return @{@"error":@"Este reproductor no permite mover el vídeo desde macOS."};
    }
    if(fabs(target-start)<1) return @{};
    for(int attempt=0;attempt<2;attempt++){
        NSDictionary *after=readPosition();
        if(![after[@"timed"] boolValue] || ![after[@"bundle"] isEqual:media[@"bundle"]] ||
           ![after[@"item"] isEqual:media[@"item"]] || ![after[@"title"] isEqual:media[@"title"]] ||
           fabs([after[@"duration"] doubleValue]-duration)>1) return @{};
        double now=[after[@"elapsed"] doubleValue];
        if((now-start)*sign>=step*.45 || fabs(now-target)<1.5) return @{@"elapsed":@(now)};
        if(!site || attempt || !canSet || ![after[@"seek"] boolValue] ||
           fabs(now-start)>2.5 || !seekTo(target)) break;
    }
    return @{@"error":@"No se confirmó el salto. Haz clic en el vídeo y comprueba si permite avanzar o retroceder."};
}

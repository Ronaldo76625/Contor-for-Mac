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
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,2*NSEC_PER_SEC),dispatch_get_global_queue(QOS_CLASS_UTILITY,0),^{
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
    return @{@"bundle":app, @"source":name, @"title":title,@"active":@YES,@"duration":d,@"elapsed":hasTime?e:@0,
             @"playing":@([info[@"playing"] boolValue]),@"seek":@(hasTime&&d.doubleValue>0&&supports(info,24)),
             @"toggle":@(supports(info,2)),@"direct":@(supports(info,0)&&supports(info,1))};
}
BOOL MTTransport(NSString *op, NSDictionary *media) {
    if([op isEqual:@"toggle"]) {
        if([media[@"direct"] boolValue])
            return invoke(@[@"send",[media[@"playing"] boolValue]?@"1":@"0"])!=nil;
        if([media[@"toggle"] boolValue]) return invoke(@[@"send",@"2"])!=nil;
        return NO;
    }
    if(![media[@"seek"] boolValue]) return NO;
    double seconds=[media[@"elapsed"] doubleValue]+([op isEqual:@"back"]?-15:15);
    seconds=fmin(fmax(0,[media[@"duration"] doubleValue]-.15),fmax(0,seconds));
    return invoke(@[@"seek",@(llround(seconds*1000000)).stringValue])!=nil;
}

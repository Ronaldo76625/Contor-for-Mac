#import "Mando.h"
#import <unistd.h>

static NSDictionary *failure(NSString *message){return @{@"error":message};}
static NSString *cachedService;
static NSNumber *cachedVolume;

static void remember(NSString *identity, NSDictionary *web) {
    if (![cachedService isEqual:identity]) {cachedService=identity; cachedVolume=nil;}
    if (web[@"playerVolume"]) cachedVolume=web[@"playerVolume"];
}

static BOOL sendKey(NSRunningApplication *target,NSString *site,NSString *op) {
    NSNumber *keyCode=MTKey(site,op)[@"code"];
    if(!keyCode || !target.active || target.terminated || !MTAllowed(target.bundleIdentifier,NO)) return NO;
    pid_t pid=target.processIdentifier;
    for(int i=0;i<2;i++){
        CGEventRef key=CGEventCreateKeyboardEvent(NULL,keyCode.intValue,i==0);
        if(!key) return NO;
        BOOL arrow=keyCode.intValue>=123 && keyCode.intValue<=126;
        CGEventSetFlags(key,arrow ? kCGEventFlagMaskSecondaryFn|kCGEventFlagMaskNumericPad : 0);
        CGEventPostToPid(pid,key);
        CFRelease(key);
        if(!i) usleep(14000);
    }
    return YES;
}

static NSDictionary *webVolume(NSString *op, NSNumber *value, NSRunningApplication *browser,
                                NSString *site, NSDictionary *web) {
    if(!site) return failure(@"Deja el vídeo en primer plano y haz clic en el reproductor.");
    if([op isEqual:@"mute"]) {
        if(!sendKey(browser,site,op)) return failure(@"Comprueba el permiso del navegador en la Mac.");
        usleep(85000);
        NSDictionary *after=MTInspect(browser);
        cachedVolume=after[@"playerVolume"];
        return cachedVolume?@{@"playerVolume":cachedVolume,@"muted":@(cachedVolume.intValue==0)}:@{};
    }
    int step=[MTKey(site,@"up")[@"step"] intValue];
    int goal=(int)round(value.doubleValue/step)*step;
    NSNumber *current=web[@"playerVolume"];
    if(!current && !cachedVolume && ![site isEqual:@"HBO Max"]){
        // If the site hides its level, the spring-loaded slider expresses a relative change.
        int count=(int)round((goal-50.0)/step);
        if(!count) return @{};
        for(int i=0;i<abs(count);i++){
            if(i%3==2 && ![MTInspect(browser)[@"service"] isEqual:site]) break;
            if(!sendKey(browser,site,count>0?@"up":@"down")) return failure(@"Vuelve al reproductor en la Mac.");
            usleep(20000);
        }
        usleep(75000);
        cachedVolume=MTInspect(browser)[@"playerVolume"];
        return @{};
    }
    if(!current) {
        NSString *key=cachedVolume && goal>cachedVolume.intValue?@"up":@"down";
        if(!sendKey(browser,site,key)) return failure(@"Vuelve al reproductor en la Mac.");
        usleep(100000);
        current=MTInspect(browser)[@"playerVolume"];
        if(!current){usleep(110000);current=MTInspect(browser)[@"playerVolume"];}
    }
    for(int pass=0;pass<3 && current;pass++){
        int count=(int)round((goal-current.intValue)/(double)step);
        if(!count) break;
        for(int i=0;i<MIN(abs(count),20);i++){
            if(i%4==0 && ![MTInspect(browser)[@"service"] isEqual:site]) return failure(@"El reproductor cambió.");
            if(!sendKey(browser,site,count>0?@"up":@"down")) return failure(@"Vuelve al reproductor en la Mac.");
            usleep(15000);
        }
        usleep(95000);
        NSNumber *read=MTInspect(browser)[@"playerVolume"];
        if([current isEqual:read]) break;
        current=read;
    }
    cachedVolume=current;
    if(!current) return failure(@"El reproductor ocultó su volumen. Toca el vídeo y vuelve a intentarlo.");
    return @{@"playerVolume":current,@"muted":@(current.intValue==0)};
}

static void showAccess(NSString *bundle, BOOL automatic) {
    dispatch_async(dispatch_get_main_queue(), ^{
        [NSNotificationCenter.defaultCenter postNotificationName:@"MTShowAccess" object:bundle
                                                       userInfo:@{@"automatic":@(automatic)}];
    });
}

NSDictionary *MTCommand(NSString *op, NSNumber *value) {
    if(![@[@"state",@"toggle",@"next",@"back",@"level",@"mute",@"allow"] containsObject:op])
        return failure(@"Acción no disponible.");
    NSRunningApplication *front=NSWorkspace.sharedWorkspace.frontmostApplication;
    NSString *browser=MTBrowser(front.bundleIdentifier);
    if([op isEqual:@"allow"]) {
        showAccess(browser?front.bundleIdentifier:nil,NO);
        return @{@"notice":@"En Mando TV, pulsa «Abrir Ajustes» en la Mac."};
    }
    BOOL volume=[op isEqual:@"level"]||[op isEqual:@"mute"];
    NSDictionary *audio=MTAudio(op,value);
    if(volume && (audio[@"error"] || ![audio[@"keys"] boolValue])) return audio;
    NSDictionary *media=volume?@{}:MTMedia();
    BOOL allowed=browser && MTAllowed(front.bundleIdentifier,NO);
    BOOL missing=browser && !allowed && front.active && (!media.count || [media[@"bundle"] isEqual:front.bundleIdentifier]);
    if(missing) showAccess(front.bundleIdentifier,YES);
    NSDictionary *web=allowed?MTInspect(front):@{};
    NSString *site=web[@"service"];
    BOOL otherPlayer=site && media.count && ![front.bundleIdentifier isEqual:media[@"bundle"]];
    if(otherPlayer) media=@{};
    NSString *identity=site?[NSString stringWithFormat:@"%d:%@:%@",front.processIdentifier,site,web[@"title"]?:@""]:nil;
    remember(identity,web);
    NSString *permission=@"En la Mac, pulsa «Abrir Ajustes» en el aviso de Mando TV.";
    if(volume) return missing?failure(permission):webVolume(op,value,front,site,web);
    if(![op isEqual:@"state"]) {
        if([op isEqual:@"toggle"]) {
            if(media.count && MTToggle(media)) return @{};
            if(site && sendKey(front,site,op)) return @{};
        } else if(site || [media[@"seek"] boolValue]) {
            NSDictionary *result=MTSeek(op,site,media,^BOOL{
                return sendKey(front,site,op);
            },^NSDictionary *{
                usleep(230000);
                return MTMedia();
            },^BOOL(double seconds){
                if(site){
                    NSDictionary *current=MTInspect(front);
                    if(![current[@"service"] isEqual:site] ||
                       ![(current[@"title"]?:@"") isEqual:(web[@"title"]?:@"")]) return NO;
                }
                return MTSeekTo(seconds);
            });
            if(!result[@"error"] || !missing) return result;
        }
        return failure(missing?permission:@"Deja el vídeo al frente y haz clic en el reproductor.");
    }
    NSMutableDictionary *state=[audio mutableCopy];
    if(media.count) [state addEntriesFromDictionary:media];
    else if(site) [state addEntriesFromDictionary:web];
    BOOL hasMedia=media.count>0;
    BOOL needsVolume=[audio[@"keys"] boolValue];
    BOOL canSeek=[media[@"seek"] boolValue];
    BOOL wantsPermission=missing || (browser && !allowed && needsVolume);
    state[@"active"]=@(hasMedia||site!=nil);
    state[@"fallback"]=@(!hasMedia);
    state[@"source"]=site?:media[@"source"]?:browser?:@"Mac";
    state[@"title"]=state[@"title"]?:site?:@"Abre un vídeo en la Mac";
    state[@"step"]=@(MTSeekStep(site,media));
    state[@"canSeek"]=@(canSeek||site!=nil);
    state[@"canPlay"]=@(site!=nil||[media[@"toggle"] boolValue]||[media[@"direct"] boolValue]);
    state[@"allow"]=@(wantsPermission);
    state[@"canVolume"]=@(!needsVolume||site!=nil);
    state[@"relative"]=@(needsVolume&&site&&!cachedVolume&&![site isEqual:@"HBO Max"]);
    if(needsVolume && site){
        state[@"volumeStep"]=MTKey(site,@"up")[@"step"];
        if(cachedVolume) {
            state[@"playerVolume"]=cachedVolume;
            state[@"muted"]=@(cachedVolume.intValue==0);
        }
    }
    if(wantsPermission) state[@"help"]=[NSString stringWithFormat:@"Autoriza a Mando TV para controlar %@ en la Mac.",browser];
    else if([web[@"typing"] boolValue]) state[@"help"]=@"Haz clic en el vídeo para salir del campo de texto.";
    else if([web[@"needsFocus"] boolValue] || (browser && allowed && !site && !canSeek))
        state[@"help"]=@"Haz clic en el vídeo y deja esa pestaña al frente.";
    else if(needsVolume&&!site) state[@"help"]=@"Salida de volumen fijo. Deja un vídeo compatible al frente o usa el mando de la TV.";
    else if([state[@"relative"] boolValue]) state[@"help"]=@"Desliza desde el centro para bajar o subir. El reproductor oculta su nivel.";
    else if(!hasMedia&&!site) state[@"help"]=@"Inicia un vídeo y deja el reproductor al frente.";
    [state removeObjectsForKeys:@[@"bundle",@"direct",@"toggle",@"seek",@"service",@"timed",@"item"]];
    return state;
}

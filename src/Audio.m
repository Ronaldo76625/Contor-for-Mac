#import "Mando.h"
#import <CoreAudio/CoreAudio.h>

static BOOL property(AudioDeviceID device, UInt32 selector, void *value, BOOL set) {
    AudioObjectPropertyAddress a={selector,kAudioObjectPropertyScopeOutput,0};
    UInt32 size=4;
    Boolean writable=NO;
    if(AudioObjectIsPropertySettable(device,&a,&writable)||!writable) return NO;
    return (set ? AudioObjectSetPropertyData(device,&a,0,NULL,size,value):
                  AudioObjectGetPropertyData(device,&a,0,NULL,&size,value))==noErr;
}
NSDictionary *MTAudio(NSString *op, NSNumber *level) {
    AudioObjectPropertyAddress a={kAudioHardwarePropertyDefaultOutputDevice,kAudioObjectPropertyScopeGlobal,0};
    AudioDeviceID dev=0; UInt32 size=sizeof(dev);
    if(AudioObjectGetPropertyData(kAudioObjectSystemObject,&a,0,NULL,&size,&dev) || !dev)
        return @{@"output":@"Sin salida",@"keys":@YES};
    CFStringRef name=NULL; size=sizeof(name); a.mSelector=kAudioObjectPropertyName;
    AudioObjectGetPropertyData(dev,&a,0,NULL,&size,&name);
    NSString *label=CFBridgingRelease(name)?:@"Mac";
    Float32 v=0; UInt32 mute=0;
    const UInt32 volKey=kAudioDevicePropertyVolumeScalar,muteKey=kAudioDevicePropertyMute;
    BOOL editable=property(dev,volKey,&v,NO),canMute=property(dev,muteKey,&mute,NO);
    if(editable && [op isEqual:@"level"]) {
        v=level.floatValue/100;
        if(!property(dev,volKey,&v,YES)) return @{@"error":@"La salida de audio cambió. Vuelve a intentarlo."};
        if(canMute && mute && v>0){mute=0;property(dev,muteKey,&mute,YES);}
    } else if(editable && [op isEqual:@"mute"]) {
        if(canMute){mute=!mute;property(dev,muteKey,&mute,YES);}
        else {
            static Float32 beforeMute;
            static AudioDeviceID saved;
            if(v>0){saved=dev;beforeMute=v;v=0;}
            else if(dev==saved) v=beforeMute;
            else return @{@"error":@"Sube el volumen con la barra."};
            property(dev,volKey,&v,YES);
        }
    }
    return @{@"output":label,@"keys":@(!editable),@"muted":@(editable&&(mute||v==0)),
             @"volume":editable?@(lroundf(v*100)):NSNull.null};
}

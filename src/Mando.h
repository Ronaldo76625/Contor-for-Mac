#import <Cocoa/Cocoa.h>
#import <ApplicationServices/ApplicationServices.h>

NSString *MTBrowser(NSString *identifier);
NSString *MTService(NSString *urlString);
NSDictionary *MTKey(NSString *service, NSString *operation);
BOOL MTAllowed(NSString *bundle, BOOL prompt);
NSDictionary *MTInspect(NSRunningApplication *browser);
NSDictionary *MTAudio(NSString *op, NSNumber *level);
NSDictionary *MTMedia(void);
BOOL MTTransport(NSString *op, NSDictionary *media);
NSDictionary *MTCommand(NSString *op, NSNumber *value);
NSImage *MTCode(NSString *url);
NSArray<NSDictionary *> *MTInterfaces(void);

@interface MTServer : NSObject
@property (readonly, copy) NSString *base, *link, *pin;
@property (readonly, strong) NSDate *expires;
@property (copy) void (^paired)(void);
@property (copy) void (^endSession)(void);
- (BOOL)start:(NSDictionary *)network;
- (void)stop;
@end

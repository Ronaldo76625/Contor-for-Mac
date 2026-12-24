#import <Cocoa/Cocoa.h>
#import <ApplicationServices/ApplicationServices.h>

NSString *MTBrowser(NSString *identifier);
NSString *MTService(NSString *urlString);
NSDictionary *MTKey(NSString *service, NSString *operation);
#ifdef MT_TEST
NSDictionary *MTInspectFixture(NSString *bundle,NSDictionary *tree);
#endif
BOOL MTShouldShowAccess(NSString *bundle,BOOL trusted,BOOL alreadyShown,BOOL explicitRequest);
BOOL MTScopedAccess(void);
NSAlert *MTAccessAlert(NSString *bundle, BOOL scoped);
NSURL *MTAccessURL(void);
BOOL MTAllowed(NSString *bundle, BOOL prompt);
NSDictionary *MTInspect(NSRunningApplication *browser);
NSDictionary *MTAudio(NSString *op, NSNumber *level);
NSDictionary *MTMedia(void);
BOOL MTToggle(NSDictionary *media);
BOOL MTSeekTo(double seconds);
int MTSeekStep(NSString *site,NSDictionary *media);
NSDictionary *MTSeek(NSString *op,NSString *site,NSDictionary *media,BOOL (^shortcut)(void),
                     NSDictionary *(^readPosition)(void),BOOL (^seekTo)(double));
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

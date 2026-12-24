#import "Mando.h"
#import <CoreImage/CoreImage.h>

NSImage *MTCode(NSString *url) {
    CIFilter *f=[CIFilter filterWithName:@"CIQRCodeGenerator"];
    [f setValue:[url dataUsingEncoding:NSUTF8StringEncoding] forKey:@"inputMessage"];
    [f setValue:@"M" forKey:@"inputCorrectionLevel"];
    CIImage *q=f.outputImage;
    CIImage *paper=[[CIImage imageWithColor:CIColor.whiteColor] imageByCroppingToRect:NSInsetRect(q.extent,-4,-4)];
    q=[[q imageByCompositingOverImage:paper] imageByApplyingTransform:CGAffineTransformMakeScale(12,12)];
    CGImageRef cg=[[CIContext contextWithOptions:nil] createCGImage:q fromRect:q.extent];
    NSImage *img=[[NSImage alloc] initWithCGImage:cg size:NSMakeSize(224,224)];
    CGImageRelease(cg);
    return img;
}

NSURL *MTAccessURL(void) {
    return [NSURL URLWithString:@"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"];
}

NSAlert *MTAccessAlert(NSString *bundle, BOOL scoped) {
    NSString *name=MTBrowser(bundle);
    if(!name) return nil;
    NSString *language=NSLocale.preferredLanguages.firstObject;
    BOOL english=[language hasPrefix:@"en"];
    NSString *pane=english?@"System & App Protection Override":
        [language hasPrefix:@"es-ES"]?@"Anulación de las protecciones del sistema y las apps":
        @"Anular protección del sistema y de las apps";
    NSString *steps=scoped?[NSString stringWithFormat:
        @"En «%@», selecciona Mando TV. Si falta, pulsa + y añádela desde Aplicaciones.\n\n"
         "Elige solo %@ y marca «%@». Deja desactivado el control de toda la Mac.",
         pane,name,english?@"Always":@"Siempre"]:
        [NSString stringWithFormat:@"En «%@», activa Mando TV. Si falta, pulsa + y añádela desde Aplicaciones. "
         "Esta versión de macOS concede acceso general.",english?@"Accessibility":@"Accesibilidad"];
    NSAlert *alert=[NSAlert new];
    alert.messageText=[NSString stringWithFormat:@"Permite que Mando TV controle %@",name];
    alert.informativeText=[NSString stringWithFormat:
        @"El mando necesita enviar atajos al vídeo para adelantar, retroceder y ajustar el volumen por HDMI.\n\n%@",steps];
    [alert addButtonWithTitle:@"Abrir Ajustes"];
    [alert addButtonWithTitle:@"Ahora no"].keyEquivalent=@"\e";
    return alert;
}

BOOL MTShouldShowAccess(NSString *bundle,BOOL trusted,BOOL alreadyShown,BOOL explicitRequest) {
    return MTBrowser(bundle) && !trusted && (explicitRequest || !alreadyShown);
}

@interface MandoApp : NSObject<NSApplicationDelegate>
@property(strong) NSPanel *panel;
@property(strong) NSStatusItem *item;
@property(strong) MTServer *server;
@property(strong) NSDictionary *network;
@property(strong) NSImageView *code;
@property(strong) NSTextField *address,*pin,*tip,*heading,*detail;
@property(strong) NSPopUpButton *browsers,*networks;
@property(strong) NSButton *permission;
@property(strong) NSMutableSet<NSString *> *accessShown;
@property BOOL paired;
- (void)offerAccess:(NSString *)bundle explicit:(BOOL)explicitRequest;
@end

@implementation MandoApp
- (NSTextField *)label:(NSString *)text rect:(NSRect)rect size:(CGFloat)size bold:(BOOL)bold {
    NSTextField *l=[NSTextField wrappingLabelWithString:text];
    l.frame=rect; l.font=[NSFont systemFontOfSize:size weight:bold?NSFontWeightSemibold:NSFontWeightRegular];
    l.alignment=NSTextAlignmentCenter;
    l.textColor=bold?NSColor.labelColor:NSColor.secondaryLabelColor;
    [self.panel.contentView addSubview:l];
    return l;
}
- (void)buildPanel {
    self.panel=[[NSPanel alloc] initWithContentRect:NSMakeRect(0,0,412,558)
        styleMask:NSWindowStyleMaskTitled|NSWindowStyleMaskClosable|NSWindowStyleMaskNonactivatingPanel
        backing:NSBackingStoreBuffered defer:NO];
    self.panel.title=@"Mando TV";
    self.panel.releasedWhenClosed=NO;
    self.panel.hidesOnDeactivate=NO;
    self.panel.level=NSFloatingWindowLevel;
    self.panel.collectionBehavior=NSWindowCollectionBehaviorMoveToActiveSpace|NSWindowCollectionBehaviorFullScreenAuxiliary;
    self.heading=[self label:@"" rect:NSMakeRect(10,501,392,34) size:24 bold:YES];
    self.detail=[self label:@"" rect:NSMakeRect(10,468,392,30) size:14 bold:NO];
    self.code=[[NSImageView alloc] initWithFrame:NSMakeRect(94,243,224,224)];
    self.code.wantsLayer=YES; self.code.layer.cornerRadius=12; self.code.layer.masksToBounds=YES;
    [self.panel.contentView addSubview:self.code];
    self.address=[self label:@"" rect:NSMakeRect(12,205,388,25) size:16 bold:YES];
    self.address.selectable=YES;
    self.pin=[self label:@"" rect:NSMakeRect(10,174,392,28) size:19 bold:YES];
    self.pin.font=[NSFont monospacedDigitSystemFontOfSize:19 weight:NSFontWeightMedium];
    self.networks=[[NSPopUpButton alloc] initWithFrame:NSMakeRect(96,145,220,26)];
    self.networks.target=self;self.networks.action=@selector(changeNetwork:);
    [self.panel.contentView addSubview:self.networks];
    NSBox *line=[[NSBox alloc] initWithFrame:NSMakeRect(26,134,360,1)];line.boxType=NSBoxSeparator;
    [self.panel.contentView addSubview:line];
    [self label:@"Controles del navegador" rect:NSMakeRect(16,98,380,24) size:15 bold:YES];
    self.browsers=[[NSPopUpButton alloc] initWithFrame:NSMakeRect(48,64,202,29)];
    self.browsers.target=self; self.browsers.action=@selector(selectBrowser:);
    [self.panel.contentView addSubview:self.browsers];
    self.permission=[NSButton buttonWithTitle:@"Autorizar" target:self action:@selector(authorize:)];
    self.permission.frame=NSMakeRect(252,64,116,30);
    [self.panel.contentView addSubview:self.permission];
    self.tip=[self label:@"" rect:NSMakeRect(18,9,376,47) size:12 bold:NO];
    [self.panel center];
}
- (void)updateAccess {
    NSString *bundle=self.browsers.selectedItem.representedObject;
    BOOL ok=MTAllowed(bundle,NO);
    if(ok) [self.accessShown removeObject:bundle];
    self.permission.enabled=bundle!=nil&&!ok;
    self.permission.title=ok?@"Autorizado":@"Autorizar";
    self.tip.stringValue=!bundle?@"Abre un navegador para activar los atajos de vídeo.":
        ok?@"Haz clic en el vídeo y déjalo al frente. Puedes cerrar esta ventana y seguir usando el mando.":
        @"Pulsa «Autorizar» para abrir el permiso de los atajos de vídeo y el volumen por HDMI.";
}
- (void)refreshBrowsers:(BOOL)chooseFront {
    NSString *selected=self.browsers.selectedItem.representedObject;
    NSString *front=NSWorkspace.sharedWorkspace.frontmostApplication.bundleIdentifier;
    if(chooseFront && MTBrowser(front)) selected=front;
    NSMutableArray *ids=[NSMutableArray array];
    for(NSRunningApplication *app in NSWorkspace.sharedWorkspace.runningApplications){
        NSString *bundle=app.bundleIdentifier;
        if(MTBrowser(bundle) && ![ids containsObject:bundle]) [ids addObject:bundle];
    }
    [ids sortUsingSelector:@selector(compare:)];
    if(![ids isEqual:[self.browsers.itemArray valueForKey:@"representedObject"]]){
        [self.browsers removeAllItems];
        for(NSString *bundle in ids) {
            NSMenuItem *item=[[NSMenuItem alloc] initWithTitle:MTBrowser(bundle) action:nil keyEquivalent:@""];
            item.representedObject=bundle;
            [self.browsers.menu addItem:item];
        }
    }
    if([ids containsObject:selected]) [self.browsers selectItemAtIndex:[ids indexOfObject:selected]];
    self.browsers.enabled=ids.count>0;
    [self updateAccess];
}
- (void)selectBrowser:(id)sender {
    [self updateAccess];
    [self offerAccess:self.browsers.selectedItem.representedObject explicit:NO];
}
- (void)authorize:(id)sender {
    [self offerAccess:self.browsers.selectedItem.representedObject explicit:YES];
}
- (void)offerAccess:(NSString *)bundle explicit:(BOOL)explicitRequest {
    if(!bundle || self.panel.attachedSheet ||
       !MTShouldShowAccess(bundle,MTAllowed(bundle,NO),[self.accessShown containsObject:bundle],explicitRequest)) return;
    [self.accessShown addObject:bundle];
    NSAlert *alert=MTAccessAlert(bundle,MTScopedAccess());
    [self.panel orderFrontRegardless];
    [alert beginSheetModalForWindow:self.panel completionHandler:^(NSModalResponse response) {
        if(self.paired) [self.panel orderOut:nil];
        if(response!=NSAlertFirstButtonReturn) return;
        if(MTAllowed(bundle,NO)){[self updateAccess];return;}
        // The OS prompt is asynchronous. Opening the pane also handles a previous denial.
        MTAllowed(bundle,YES);
        self.panel.level=NSNormalWindowLevel;
        if(![NSWorkspace.sharedWorkspace openURL:MTAccessURL()]){
            [NSWorkspace.sharedWorkspace openURL:[NSURL URLWithString:@"x-apple.systempreferences:com.apple.preference.security"]];
            self.tip.stringValue=@"Busca el permiso indicado en Privacidad y seguridad.";
        }
    }];
}
- (void)show:(id)sender {
    self.panel.level=NSFloatingWindowLevel;
    [self refreshBrowsers:YES];
    [self.panel orderFrontRegardless];
}
- (void)showAccess:(id)sender {
    NSNotification *note=[sender isKindOfClass:NSNotification.class]?sender:nil;
    NSString *bundle=note.object?:NSWorkspace.sharedWorkspace.frontmostApplication.bundleIdentifier;
    BOOL automatic=[note.userInfo[@"automatic"] boolValue];
    if(automatic && (![bundle isEqual:NSWorkspace.sharedWorkspace.frontmostApplication.bundleIdentifier] ||
       [self.accessShown containsObject:bundle] || MTAllowed(bundle,NO))) return;
    if(self.panel.attachedSheet) { [self.panel orderFrontRegardless]; return; }
    [self show:nil];
    if(MTBrowser(bundle) && ![bundle isEqual:self.browsers.selectedItem.representedObject]) {
        NSInteger index=[self.browsers indexOfItemWithRepresentedObject:bundle];
        if(index<0) return;
        [self.browsers selectItemAtIndex:index];
        [self updateAccess];
    }
    if(!MTBrowser(bundle) && self.browsers.numberOfItems!=1) {
        if(self.browsers.numberOfItems) self.tip.stringValue=@"Elige el navegador del vídeo y pulsa «Autorizar».";
        return;
    }
    [self offerAccess:self.browsers.selectedItem.representedObject explicit:!automatic];
}
- (void)changeNetwork:(id)sender {
    self.network=nil; [self updateNetwork];
}
- (void)updateNetwork {
    NSArray *all=MTInterfaces();
    NSDictionary *selected=self.networks.selectedItem.representedObject;
    if(![all isEqual:[self.networks.itemArray valueForKey:@"representedObject"]]){
        [self.networks removeAllItems];
        for(NSDictionary *entry in all){
            [self.networks addItemWithTitle:[NSString stringWithFormat:@"%@ · %@",entry[@"name"],entry[@"ip"]]];
            self.networks.lastItem.representedObject=entry;
        }
        if([all containsObject:selected]) [self.networks selectItemAtIndex:[all indexOfObject:selected]];
    }
    self.networks.hidden=all.count<2;
    NSDictionary *next=self.networks.selectedItem.representedObject;
    if(self.server && [self.network isEqual:next]) return;
    BOOL changed=self.server!=nil;
    [self.server stop]; self.server=nil;
    self.paired=NO;
    self.network=next;
    MTServer *session=[MTServer new];
    if(next && [session start:next]){
        self.server=session;
        __weak MandoApp *weak=self;
        __weak MTServer *source=session;
        session.paired=^{
            if(!source || weak.server!=source) return;
            weak.paired=YES;
            if(!weak.panel.attachedSheet) [weak.panel orderOut:nil];
        };
        session.endSession=^{ if(source && weak.server==source) [NSApp terminate:nil]; };
        self.code.image=MTCode(session.link);
        self.heading.stringValue=@"Escanea con tu móvil";
        self.detail.stringValue=@"Conéctalo a la misma red Wi-Fi que la Mac.";
        self.address.stringValue=session.base;
        self.pin.stringValue=[@"Código   " stringByAppendingString:session.pin];
        if(changed) [self show:nil];
    } else {
        self.code.image=[NSImage imageWithSystemSymbolName:@"wifi.slash" accessibilityDescription:@"Sin conexión"];
        self.heading.stringValue=next?@"No se pudo conectar":@"Conecta la Mac a la red";
        self.detail.stringValue=@"Usa una red doméstica con Wi-Fi o Ethernet.";
        self.pin.stringValue=@"";
        self.address.stringValue=@"Reintentando automáticamente…";
    }
}
- (void)applicationDidFinishLaunching:(NSNotification *)note {
    self.item=[NSStatusBar.systemStatusBar statusItemWithLength:NSVariableStatusItemLength];
    self.item.button.image=[NSImage imageWithSystemSymbolName:@"appletvremote.gen4" accessibilityDescription:@"Mando TV"];
    if(!self.item.button.image) self.item.button.title=@"TV";
    self.item.button.toolTip=@"Mando TV";
    NSMenu *menu=[NSMenu new];
    [menu addItemWithTitle:@"Conectar móvil…" action:@selector(show:) keyEquivalent:@""].target=self;
    [menu addItemWithTitle:@"Permisos del navegador…" action:@selector(showAccess:) keyEquivalent:@""].target=self;
    [menu addItemWithTitle:@"Renovar código" action:@selector(rotate:) keyEquivalent:@""].target=self;
    [menu addItem:NSMenuItem.separatorItem];
    [menu addItemWithTitle:@"Salir de Mando TV" action:@selector(terminate:) keyEquivalent:@"q"].target=NSApp;
    self.item.menu=menu;
    self.accessShown=[NSMutableSet set];
    [self buildPanel];
    [self updateNetwork];
    [self show:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(showAccess:) name:@"MTShowAccess" object:nil];
    if(self.browsers.numberOfItems==1 || MTBrowser(NSWorkspace.sharedWorkspace.frontmostApplication.bundleIdentifier))
        [self offerAccess:self.browsers.selectedItem.representedObject explicit:NO];
    [NSTimer scheduledTimerWithTimeInterval:3 repeats:YES block:^(NSTimer *timer){
        if(self.server && self.server.expires.timeIntervalSinceNow<=0){[NSApp terminate:nil];return;}
        [self updateNetwork];
        if(self.panel.visible && !self.panel.attachedSheet) [self refreshBrowsers:NO];
    }];
}
- (void)rotate:(id)sender {self.network=nil;[self updateNetwork];[self show:nil];}
- (BOOL)applicationShouldHandleReopen:(NSApplication *)sender hasVisibleWindows:(BOOL)flag {
    [self show:nil];return YES;
}
- (void)applicationWillTerminate:(NSNotification *)note {[self.server stop];}
@end

#ifndef MT_TEST
int main(void) { @autoreleasepool {
    [NSApplication sharedApplication];
    [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
    MandoApp *app=[MandoApp new]; NSApp.delegate=app;
    [NSApp run];
    return 0;
} }
#endif

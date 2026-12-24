#import <AppKit/AppKit.h>
static NSColor *color(int c) {
    return [NSColor colorWithSRGBRed:((c>>16)&255)/255. green:((c>>8)&255)/255. blue:(c&255)/255. alpha:1];
}
static void paint(int w,int h,CGFloat scale,NSString *name,void (^draw)(void)) {
    NSBitmapImageRep *rep=[[NSBitmapImageRep alloc] initWithBitmapDataPlanes:nil pixelsWide:w*scale pixelsHigh:h*scale
        bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
    rep.size=NSMakeSize(w,h);
    [NSGraphicsContext saveGraphicsState];
    NSGraphicsContext.currentContext=[NSGraphicsContext graphicsContextWithBitmapImageRep:rep];
    draw();
    [NSGraphicsContext restoreGraphicsState];
    if(w==1024)rep.size=NSMakeSize(w*scale,h*scale);
    [[rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}] writeToFile:name atomically:YES];
}
static void rounded(NSRect r,int radius,int fill) {
    [color(fill) setFill];
    [[NSBezierPath bezierPathWithRoundedRect:r xRadius:radius yRadius:radius] fill];
}
static void title(NSString *text,CGFloat y,int size,CGFloat weight,int c) {
    NSDictionary *style=@{NSFontAttributeName:[NSFont systemFontOfSize:size weight:weight],NSForegroundColorAttributeName:color(c)};
    [text drawAtPoint:NSMakePoint(round((640-[text sizeWithAttributes:style].width)/2),y) withAttributes:style];
}
int main(void){ @autoreleasepool{
    [NSFileManager.defaultManager createDirectoryAtPath:@"build/MandoTV.iconset" withIntermediateDirectories:YES attributes:nil error:nil];
    for (NSNumber *num in @[@16,@32,@128,@256,@512]) for(int s=1;s<=2;s++){
        int a=num.intValue;
        NSString *name=[NSString stringWithFormat:@"build/MandoTV.iconset/icon_%dx%d%@.png",a,a,s==1?@"":@"@2x"];
        paint(1024,1024,a*s/1024.,name,^{
            NSBezierPath *base=[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(97,97,830,830) xRadius:192 yRadius:192];
            [[NSGraphicsContext currentContext] saveGraphicsState];
            NSShadow *shadow=[NSShadow new];shadow.shadowBlurRadius=32; shadow.shadowOffset=NSMakeSize(0,-18);
            shadow.shadowColor=[NSColor colorWithWhite:0 alpha:.28];[shadow set];
            [base fill];
            [[NSGraphicsContext currentContext] restoreGraphicsState];
            [[[NSGradient alloc] initWithStartingColor:color(0x252c3b) endingColor:color(0x0b1019)] drawInBezierPath:base angle:-90];
            rounded(NSMakeRect(208,331,608,414),83,0x9bf6ce);
            rounded(NSMakeRect(258,381,508,314),42,0x121d26);
            rounded(NSMakeRect(386,233,252,47),23,0x9bf6ce);
            NSBezierPath *triangle=[NSBezierPath bezierPath];
            [triangle moveToPoint:NSMakePoint(461,620)];[triangle lineToPoint:NSMakePoint(596,538)];
            [triangle lineToPoint:NSMakePoint(461,456)];[triangle closePath];
            [color(0x9bf6ce) set];triangle.lineJoinStyle=NSLineJoinStyleRound;triangle.lineWidth=26;
            [triangle stroke];[triangle fill];
        });
    }
    for(int factor=1;factor<=2;factor++) paint(640,418,factor,factor==1?@"build/Install.png":@"build/Install@2x.png",^{
        rounded(NSMakeRect(0,0,640,418),0,0xf2f6f6);
        title(@"Instala Mando TV",356,28,NSFontWeightBold,0x131e28);
        title(@"Arrastra el icono a Aplicaciones y abre la app desde allí.",320,16,NSFontWeightRegular,0x344455);
        rounded(NSMakeRect(278,204,84,44),22,0xb5efd9);
        [color(0x155442) set];
        NSBezierPath *arrow=[NSBezierPath bezierPath];
        arrow.lineWidth=3; arrow.lineCapStyle=NSLineCapStyleRound;arrow.lineJoinStyle=NSLineJoinStyleRound;
        [arrow moveToPoint:NSMakePoint(303,226)];[arrow lineToPoint:NSMakePoint(337,226)];
        [arrow moveToPoint:NSMakePoint(328,235)];[arrow lineToPoint:NSMakePoint(337,226)];
        [arrow lineToPoint:NSMakePoint(328,217)];[arrow stroke];
        rounded(NSMakeRect(40,105,560,1),0,0xd0dce0);
        title(@"Conecta el móvil a la misma red Wi-Fi y escanea el QR.",67,15,NSFontWeightMedium,0x1c3040);
        title(@"Si macOS bloquea la apertura, revisa Ajustes del Sistema → Privacidad y seguridad.",32,13,NSFontWeightRegular,0x495b69);
    });
    return 0;
}}

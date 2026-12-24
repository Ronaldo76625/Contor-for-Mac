#import "Mando.h"
#import <SystemConfiguration/SystemConfiguration.h>
#import <arpa/inet.h>
#import <ifaddrs.h>
#import <net/if.h>
#import <netinet/tcp.h>
#import <sys/socket.h>
#import <unistd.h>

static BOOL localAddress(uint32_t n) {
    return (n>>24)==10 || (n>>20)==0xac1 || (n>>16)==0xc0a8;
}

NSArray *MTInterfaces(void) {
    struct ifaddrs *list=NULL;
    if (getifaddrs(&list)) return @[];
    NSDictionary *route=CFBridgingRelease(SCDynamicStoreCopyValue(NULL,CFSTR("State:/Network/Global/IPv4")));
    NSMutableArray *found=[NSMutableArray array];
    for (struct ifaddrs *p=list;p;p=p->ifa_next) {
        if (!p->ifa_addr || !p->ifa_netmask || p->ifa_addr->sa_family!=AF_INET ||
            !(p->ifa_flags&IFF_UP) || !(p->ifa_flags&IFF_RUNNING) ||
            (p->ifa_flags&(IFF_LOOPBACK|IFF_POINTOPOINT))) continue;
        NSString *name=@(p->ifa_name);
        if (![name hasPrefix:@"en"] && ![name hasPrefix:@"bridge"]) continue;
        struct in_addr addr=((struct sockaddr_in *)p->ifa_addr)->sin_addr;
        uint32_t mask=ntohl(((struct sockaddr_in *)p->ifa_netmask)->sin_addr.s_addr);
        if (!localAddress(ntohl(addr.s_addr)) || !mask) continue;
        char address[INET_ADDRSTRLEN];
        if(!inet_ntop(AF_INET,&addr,address,sizeof(address))) continue;
        NSDictionary *entry=@{@"ip":@(address),@"mask":@(mask),@"name":name};
        if ([name isEqual:route[@"PrimaryInterface"]]) [found insertObject:entry atIndex:0];
        else [found addObject:entry];
    }
    freeifaddrs(list);
    return found;
}

// Accept exactly one bounded request per socket. No path is read from disk.
static NSData *readRequest(int fd, NSString **request, NSDictionary **headers) {
    char buf[9216];
    size_t count=0;
    double limit=NSProcessInfo.processInfo.systemUptime+5;
    while(count<sizeof(buf) && NSProcessInfo.processInfo.systemUptime<limit){
        ssize_t n=recv(fd,buf+count,sizeof(buf)-count,0);
        if(n<=0) return nil;
        count+=n;
        const char *end=memmem(buf,count,"\r\n\r\n",4);
        if(!end) continue;
        if(end-buf>8192) return nil;
        NSString *text=[[NSString alloc] initWithBytes:buf length:end-buf encoding:NSISOLatin1StringEncoding];
        NSArray *lines=[text componentsSeparatedByString:@"\r\n"];
        *request=lines.firstObject;
        NSMutableDictionary *fields=[NSMutableDictionary dictionary];
        for(NSUInteger i=1;i<lines.count;i++) {
            NSString *line=lines[i]; NSRange colon=[line rangeOfString:@":"];
            if(!colon.length || !colon.location) return nil;
            NSString *key=[line substringToIndex:colon.location].lowercaseString;
            if(fields[key]) return nil;
            fields[key]=[[line substringFromIndex:colon.location+1] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
        }
        if (fields[@"transfer-encoding"]) return nil;
        NSString *length=fields[@"content-length"]?:@"0";
        if(!length.length || length.length>3 || [length rangeOfCharacterFromSet:NSCharacterSet.decimalDigitCharacterSet.invertedSet].location!=NSNotFound) return nil;
        size_t len=length.integerValue, offset=(size_t)(end-buf)+4;
        if(len>512 || count>offset+len) return nil;
        if(count<offset+len) continue;
        *headers=fields;
        return [NSData dataWithBytes:buf+offset length:len];
    }
    return nil;
}
static void reply(int fd, int code, id payload) {
    BOOL html=[payload isKindOfClass:NSData.class];
    NSData *body=html?payload:[NSJSONSerialization dataWithJSONObject:payload options:0 error:nil];
    NSString *h=[NSString stringWithFormat:
        @"HTTP/1.1 %d %@\r\nConnection: close\r\nContent-Length: %lu\r\nContent-Type: %@; charset=utf-8\r\n"
         "Cache-Control: no-store\r\nReferrer-Policy: no-referrer\r\nX-Content-Type-Options: nosniff\r\n"
         "Content-Security-Policy: default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; connect-src 'self'; img-src data:; frame-ancestors 'none'; base-uri 'none'; form-action 'none'\r\n\r\n",
         code,code==200?@"OK":@"Error",(unsigned long)body.length,html?@"text/html":@"application/json"];
    NSMutableData *bytes=[[h dataUsingEncoding:NSUTF8StringEncoding] mutableCopy];
    [bytes appendData:body];
    for(NSUInteger i=0;i<bytes.length;) {
        ssize_t n=send(fd,((const char *)bytes.bytes)+i,bytes.length-i,0);
        if(n<1) return;
        i+=n;
    }
}

@implementation MTServer {
    dispatch_source_t _listener;
    dispatch_semaphore_t _pool;
    dispatch_queue_t _commands;
    NSString *_host, *_token;
    NSData *_page;
    NSMutableArray<NSDate *> *_errors;
    BOOL _closed, _pairedOnce;
}
- (BOOL)start:(NSDictionary *)network {
    _page=[NSData dataWithContentsOfURL:[NSBundle.mainBundle URLForResource:@"index" withExtension:@"html"]];
    if(!_page) return NO;
    struct sockaddr_in a={.sin_len=sizeof(a),.sin_family=AF_INET,.sin_port=htons(8080)};
    NSString *ip=network[@"ip"];
    if(!inet_aton(ip.UTF8String,&a.sin_addr)) return NO;
    uint32_t mask=[network[@"mask"] unsignedIntValue], local=ntohl(a.sin_addr.s_addr);
    int fd=socket(AF_INET,SOCK_STREAM,0);
    if(fd<0) return NO;
    int yes=1;
    setsockopt(fd,SOL_SOCKET,SO_REUSEADDR,&yes,sizeof(yes));
    if(bind(fd,(struct sockaddr *)&a,sizeof(a))) {
        a.sin_port=0;
        if(bind(fd,(struct sockaddr *)&a,sizeof(a))){close(fd);return NO;}
    }
    socklen_t len=sizeof(a);
    if(getsockname(fd,(struct sockaddr *)&a,&len)||listen(fd,16)||fcntl(fd,F_SETFL,O_NONBLOCK)){
        close(fd);return NO;
    }
    _host=[NSString stringWithFormat:@"%@:%d",ip,ntohs(a.sin_port)];
    _base=[NSString stringWithFormat:@"http://%@",_host];
    unsigned char random[24]; arc4random_buf(random,sizeof random);
    _token=[[[[NSData dataWithBytes:random length:sizeof random] base64EncodedStringWithOptions:0]
        stringByReplacingOccurrencesOfString:@"+" withString:@"-"] stringByReplacingOccurrencesOfString:@"/" withString:@"_"];
    _link=[_base stringByAppendingFormat:@"/#%@",_token];
    _pin=[NSString stringWithFormat:@"%06u",arc4random_uniform(900000)+100000];
    _expires=[NSDate dateWithTimeIntervalSinceNow:21600];
    _errors=[NSMutableArray array];
    _commands=dispatch_queue_create("tv.mando.controls",DISPATCH_QUEUE_SERIAL);
    _pool=dispatch_semaphore_create(12);
    dispatch_queue_t work=dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0);
    _listener=dispatch_source_create(DISPATCH_SOURCE_TYPE_READ,fd,0,dispatch_queue_create("tv.mando.listener",0));
    __weak MTServer *weak=self;
    dispatch_source_set_event_handler(_listener,^{
        MTServer *server=weak;
        if(!server) return;
        struct sockaddr_in peer={0}; socklen_t plen=sizeof(peer);
        int client=accept(fd,(struct sockaddr *)&peer,&plen);
        if(client<0) return;
        uint32_t addr=ntohl(peer.sin_addr.s_addr);
        if(!localAddress(addr) || (addr&mask)!=(local&mask) || dispatch_semaphore_wait(server->_pool,DISPATCH_TIME_NOW)) {
            close(client); return;
        }
        dispatch_async(work,^{ @autoreleasepool {
            int yes=1; struct timeval timeout={4,0};
            fcntl(client,F_SETFL,0);
            setsockopt(client,SOL_SOCKET,SO_NOSIGPIPE,&yes,sizeof(yes));
            setsockopt(client,IPPROTO_TCP,TCP_NODELAY,&yes,sizeof(yes));
            setsockopt(client,SOL_SOCKET,SO_RCVTIMEO,&timeout,sizeof(timeout));
            setsockopt(client,SOL_SOCKET,SO_SNDTIMEO,&timeout,sizeof(timeout));
            [server serve:client];
            close(client);
            dispatch_semaphore_signal(server->_pool);
        }});
    });
    dispatch_source_set_cancel_handler(_listener,^{close(fd);});
    dispatch_resume(_listener);
    return YES;
}
- (void)stop {
    @synchronized(self){_closed=YES;}
    if(_listener){dispatch_source_cancel(_listener);_listener=nil;}
}
- (void)serve:(int)fd {
    NSString *line=nil; NSDictionary *headers=nil;
    NSData *body=readRequest(fd,&line,&headers);
    if (!body || ![headers[@"host"] isEqual:_host]) {reply(fd,400,@{});return;}
    if([line isEqual:@"GET / HTTP/1.1"]){reply(fd,200,_page);return;}
    if(![line isEqual:@"POST /control HTTP/1.1"] ||
        (headers[@"origin"] && ![headers[@"origin"] isEqual:_base]) ||
        ![headers[@"content-type"] isEqual:@"application/json"]){reply(fd,403,@{});return;}
    id json=[NSJSONSerialization JSONObjectWithData:body options:0 error:nil];
    if(![json isKindOfClass:NSDictionary.class] || ![json[@"op"] isKindOfClass:NSString.class]){reply(fd,400,@{});return;}
    NSString *op=json[@"op"];
    @synchronized(self) {
        if (_closed || _expires.timeIntervalSinceNow<=0) {reply(fd,410,@{});return;}
        if([op isEqual:@"pair"]){
            while(_errors.count && _errors.firstObject.timeIntervalSinceNow < -60) [_errors removeObjectAtIndex:0];
            if(_errors.count>=8){reply(fd,429,@{});return;}
            if(![_pin isEqual:json[@"pin"]]){[_errors addObject:NSDate.date];reply(fd,401,@{});return;}
            reply(fd,200,@{@"key":_token});return;
        }
        if(![_token isEqual:headers[@"x-mando"]]){reply(fd,401,@{});return;}
        if(!_pairedOnce){_pairedOnce=YES;if(self.paired) dispatch_async(dispatch_get_main_queue(),self.paired);}
    }
    if([op isEqual:@"off"]){
        reply(fd,200,@{@"off":@YES});
        if(self.endSession) dispatch_async(dispatch_get_main_queue(),self.endSession);
        return;
    }
    NSNumber *v=json[@"value"];
    if([op isEqual:@"level"] && (![v isKindOfClass:NSNumber.class] || CFGetTypeID((__bridge CFTypeRef)v)==CFBooleanGetTypeID() ||
        v.doubleValue<0 || v.doubleValue>100 || v.doubleValue!=v.intValue)){reply(fd,400,@{@"error":@"Nivel no válido."});return;}
    __block NSDictionary *response=nil;
    double deadline=NSProcessInfo.processInfo.systemUptime+2.5;
    dispatch_sync(_commands, ^{
        @synchronized(self) {if(self->_closed || self->_expires.timeIntervalSinceNow<=0) return;}
        if(NSProcessInfo.processInfo.systemUptime>deadline) return;
        response=MTCommand(op,v);
    });
    reply(fd,response?200:503,response?:@{@"error":@"Vuelve a intentarlo."});
}
@end

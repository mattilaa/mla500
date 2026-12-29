// The window, input and GPU of mla500 with Apple's frameworks. mlang cannot call Objective-C, so
// this file has a C interface, used by src/video/screen.mla. Except for the display link, all of it
// runs on the main thread. Functions that can fail return a message, or "" if all is well.
//
// Events have the layout of SDL's, so that both versions share the code that reads them.

#import <Carbon/Carbon.h>
#import <Cocoa/Cocoa.h>
#import <ImageIO/ImageIO.h>
#import <Metal/Metal.h>
#import <QuartzCore/QuartzCore.h>

enum { WIDTH = 720, FIELD = 288, EVENTS = 256, UPLOADS = 4 };
enum { QUIT = 0x100, KEY_DOWN = 0x300, KEY_UP, MOTION = 0x400, BUTTON_DOWN, BUTTON_UP, DROP = 0x1000 };
enum { LEFT_COMMAND = 0x0400, CAPS_LOCK = 0x2000 };

typedef union {
    uint8_t bytes[128];
    uint32_t words[32];
    float numbers[32];
    uint64_t longs[16];
} Event;

@interface Window : NSWindow
@end
@interface View : NSView
@end
@interface Delegate : NSObject <NSApplicationDelegate, NSWindowDelegate>
@end
@interface Ticker : NSObject
@end

static Window *window;
static CAMetalLayer *layer;
static Delegate *delegate;
static id<MTLDevice> device;
static id<MTLCommandQueue> queue;
static id<MTLRenderPipelineState> linear_pass, display_pass;
static id<MTLSamplerState> sampler;
static id<MTLTexture> pictures, linear, target;
static id<MTLBuffer> uploads[UPLOADS];
static id<MTLCommandBuffer> last_work;
static int next_upload;
static float settings[16];
static BOOL drawn;

static Event events[EVENTS];
static unsigned first_event, last_event;
static BOOL keys_down[256];
static unsigned buttons_down;
static BOOL capture_wanted, captured, fullscreen;

// The refresh rate a display should have in full screen, or a multiple of it, and the mode to go
// back to.
static double wanted_rate = 50;
static CGDirectDisplayID changed_display;
static CGDisplayModeRef usual_mode;

static NSCondition *tick;
static uint64_t ticks;

static const char *message(NSString *text) { return strdup(text.UTF8String); }

// ---- events ----

static void push(const Event *event)
{
    if (last_event - first_event < EVENTS) events[last_event++ % EVENTS] = *event;
}

static void push_key(BOOL down, unsigned scancode, unsigned letter, unsigned modifiers, BOOL again)
{
    Event event = {0};
    event.words[0] = down ? KEY_DOWN : KEY_UP;
    event.words[6] = scancode;
    event.words[7] = letter;
    event.words[8] = modifiers;
    event.bytes[37] = again;
    keys_down[scancode & 255] = down;
    push(&event);
}

static void push_button(BOOL down, int button)
{
    Event event = {0};
    event.words[0] = down ? BUTTON_DOWN : BUTTON_UP;
    event.bytes[24] = (uint8_t)button;
    buttons_down = down ? buttons_down | 1u << button : buttons_down & ~(1u << button);
    push(&event);
}

// macOS key codes to USB ones, which name key positions as SDL's scancodes do.
static unsigned scancode_of(unsigned key)
{
    static const uint8_t codes[128] = {
        [kVK_ANSI_A] = 4, [kVK_ANSI_B] = 5, [kVK_ANSI_C] = 6, [kVK_ANSI_D] = 7, [kVK_ANSI_E] = 8,
        [kVK_ANSI_F] = 9, [kVK_ANSI_G] = 10, [kVK_ANSI_H] = 11, [kVK_ANSI_I] = 12, [kVK_ANSI_J] = 13,
        [kVK_ANSI_K] = 14, [kVK_ANSI_L] = 15, [kVK_ANSI_M] = 16, [kVK_ANSI_N] = 17, [kVK_ANSI_O] = 18,
        [kVK_ANSI_P] = 19, [kVK_ANSI_Q] = 20, [kVK_ANSI_R] = 21, [kVK_ANSI_S] = 22, [kVK_ANSI_T] = 23,
        [kVK_ANSI_U] = 24, [kVK_ANSI_V] = 25, [kVK_ANSI_W] = 26, [kVK_ANSI_X] = 27, [kVK_ANSI_Y] = 28,
        [kVK_ANSI_Z] = 29,
        [kVK_ANSI_1] = 30, [kVK_ANSI_2] = 31, [kVK_ANSI_3] = 32, [kVK_ANSI_4] = 33, [kVK_ANSI_5] = 34,
        [kVK_ANSI_6] = 35, [kVK_ANSI_7] = 36, [kVK_ANSI_8] = 37, [kVK_ANSI_9] = 38, [kVK_ANSI_0] = 39,
        [kVK_Return] = 40, [kVK_Escape] = 41, [kVK_Delete] = 42, [kVK_Tab] = 43, [kVK_Space] = 44,
        [kVK_ANSI_Minus] = 45, [kVK_ANSI_Equal] = 46, [kVK_ANSI_LeftBracket] = 47,
        [kVK_ANSI_RightBracket] = 48, [kVK_ANSI_Backslash] = 49, [kVK_ANSI_Semicolon] = 51,
        [kVK_ANSI_Quote] = 52, [kVK_ANSI_Grave] = 53, [kVK_ANSI_Comma] = 54, [kVK_ANSI_Period] = 55,
        [kVK_ANSI_Slash] = 56, [kVK_CapsLock] = 57,
        [kVK_F1] = 58, [kVK_F2] = 59, [kVK_F3] = 60, [kVK_F4] = 61, [kVK_F5] = 62, [kVK_F6] = 63,
        [kVK_F7] = 64, [kVK_F8] = 65, [kVK_F9] = 66, [kVK_F10] = 67, [kVK_F11] = 68, [kVK_F12] = 69,
        [kVK_Help] = 73, [kVK_Home] = 74, [kVK_PageUp] = 75, [kVK_ForwardDelete] = 76, [kVK_End] = 77,
        [kVK_PageDown] = 78, [kVK_RightArrow] = 79, [kVK_LeftArrow] = 80, [kVK_DownArrow] = 81,
        [kVK_UpArrow] = 82,
        [kVK_ANSI_KeypadClear] = 83, [kVK_ANSI_KeypadDivide] = 84, [kVK_ANSI_KeypadMultiply] = 85,
        [kVK_ANSI_KeypadMinus] = 86, [kVK_ANSI_KeypadPlus] = 87, [kVK_ANSI_KeypadEnter] = 88,
        [kVK_ANSI_Keypad1] = 89, [kVK_ANSI_Keypad2] = 90, [kVK_ANSI_Keypad3] = 91,
        [kVK_ANSI_Keypad4] = 92, [kVK_ANSI_Keypad5] = 93, [kVK_ANSI_Keypad6] = 94,
        [kVK_ANSI_Keypad7] = 95, [kVK_ANSI_Keypad8] = 96, [kVK_ANSI_Keypad9] = 97,
        [kVK_ANSI_Keypad0] = 98, [kVK_ANSI_KeypadDecimal] = 99, [kVK_ISO_Section] = 100,
        [kVK_Control] = 224, [kVK_Shift] = 225, [kVK_Option] = 226, [kVK_Command] = 227,
        [kVK_RightControl] = 228, [kVK_RightShift] = 229, [kVK_RightOption] = 230, [kVK_RightCommand] = 231,
    };
    // European keyboards report these two the other way round.
    if ((key == kVK_ISO_Section || key == kVK_ANSI_Grave) && KBGetLayoutType(LMGetKbdType()) == kKeyboardISO)
        key = kVK_ISO_Section + kVK_ANSI_Grave - key;
    return key < 128 ? codes[key] : 0;
}

static unsigned modifiers_of(NSEvent *event)
{
    return (event.modifierFlags & NX_DEVICELCMDKEYMASK ? LEFT_COMMAND : 0)
        | (event.modifierFlags & NSEventModifierFlagCapsLock ? CAPS_LOCK : 0);
}

static void modifier_changed(NSEvent *event)
{
    unsigned scancode = scancode_of(event.keyCode);
    unsigned modifiers = modifiers_of(event);
    if (scancode == 57) {
        push_key(YES, scancode, 0, modifiers, NO);
        keys_down[57] = NO;
        return;
    }
    static const unsigned long masks[8] = {NX_DEVICELCTLKEYMASK, NX_DEVICELSHIFTKEYMASK, NX_DEVICELALTKEYMASK,
        NX_DEVICELCMDKEYMASK, NX_DEVICERCTLKEYMASK, NX_DEVICERSHIFTKEYMASK, NX_DEVICERALTKEYMASK,
        NX_DEVICERCMDKEYMASK};
    if (scancode >= 224) {
        BOOL down = (event.modifierFlags & masks[scancode - 224]) != 0;
        if (down != keys_down[scancode]) push_key(down, scancode, 0, modifiers, NO);
    }
}

static void apply_capture(BOOL on)
{
    if (on == captured) return;
    captured = on;
    if (on) {
        // Clicks go to the place of the pointer, which stays there.
        NSRect frame = [window convertRectToScreen:window.contentView.frame];
        CGFloat top = NSMaxY(NSScreen.screens.firstObject.frame);
        CGWarpMouseCursorPosition(CGPointMake(NSMidX(frame), top - NSMidY(frame)));
        [NSCursor hide];
    } else {
        [NSCursor unhide];
    }
    CGAssociateMouseAndMouseCursorPosition(!on);
}

static BOOL is_multiple(double rate)
{
    double times = round(rate / wanted_rate);
    return times >= 1 && fabs(rate / wanted_rate - times) < 0.005 * times;
}

static void set_mode(CGDirectDisplayID display, CGDisplayModeRef mode)
{
    CGDisplayConfigRef change;
    if (CGBeginDisplayConfiguration(&change) != kCGErrorSuccess) return;
    CGConfigureDisplayWithDisplayMode(change, display, mode, NULL);
    // macOS takes it back when this program ends, however that happens.
    CGCompleteDisplayConfiguration(change, kCGConfigureForAppOnly);
}

// Let every Amiga frame last for whole refreshes, if the display can do that at its present size.
static void change_rate(BOOL on)
{
    if (usual_mode) {
        set_mode(changed_display, usual_mode);
        CGDisplayModeRelease(usual_mode);
        usual_mode = NULL;
    }
    if (!on) return;
    CGDirectDisplayID display = [window.screen.deviceDescription[@"NSScreenNumber"] unsignedIntValue];
    CGDisplayModeRef now = CGDisplayCopyDisplayMode(display);
    if (!now) return;
    CGDisplayModeRef best = NULL;
    NSDictionary *all = @{(__bridge NSString *)kCGDisplayShowDuplicateLowResolutionModes: @YES};
    NSArray *modes = is_multiple(CGDisplayModeGetRefreshRate(now)) ? nil
        : CFBridgingRelease(CGDisplayCopyAllDisplayModes(display, (__bridge CFDictionaryRef)all));
    for (id item in modes) {
        CGDisplayModeRef mode = (__bridge CGDisplayModeRef)item;
        if (CGDisplayModeGetWidth(mode) == CGDisplayModeGetWidth(now)
            && CGDisplayModeGetHeight(mode) == CGDisplayModeGetHeight(now)
            && CGDisplayModeGetPixelWidth(mode) == CGDisplayModeGetPixelWidth(now)
            && CGDisplayModeGetPixelHeight(mode) == CGDisplayModeGetPixelHeight(now)
            && CGDisplayModeIsUsableForDesktopGUI(mode) && is_multiple(CGDisplayModeGetRefreshRate(mode))
            && (!best || CGDisplayModeGetRefreshRate(mode) < CGDisplayModeGetRefreshRate(best)))
            best = mode;
    }
    if (best) {
        usual_mode = now;
        changed_display = display;
        set_mode(display, best);
    } else {
        CGDisplayModeRelease(now);
    }
}

static void mouse_button(NSEvent *event, BOOL down, int button)
{
    if (!down) {
        if (buttons_down & 1u << button) push_button(NO, button);
    } else if (captured || (event.window == window && window.isKeyWindow &&
               NSPointInRect(event.locationInWindow, window.contentLayoutRect))) {
        push_button(YES, button);
    }
}

static void take(NSEvent *event)
{
    switch (event.type) {
        case NSEventTypeKeyDown: {
            if ((event.modifierFlags & NSEventModifierFlagCommand) && [NSApp.mainMenu performKeyEquivalent:event])
                return;
            NSString *letters = [event charactersByApplyingModifiers:0];
            push_key(YES, scancode_of(event.keyCode), letters.length > 0 ? [letters characterAtIndex:0] : 0,
                     modifiers_of(event), event.isARepeat);
            return;
        }
        case NSEventTypeKeyUp:
            push_key(NO, scancode_of(event.keyCode), 0, modifiers_of(event), NO);
            return;
        case NSEventTypeFlagsChanged: modifier_changed(event); return;
        // The first click in a window behind others only brings it to the front.
        case NSEventTypeLeftMouseDown: mouse_button(event, YES, 1); break;
        case NSEventTypeLeftMouseUp: mouse_button(event, NO, 1); break;
        case NSEventTypeOtherMouseDown: mouse_button(event, YES, 2); break;
        case NSEventTypeOtherMouseUp: mouse_button(event, NO, 2); break;
        case NSEventTypeRightMouseDown: mouse_button(event, YES, 3); break;
        case NSEventTypeRightMouseUp: mouse_button(event, NO, 3); break;
        case NSEventTypeMouseMoved:
        case NSEventTypeLeftMouseDragged:
        case NSEventTypeRightMouseDragged:
        case NSEventTypeOtherMouseDragged:
            if (captured) {
                Event motion = {0};
                motion.words[0] = MOTION;
                motion.numbers[9] = (float)event.deltaX;
                motion.numbers[10] = (float)event.deltaY;
                push(&motion);
            }
            break;
        default: break;
    }
    [NSApp sendEvent:event];
}

@implementation Window
- (BOOL)canBecomeKeyWindow { return YES; }
@end

@implementation View
- (NSDragOperation)draggingEntered:(id<NSDraggingInfo>)sender { return NSDragOperationCopy; }
- (BOOL)performDragOperation:(id<NSDraggingInfo>)sender
{
    NSArray<NSURL *> *files = [sender.draggingPasteboard readObjectsForClasses:@[NSURL.class]
        options:@{NSPasteboardURLReadingFileURLsOnlyKey: @YES}];
    if (files.count == 0) return NO;
    Event event = {0};
    event.words[0] = DROP;
    event.longs[5] = (uint64_t)strdup(files[0].fileSystemRepresentation);
    push(&event);
    return YES;
}
@end

@implementation Delegate
- (NSApplicationTerminateReply)applicationShouldTerminate:(NSApplication *)sender
{
    // The main loop ends by itself, and saves the disks.
    push(&(Event){.words = {QUIT}});
    return NSTerminateCancel;
}
- (BOOL)windowShouldClose:(NSWindow *)sender
{
    push(&(Event){.words = {QUIT}});
    return NO;
}
- (void)windowWillEnterFullScreen:(NSNotification *)note { fullscreen = YES; }
- (void)windowDidEnterFullScreen:(NSNotification *)note { change_rate(window.isKeyWindow); }
- (void)windowWillExitFullScreen:(NSNotification *)note
{
    fullscreen = NO;
    change_rate(NO);
}
- (void)windowDidFailToEnterFullScreen:(NSWindow *)failed { fullscreen = NO; }
- (void)windowDidFailToExitFullScreen:(NSWindow *)failed { fullscreen = YES; }
- (void)windowDidBecomeKey:(NSNotification *)note
{
    apply_capture(capture_wanted);
    if (window.styleMask & NSWindowStyleMaskFullScreen) change_rate(YES);
}
- (void)windowDidResignKey:(NSNotification *)note
{
    apply_capture(NO);
    change_rate(NO);
    // Nothing tells this window about keys that are released elsewhere.
    for (unsigned k = 0; k < 256; k++)
        if (keys_down[k]) push_key(NO, k, 0, 0, NO);
    for (int button = 1; button <= 3; button++)
        if (buttons_down & 1u << button) push_button(NO, button);
}
@end

// ---- display ----

@implementation Ticker
- (void)refresh:(CADisplayLink *)link
{
    [tick lock];
    ticks++;
    [tick broadcast];
    [tick unlock];
}
- (void)run:(View *)view
{
    @autoreleasepool {
        CADisplayLink *link = [view displayLinkWithTarget:self selector:@selector(refresh:)];
        [link addToRunLoop:NSRunLoop.currentRunLoop forMode:NSDefaultRunLoopMode];
        // A run loop without a port ends at once: it does not count the display link.
        [NSRunLoop.currentRunLoop addPort:[NSMachPort port] forMode:NSDefaultRunLoopMode];
        [NSRunLoop.currentRunLoop run];
    }
}
@end

static id<MTLRenderPipelineState> make_pass(id<MTLLibrary> library, MTLPixelFormat format, NSError **error)
{
    MTLRenderPipelineDescriptor *pass = [MTLRenderPipelineDescriptor new];
    pass.vertexFunction = [library newFunctionWithName:@"whole_picture"];
    pass.fragmentFunction = [library newFunctionWithName:@"main0"];
    pass.colorAttachments[0].pixelFormat = format;
    return [device newRenderPipelineStateWithDescriptor:pass error:error];
}

static id<MTLTexture> make_texture(MTLPixelFormat format, int width, int height, MTLStorageMode storage)
{
    MTLTextureDescriptor *kind = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:format
        width:(NSUInteger)width height:(NSUInteger)height mipmapped:NO];
    kind.usage = MTLTextureUsageShaderRead | MTLTextureUsageRenderTarget;
    kind.storageMode = storage;
    return [device newTextureWithDescriptor:kind];
}

static const char *start_metal(const char *shader)
{
    device = MTLCreateSystemDefaultDevice();
    if (!device) return "this Mac has no usable GPU";
    queue = [device newCommandQueue];
    // The filters expect a colour, which they do not use, and the place in the picture.
    NSString *source = [@(shader) stringByAppendingString:@
        "struct Corner {\n"
        "    float4 position [[position]];\n"
        "    float4 color [[user(locn0)]];\n"
        "    float2 uv [[user(locn1)]];\n"
        "};\n"
        "vertex Corner whole_picture(uint k [[vertex_id]]) {\n"
        "    float2 uv = float2(k & 1, k >> 1);\n"
        "    return {float4(uv.x * 2.0 - 1.0, 1.0 - uv.y * 2.0, 0.0, 1.0), float4(1.0), uv};\n"
        "}\n"];
    NSError *error = nil;
    id<MTLLibrary> library = [device newLibraryWithSource:source options:nil error:&error];
    if (!library) return message(error.localizedDescription);
    linear_pass = make_pass(library, MTLPixelFormatRGBA16Float, &error);
    if (linear_pass) display_pass = make_pass(library, MTLPixelFormatBGRA8Unorm, &error);
    if (!display_pass) return message(error.localizedDescription);
    sampler = [device newSamplerStateWithDescriptor:[MTLSamplerDescriptor new]];
    pictures = make_texture(MTLPixelFormatBGRA8Unorm, WIDTH, 2 * FIELD, MTLStorageModePrivate);
    linear = make_texture(MTLPixelFormatRGBA16Float, WIDTH, WIDTH, MTLStorageModePrivate);
    for (int k = 0; k < UPLOADS; k++)
        uploads[k] = [device newBufferWithLength:WIDTH * FIELD * 4 options:MTLResourceStorageModeShared];
    return pictures && linear && uploads[UPLOADS - 1] ? "" : "the GPU has no memory for the picture";
}

const char *mac_open_offscreen(const char *shader, int width, int height)
{
    @autoreleasepool {
        const char *problem = start_metal(shader);
        if (*problem) return problem;
        target = make_texture(MTLPixelFormatBGRA8Unorm, width, height, MTLStorageModeShared);
        return target ? "" : "the GPU has no memory for the picture";
    }
}

const char *mac_open_window(const char *shader, int width, int height)
{
    @autoreleasepool {
        const char *problem = start_metal(shader);
        if (*problem) return problem;
        [NSApplication sharedApplication];
        NSApp.activationPolicy = NSApplicationActivationPolicyRegular;
        delegate = [Delegate new];
        NSApp.delegate = delegate;
        NSMenuItem *item = [NSMenuItem new];
        item.submenu = [[NSMenu alloc] initWithTitle:@"mla500"];
        [item.submenu addItemWithTitle:@"Hide mla500" action:@selector(hide:) keyEquivalent:@"h"];
        [item.submenu addItemWithTitle:@"Quit mla500" action:@selector(terminate:) keyEquivalent:@"q"];
        NSApp.mainMenu = [NSMenu new];
        [NSApp.mainMenu addItem:item];
        [NSApp finishLaunching];

        window = [[Window alloc] initWithContentRect:NSMakeRect(0, 0, width, height)
            styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskMiniaturizable
                | NSWindowStyleMaskResizable
            backing:NSBackingStoreBuffered defer:NO];
        window.releasedWhenClosed = NO;
        window.title = @"mla500";
        window.delegate = delegate;
        window.backgroundColor = NSColor.blackColor;
        window.collectionBehavior = NSWindowCollectionBehaviorFullScreenPrimary;
        window.tabbingMode = NSWindowTabbingModeDisallowed;
        window.acceptsMouseMovedEvents = YES;

        layer = [CAMetalLayer layer];
        layer.device = device;
        layer.pixelFormat = MTLPixelFormatBGRA8Unorm;
        CGColorSpaceRef colors = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
        layer.colorspace = colors;
        CGColorSpaceRelease(colors);
        // While the window changes its size, the last picture keeps its shape.
        layer.contentsGravity = kCAGravityResizeAspect;
        layer.backgroundColor = NSColor.blackColor.CGColor;
        View *view = [View new];
        view.layer = layer;
        view.wantsLayer = YES;
        [view registerForDraggedTypes:@[NSPasteboardTypeFileURL]];
        window.contentView = view;
        [window center];
        [window makeKeyAndOrderFront:nil];
        [NSApp activateIgnoringOtherApps:YES];

        tick = [NSCondition new];
        NSThread *thread = [[NSThread alloc] initWithTarget:[Ticker new] selector:@selector(run:) object:view];
        thread.qualityOfService = NSQualityOfServiceUserInteractive;
        [thread start];
        return "";
    }
}

void mac_close(void)
{
    @autoreleasepool {
        capture_wanted = NO;
        apply_capture(NO);
        change_rate(NO);
        [last_work waitUntilCompleted];
        [window orderOut:nil];
    }
}

bool mac_next_event(Event *event)
{
    @autoreleasepool {
        while (window && first_event == last_event) {
            NSEvent *next = [NSApp nextEventMatchingMask:NSEventMaskAny untilDate:nil
                inMode:NSDefaultRunLoopMode dequeue:YES];
            if (!next) break;
            take(next);
        }
        if (first_event == last_event) return false;
        *event = events[first_event++ % EVENTS];
        return true;
    }
}

void mac_push_event(const Event *event) { push(event); }

void mac_capture_mouse(bool on)
{
    capture_wanted = on;
    apply_capture(on && window.isKeyWindow);
}

void mac_toggle_fullscreen(void) { [window toggleFullScreen:nil]; }

// 50 or 60 pictures a second.
void mac_set_rate(double rate)
{
    wanted_rate = rate;
    if (window.isKeyWindow && (window.styleMask & NSWindowStyleMaskFullScreen)) change_rate(YES);
}

bool mac_fullscreen(void) { return fullscreen; }

bool mac_visible(void)
{
    return window && !window.isMiniaturized && (window.occlusionState & NSWindowOcclusionStateVisible);
}

double mac_refresh_rate(void)
{
    @autoreleasepool {
        NSScreen *screen = window.screen ?: NSScreen.mainScreen;
        CGDirectDisplayID display = [screen.deviceDescription[@"NSScreenNumber"] unsignedIntValue];
        CGDisplayModeRef mode = CGDisplayCopyDisplayMode(display);
        double rate = mode ? CGDisplayModeGetRefreshRate(mode) : 0.0;
        CGDisplayModeRelease(mode);
        return rate > 0.0 ? rate : screen.maximumFramesPerSecond > 0 ? (double)screen.maximumFramesPerSecond : 60.0;
    }
}

// ---- pictures ----

void mac_upload(const void *pixels, int half)
{
    @autoreleasepool {
        id<MTLBuffer> buffer = uploads[next_upload];
        next_upload = (next_upload + 1) % UPLOADS;
        memcpy(buffer.contents, pixels, WIDTH * FIELD * 4);
        id<MTLCommandBuffer> work = [queue commandBuffer];
        id<MTLBlitCommandEncoder> copy = [work blitCommandEncoder];
        [copy copyFromBuffer:buffer sourceOffset:0 sourceBytesPerRow:WIDTH * 4 sourceBytesPerImage:0
            sourceSize:MTLSizeMake(WIDTH, FIELD, 1) toTexture:pictures destinationSlice:0 destinationLevel:0
            destinationOrigin:MTLOriginMake(0, (NSUInteger)half * FIELD, 0)];
        [copy endEncoding];
        [work commit];
        last_work = work;
    }
}

void mac_output_size(int *width, int *height)
{
    if (target) {
        *width = (int)target.width;
        *height = (int)target.height;
        return;
    }
    NSSize size = [window.contentView convertSizeToBacking:window.contentView.bounds.size];
    *width = MAX(1, (int)size.width);
    *height = MAX(1, (int)size.height);
}

static void draw_pass(id<MTLCommandBuffer> work, id<MTLRenderPipelineState> pass, id<MTLTexture> from,
                      id<MTLTexture> to, MTLViewport place, BOOL first)
{
    MTLRenderPassDescriptor *into = [MTLRenderPassDescriptor renderPassDescriptor];
    into.colorAttachments[0].texture = to;
    into.colorAttachments[0].loadAction = MTLLoadActionClear;
    into.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 1);
    into.colorAttachments[0].storeAction = MTLStoreActionStore;
    id<MTLRenderCommandEncoder> encoder = [work renderCommandEncoderWithDescriptor:into];
    settings[14] = first ? 1.0f : 0.0f;
    [encoder setRenderPipelineState:pass];
    [encoder setViewport:place];
    [encoder setFragmentBytes:settings length:sizeof settings atIndex:0];
    [encoder setFragmentTexture:from atIndex:0];
    [encoder setFragmentSamplerState:sampler atIndex:0];
    [encoder drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:0 vertexCount:4];
    [encoder endEncoding];
}

static void draw_display(id<MTLCommandBuffer> work, id<MTLTexture> to)
{
    MTLViewport place = {((double)to.width - settings[0]) / 2, ((double)to.height - settings[1]) / 2,
                         settings[0], settings[1], 0, 1};
    draw_pass(work, display_pass, linear, to, place, NO);
}

// The first pass, and off screen also the second one: a window gets that in mac_present. `values`
// are the settings of the shader, and begin with the size of the picture.
void mac_draw(const float *values)
{
    @autoreleasepool {
        memcpy(settings, values, sizeof settings);
        id<MTLCommandBuffer> work = [queue commandBuffer];
        draw_pass(work, linear_pass, pictures, linear, (MTLViewport){0, 0, WIDTH, WIDTH, 0, 1}, YES);
        if (target) draw_display(work, target);
        [work commit];
        last_work = work;
        drawn = YES;
    }
}

// Show what was drawn at the next refresh, and wait for that.
void mac_present(void)
{
    if (!layer || !drawn) return;
    @autoreleasepool {
        int width, height;
        mac_output_size(&width, &height);
        CGSize size = CGSizeMake(width, height);
        if (!CGSizeEqualToSize(layer.drawableSize, size)) layer.drawableSize = size;
        if (!mac_visible()) return;
        id<CAMetalDrawable> drawable = [layer nextDrawable];
        if (!drawable) return;
        id<MTLCommandBuffer> work = [queue commandBuffer];
        draw_display(work, drawable.texture);
        [work presentDrawable:drawable];
        [tick lock];
        uint64_t seen = ticks;
        [work commit];
        last_work = work;
        NSDate *limit = [NSDate dateWithTimeIntervalSinceNow:0.1];
        while (ticks == seen && [tick waitUntilDate:limit]) {}
        [tick unlock];
    }
}

// What was drawn, in a texture that the CPU can read.
static id<MTLTexture> finished(void)
{
    id<MTLTexture> picture = target;
    if (!picture) {
        int width, height;
        mac_output_size(&width, &height);
        picture = make_texture(MTLPixelFormatBGRA8Unorm, width, height, MTLStorageModeShared);
        id<MTLCommandBuffer> work = [queue commandBuffer];
        draw_display(work, picture);
        [work commit];
        last_work = work;
    }
    [last_work waitUntilCompleted];
    return picture;
}

unsigned mac_pixel(int x, int y)
{
    @autoreleasepool {
        uint32_t pixel = 0;
        [finished() getBytes:&pixel bytesPerRow:4 fromRegion:MTLRegionMake2D((NSUInteger)x, (NSUInteger)y, 1, 1)
            mipmapLevel:0];
        return pixel & 0xFFFFFF;
    }
}

const char *mac_save(const char *path)
{
    @autoreleasepool {
        id<MTLTexture> picture = finished();
        NSUInteger row = picture.width * 4;
        NSMutableData *data = [NSMutableData dataWithLength:row * picture.height];
        [picture getBytes:data.mutableBytes bytesPerRow:row
            fromRegion:MTLRegionMake2D(0, 0, picture.width, picture.height) mipmapLevel:0];
        CGColorSpaceRef colors = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
        CGDataProviderRef provider = CGDataProviderCreateWithCFData((__bridge CFDataRef)data);
        CGImageRef image = CGImageCreate(picture.width, picture.height, 8, 32, row, colors,
            (CGBitmapInfo)kCGImageAlphaNoneSkipFirst | kCGBitmapByteOrder32Little, provider, NULL, false,
            kCGRenderingIntentDefault);
        NSURL *file = [NSURL fileURLWithPath:@(path)];
        CGImageDestinationRef out = CGImageDestinationCreateWithURL((__bridge CFURLRef)file, CFSTR("public.png"), 1, NULL);
        BOOL saved = NO;
        if (out) {
            CGImageDestinationAddImage(out, image, NULL);
            saved = CGImageDestinationFinalize(out);
            CFRelease(out);
        }
        CGImageRelease(image);
        CGDataProviderRelease(provider);
        CGColorSpaceRelease(colors);
        return saved ? "" : message([NSString stringWithFormat:@"cannot write %s", path]);
    }
}

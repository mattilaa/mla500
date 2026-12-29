// The window, input and GPU of mla500 with Apple's frameworks. mlang cannot call Swift methods, so
// this file offers C functions, used by src/video/screen.mla. Except for the display link, all of it
// runs on the main thread. Functions that can fail return a message, or "" if all is well.
//
// An event is 32 words, the first of which is its kind. Keys have their USB code in word 6, the letter in
// word 7, modifiers in word 8 and 0x100 in word 9 if they repeat. Movement is in words 9 and 10, as
// floats, the mouse button in word 6, and the address of the path of a dropped file in words 10 and 11.

import Carbon.HIToolbox
import Cocoa
import GameController
import ImageIO
import IOKit.hidsystem
import Metal
import QuartzCore

let width = 720, field = 288
let leftCommand: UInt32 = 0x0400, capsLock: UInt32 = 0x2000

struct Event {
    enum Kind: UInt32 {
        case quit = 0x100, keyDown = 0x300, keyUp, motion = 0x400, buttonDown, buttonUp, drop = 0x1000
    }

    var words = [UInt32](repeating: 0, count: 32)

    init(_ kind: Kind) { words[0] = kind.rawValue }
    init(copyOf memory: UnsafePointer<UInt32>) { words = Array(UnsafeBufferPointer(start: memory, count: 32)) }
}

var gameWindow: Window?
var layer: CAMetalLayer?
let delegate = Delegate()
var gpu: GPU?

var events: [Event] = []
var keysDown = Set<UInt32>()
var buttonsDown = Set<UInt32>()
var captureWanted = false, captured = false, fullscreen = false

func message(_ text: String) -> UnsafePointer<CChar> { UnsafePointer(strdup(text)) }

// ---- events ----

func pushKey(down: Bool, _ scancode: UInt32, letter: UInt32 = 0, modifiers: UInt32 = 0, again: Bool = false) {
    var event = Event(down ? .keyDown : .keyUp)
    event.words[6] = scancode
    event.words[7] = letter
    event.words[8] = modifiers
    event.words[9] = again ? 0x100 : 0
    if down { keysDown.insert(scancode) } else { keysDown.remove(scancode) }
    events.append(event)
}

func pushButton(down: Bool, _ button: UInt32) {
    var event = Event(down ? .buttonDown : .buttonUp)
    event.words[6] = button
    if down { buttonsDown.insert(button) } else { buttonsDown.remove(button) }
    events.append(event)
}

// macOS key codes to USB ones, which name key positions.
let scancodes: [Int: UInt32] = {
    let rows: [(UInt32, [Int])] = [
        (4, [kVK_ANSI_A, kVK_ANSI_B, kVK_ANSI_C, kVK_ANSI_D, kVK_ANSI_E, kVK_ANSI_F, kVK_ANSI_G, kVK_ANSI_H,
             kVK_ANSI_I, kVK_ANSI_J, kVK_ANSI_K, kVK_ANSI_L, kVK_ANSI_M, kVK_ANSI_N, kVK_ANSI_O, kVK_ANSI_P,
             kVK_ANSI_Q, kVK_ANSI_R, kVK_ANSI_S, kVK_ANSI_T, kVK_ANSI_U, kVK_ANSI_V, kVK_ANSI_W, kVK_ANSI_X,
             kVK_ANSI_Y, kVK_ANSI_Z]),
        (30, [kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4, kVK_ANSI_5, kVK_ANSI_6, kVK_ANSI_7, kVK_ANSI_8,
              kVK_ANSI_9, kVK_ANSI_0]),
        (40, [kVK_Return, kVK_Escape, kVK_Delete, kVK_Tab, kVK_Space, kVK_ANSI_Minus, kVK_ANSI_Equal,
              kVK_ANSI_LeftBracket, kVK_ANSI_RightBracket, kVK_ANSI_Backslash]),
        (51, [kVK_ANSI_Semicolon, kVK_ANSI_Quote, kVK_ANSI_Grave, kVK_ANSI_Comma, kVK_ANSI_Period,
              kVK_ANSI_Slash, kVK_CapsLock]),
        (58, [kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10, kVK_F11, kVK_F12]),
        (73, [kVK_Help, kVK_Home, kVK_PageUp, kVK_ForwardDelete, kVK_End, kVK_PageDown, kVK_RightArrow,
              kVK_LeftArrow, kVK_DownArrow, kVK_UpArrow]),
        (83, [kVK_ANSI_KeypadClear, kVK_ANSI_KeypadDivide, kVK_ANSI_KeypadMultiply, kVK_ANSI_KeypadMinus,
              kVK_ANSI_KeypadPlus, kVK_ANSI_KeypadEnter, kVK_ANSI_Keypad1, kVK_ANSI_Keypad2, kVK_ANSI_Keypad3,
              kVK_ANSI_Keypad4, kVK_ANSI_Keypad5, kVK_ANSI_Keypad6, kVK_ANSI_Keypad7, kVK_ANSI_Keypad8,
              kVK_ANSI_Keypad9, kVK_ANSI_Keypad0, kVK_ANSI_KeypadDecimal, kVK_ISO_Section]),
        (224, [kVK_Control, kVK_Shift, kVK_Option, kVK_Command, kVK_RightControl, kVK_RightShift,
               kVK_RightOption, kVK_RightCommand]),
    ]
    var all: [Int: UInt32] = [:]
    for (first, keys) in rows {
        for (k, key) in keys.enumerated() { all[key] = first + UInt32(k) }
    }
    return all
}()

func scancode(of event: NSEvent) -> UInt32 {
    var key = Int(event.keyCode)
    // European keyboards report these two the other way round.
    if key == kVK_ISO_Section || key == kVK_ANSI_Grave,
       Int(KBGetLayoutType(Int16(LMGetKbdType()))) == Int(kKeyboardISO) {
        key = kVK_ISO_Section + kVK_ANSI_Grave - key
    }
    return scancodes[key] ?? 0
}

func modifiers(of event: NSEvent) -> UInt32 {
    (event.modifierFlags.rawValue & UInt(NX_DEVICELCMDKEYMASK) != 0 ? leftCommand : 0)
        | (event.modifierFlags.contains(.capsLock) ? capsLock : 0)
}

func modifierChanged(_ event: NSEvent) {
    let code = scancode(of: event)
    if code == 57 {
        pushKey(down: true, code, modifiers: modifiers(of: event))
        keysDown.remove(code)
    } else if code >= 224 {
        let masks = [NX_DEVICELCTLKEYMASK, NX_DEVICELSHIFTKEYMASK, NX_DEVICELALTKEYMASK, NX_DEVICELCMDKEYMASK,
                     NX_DEVICERCTLKEYMASK, NX_DEVICERSHIFTKEYMASK, NX_DEVICERALTKEYMASK, NX_DEVICERCMDKEYMASK]
        let down = event.modifierFlags.rawValue & UInt(masks[Int(code) - 224]) != 0
        if down != keysDown.contains(code) { pushKey(down: down, code, modifiers: modifiers(of: event)) }
    }
}

func applyCapture(_ on: Bool) {
    guard on != captured, let window = gameWindow, let view = window.contentView else { return }
    captured = on
    if on {
        // Clicks go to the place of the pointer, which stays there.
        let frame = window.convertToScreen(view.frame)
        let top = NSScreen.screens.first?.frame.maxY ?? 0
        CGWarpMouseCursorPosition(CGPoint(x: frame.midX, y: top - frame.midY))
        NSCursor.hide()
    } else {
        NSCursor.unhide()
    }
    CGAssociateMouseAndMouseCursorPosition(on ? 0 : 1)
}

func mouseButton(_ event: NSEvent, down: Bool, _ button: UInt32) {
    if !down {
        if buttonsDown.contains(button) { pushButton(down: false, button) }
    } else if captured {
        pushButton(down: true, button)
    } else if let window = gameWindow, event.window == window, window.isKeyWindow,
              window.contentLayoutRect.contains(event.locationInWindow) {
        // The first click in a window behind others only brings it to the front.
        pushButton(down: true, button)
    }
}

func take(_ event: NSEvent) {
    switch event.type {
    case .keyDown:
        if event.modifierFlags.contains(.command), NSApp.mainMenu?.performKeyEquivalent(with: event) == true {
            return
        }
        let letter = event.characters(byApplyingModifiers: [])?.utf16.first ?? 0
        pushKey(down: true, scancode(of: event), letter: UInt32(letter), modifiers: modifiers(of: event),
                again: event.isARepeat)
        return
    case .keyUp:
        pushKey(down: false, scancode(of: event), modifiers: modifiers(of: event))
        return
    case .flagsChanged:
        modifierChanged(event)
        return
    case .leftMouseDown: mouseButton(event, down: true, 1)
    case .leftMouseUp: mouseButton(event, down: false, 1)
    case .otherMouseDown: mouseButton(event, down: true, 2)
    case .otherMouseUp: mouseButton(event, down: false, 2)
    case .rightMouseDown: mouseButton(event, down: true, 3)
    case .rightMouseUp: mouseButton(event, down: false, 3)
    case .mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged:
        if captured {
            var motion = Event(.motion)
            motion.words[9] = Float(event.deltaX).bitPattern
            motion.words[10] = Float(event.deltaY).bitPattern
            events.append(motion)
        }
    default: break
    }
    NSApp.sendEvent(event)
}

final class Window: NSWindow {
    override var canBecomeKey: Bool { true }
}

final class View: NSView {
    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation { .copy }
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let files = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self],
            options: [.urlReadingFileURLsOnly: true]) as? [URL]
        guard let path = files?.first?.path else { return false }
        let address = UInt64(UInt(bitPattern: strdup(path)))
        var event = Event(.drop)
        event.words[10] = UInt32(truncatingIfNeeded: address)
        event.words[11] = UInt32(address >> 32)
        events.append(event)
        return true
    }
}

final class Delegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    // The main loop ends by itself, and saves the disks.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        events.append(Event(.quit))
        return .terminateCancel
    }
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        events.append(Event(.quit))
        return false
    }
    func windowWillEnterFullScreen(_ note: Notification) { fullscreen = true }
    func windowDidEnterFullScreen(_ note: Notification) { changeRate(gameWindow?.isKeyWindow == true) }
    func windowWillExitFullScreen(_ note: Notification) {
        fullscreen = false
        changeRate(false)
    }
    func windowDidFailToEnterFullScreen(_ failed: NSWindow) { fullscreen = false }
    func windowDidFailToExitFullScreen(_ failed: NSWindow) { fullscreen = true }
    func windowDidBecomeKey(_ note: Notification) {
        applyCapture(captureWanted)
        if gameWindow?.styleMask.contains(.fullScreen) == true { changeRate(true) }
    }
    func windowDidResignKey(_ note: Notification) {
        applyCapture(false)
        changeRate(false)
        // Nothing tells this window about keys that are released elsewhere.
        for code in keysDown { pushKey(down: false, code) }
        for button in buttonsDown { pushButton(down: false, button) }
    }
}

// ---- display ----

// The refresh rate a display should have in full screen, or a multiple of it, and the mode to go
// back to.
var wantedRate = 50.0
var usual: (display: CGDirectDisplayID, mode: CGDisplayMode)?

func displayNumber(_ screen: NSScreen?) -> CGDirectDisplayID {
    screen?.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID ?? CGMainDisplayID()
}

func isMultiple(_ rate: Double) -> Bool {
    let times = (rate / wantedRate).rounded()
    return times >= 1 && abs(rate / wantedRate - times) < 0.005 * times
}

func setMode(_ display: CGDirectDisplayID, _ mode: CGDisplayMode) {
    var change: CGDisplayConfigRef?
    guard CGBeginDisplayConfiguration(&change) == .success else { return }
    CGConfigureDisplayWithDisplayMode(change, display, mode, nil)
    // macOS takes it back when this program ends, however that happens.
    CGCompleteDisplayConfiguration(change, .forAppOnly)
}

// Let every Amiga frame last for whole refreshes, if the display can do that at its present size.
func changeRate(_ on: Bool) {
    if let before = usual {
        setMode(before.display, before.mode)
        usual = nil
    }
    let display = displayNumber(gameWindow?.screen)
    guard on, let now = CGDisplayCopyDisplayMode(display), !isMultiple(now.refreshRate) else { return }
    let all = CGDisplayCopyAllDisplayModes(display, [kCGDisplayShowDuplicateLowResolutionModes: true] as CFDictionary)
    let fitting = (all as? [CGDisplayMode] ?? []).filter {
        $0.width == now.width && $0.height == now.height && $0.pixelWidth == now.pixelWidth
            && $0.pixelHeight == now.pixelHeight && $0.isUsableForDesktopGUI() && isMultiple($0.refreshRate)
    }
    if let best = fitting.min(by: { $0.refreshRate < $1.refreshRate }) {
        usual = (display, now)
        setMode(display, best)
    }
}

// Counts the refreshes of the display on a thread of its own.
nonisolated final class Ticker: NSObject, @unchecked Sendable {
    private let changed = NSCondition()
    private var count: UInt64 = 0

    @objc func refresh(_ link: CADisplayLink) {
        changed.lock()
        count += 1
        changed.broadcast()
        changed.unlock()
    }

    func start(_ link: CADisplayLink) {
        nonisolated(unsafe) let link = link
        let thread = Thread {
            link.add(to: .current, forMode: .default)
            // A run loop without a port ends at once: it does not count the display link.
            RunLoop.current.add(NSMachPort(), forMode: .default)
            RunLoop.current.run()
        }
        thread.qualityOfService = .userInteractive
        thread.start()
    }

    /// Do `work`, and wait for the next refresh after it began.
    func afterRefresh(_ work: () -> Void) {
        changed.lock()
        let seen = count
        work()
        let limit = Date(timeIntervalSinceNow: 0.1)
        while count == seen, changed.wait(until: limit) {}
        changed.unlock()
    }
}

let ticker = Ticker()

// ---- pictures ----

struct Failure: Error { let text: String }

final class GPU {
    let device: MTLDevice
    let queue: MTLCommandQueue
    let linearPass, displayPass: MTLRenderPipelineState
    let sampler: MTLSamplerState
    let pictures, linear: MTLTexture
    // Drawn into instead of a window.
    let target: MTLTexture?
    let uploads: [MTLBuffer]
    var nextUpload = 0
    var settings = [Float](repeating: 0, count: 16)
    var lastWork: MTLCommandBuffer?
    var drawn = false

    init(shader: String, target size: (Int, Int)?) throws {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue(),
              let sampler = device.makeSamplerState(descriptor: MTLSamplerDescriptor()) else {
            throw Failure(text: "this Mac has no usable GPU")
        }
        self.device = device
        self.queue = queue
        self.sampler = sampler
        // The filters expect a colour, which they do not use, and the place in the picture.
        let library = try device.makeLibrary(source: shader + """

            struct Corner {
                float4 position [[position]];
                float4 color [[user(locn0)]];
                float2 uv [[user(locn1)]];
            };
            vertex Corner whole_picture(uint k [[vertex_id]]) {
                float2 uv = float2(k & 1, k >> 1);
                return {float4(uv.x * 2.0 - 1.0, 1.0 - uv.y * 2.0, 0.0, 1.0), float4(1.0), uv};
            }
            """, options: nil)
        func pass(_ format: MTLPixelFormat) throws -> MTLRenderPipelineState {
            let pass = MTLRenderPipelineDescriptor()
            pass.vertexFunction = library.makeFunction(name: "whole_picture")
            pass.fragmentFunction = library.makeFunction(name: "main0")
            pass.colorAttachments[0].pixelFormat = format
            return try device.makeRenderPipelineState(descriptor: pass)
        }
        linearPass = try pass(.rgba16Float)
        displayPass = try pass(.bgra8Unorm)
        pictures = try GPU.texture(device, .bgra8Unorm, width, 2 * field, .private)
        linear = try GPU.texture(device, .rgba16Float, width, width, .private)
        target = try size.map { try GPU.texture(device, .bgra8Unorm, $0.0, $0.1, .shared) }
        uploads = (0..<4).compactMap { _ in device.makeBuffer(length: width * field * 4, options: .storageModeShared) }
        if uploads.count < 4 { throw Failure(text: "the GPU has no memory for the picture") }
    }

    static func texture(_ device: MTLDevice, _ format: MTLPixelFormat, _ width: Int, _ height: Int,
                        _ storage: MTLStorageMode) throws -> MTLTexture {
        let kind = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: width, height: height,
                                                            mipmapped: false)
        kind.usage = [.shaderRead, .renderTarget]
        kind.storageMode = storage
        guard let texture = device.makeTexture(descriptor: kind) else {
            throw Failure(text: "the GPU has no memory for the picture")
        }
        return texture
    }

    func work(_ encode: (MTLCommandBuffer) -> Void) {
        guard let work = queue.makeCommandBuffer() else { return }
        encode(work)
        work.commit()
        lastWork = work
    }

    func upload(_ pixels: UnsafeRawPointer, half: Int) {
        let buffer = uploads[nextUpload]
        nextUpload = (nextUpload + 1) % uploads.count
        buffer.contents().copyMemory(from: pixels, byteCount: width * field * 4)
        work {
            guard let copy = $0.makeBlitCommandEncoder() else { return }
            copy.copy(from: buffer, sourceOffset: 0, sourceBytesPerRow: width * 4, sourceBytesPerImage: 0,
                      sourceSize: MTLSize(width: width, height: field, depth: 1), to: pictures,
                      destinationSlice: 0, destinationLevel: 0,
                      destinationOrigin: MTLOrigin(x: 0, y: half * field, z: 0))
            copy.endEncoding()
        }
    }

    func drawPass(_ work: MTLCommandBuffer, _ pass: MTLRenderPipelineState, from: MTLTexture, to: MTLTexture,
                  _ place: MTLViewport, first: Bool) {
        let into = MTLRenderPassDescriptor()
        into.colorAttachments[0].texture = to
        into.colorAttachments[0].loadAction = .clear
        into.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        into.colorAttachments[0].storeAction = .store
        guard let encoder = work.makeRenderCommandEncoder(descriptor: into) else { return }
        settings[14] = first ? 1 : 0
        encoder.setRenderPipelineState(pass)
        encoder.setViewport(place)
        encoder.setFragmentBytes(settings, length: 64, index: 0)
        encoder.setFragmentTexture(from, index: 0)
        encoder.setFragmentSamplerState(sampler, index: 0)
        encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
        encoder.endEncoding()
    }

    func drawDisplay(_ work: MTLCommandBuffer, to: MTLTexture) {
        let (w, h) = (Double(settings[0]), Double(settings[1]))
        let place = MTLViewport(originX: (Double(to.width) - w) / 2, originY: (Double(to.height) - h) / 2,
                                width: w, height: h, znear: 0, zfar: 1)
        drawPass(work, displayPass, from: linear, to: to, place, first: false)
    }

    // The first pass, and off screen also the second one: a window gets that when it is presented.
    // `values` are the settings of the shader, and begin with the size of the picture.
    func draw(_ values: UnsafePointer<Float>) {
        settings = Array(UnsafeBufferPointer(start: values, count: 16))
        work {
            drawPass($0, linearPass, from: pictures, to: linear,
                     MTLViewport(originX: 0, originY: 0, width: 720, height: 720, znear: 0, zfar: 1), first: true)
            if let target { drawDisplay($0, to: target) }
        }
        drawn = true
    }

    // What was drawn, in a texture that the CPU can read.
    func finished() throws -> MTLTexture {
        var picture = target
        if picture == nil {
            let (w, h) = outputSize()
            let copy = try GPU.texture(device, .bgra8Unorm, w, h, .shared)
            work { drawDisplay($0, to: copy) }
            picture = copy
        }
        lastWork?.waitUntilCompleted()
        return picture!
    }
}

func outputSize() -> (Int, Int) {
    if let target = gpu?.target { return (target.width, target.height) }
    guard let view = gameWindow?.contentView else { return (1, 1) }
    let size = view.convertToBacking(view.bounds.size)
    return (max(1, Int(size.width)), max(1, Int(size.height)))
}

func openGPU(_ shader: UnsafePointer<CChar>, target: (Int, Int)?) -> UnsafePointer<CChar> {
    do {
        gpu = try GPU(shader: String(cString: shader), target: target)
        return message("")
    } catch let failure as Failure {
        return message(failure.text)
    } catch {
        return message(error.localizedDescription)
    }
}

// ---- the functions for mlang ----

@_cdecl("mac_open_offscreen")
public func macOpenOffscreen(_ shader: UnsafePointer<CChar>, _ width: Int32, _ height: Int32) -> UnsafePointer<CChar> {
    openGPU(shader, target: (Int(width), Int(height)))
}

@_cdecl("mac_open_window")
public func macOpenWindow(_ shader: UnsafePointer<CChar>, _ width: Int32, _ height: Int32) -> UnsafePointer<CChar> {
    let problem = openGPU(shader, target: nil)
    guard let gpu else { return problem }
    let app = NSApplication.shared
    app.setActivationPolicy(.regular)
    app.delegate = delegate
    let menu = NSMenu(title: "mla500")
    menu.addItem(withTitle: "Hide mla500", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
    menu.addItem(withTitle: "Quit mla500", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    let item = NSMenuItem()
    item.submenu = menu
    app.mainMenu = NSMenu()
    app.mainMenu?.addItem(item)
    app.finishLaunching()

    let new = Window(contentRect: NSRect(x: 0, y: 0, width: Int(width), height: Int(height)),
                     styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
    new.isReleasedWhenClosed = false
    new.title = "mla500"
    new.delegate = delegate
    new.backgroundColor = .black
    new.collectionBehavior = .fullScreenPrimary
    new.tabbingMode = .disallowed
    new.acceptsMouseMovedEvents = true

    let picture = CAMetalLayer()
    picture.device = gpu.device
    picture.pixelFormat = .bgra8Unorm
    picture.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
    // While the window changes its size, the last picture keeps its shape.
    picture.contentsGravity = .resizeAspect
    picture.backgroundColor = .black
    let view = View()
    view.layer = picture
    view.wantsLayer = true
    view.registerForDraggedTypes([.fileURL])
    new.contentView = view
    gameWindow = new
    layer = picture
    new.center()
    new.makeKeyAndOrderFront(nil)
    app.activate(ignoringOtherApps: true)
    ticker.start(view.displayLink(target: ticker, selector: #selector(Ticker.refresh(_:))))
    return problem
}

@_cdecl("mac_close")
public func macClose() {
    captureWanted = false
    applyCapture(false)
    changeRate(false)
    gpu?.lastWork?.waitUntilCompleted()
    gameWindow?.orderOut(nil)
}

@_cdecl("mac_next_event")
public func macNextEvent(_ memory: UnsafeMutablePointer<UInt32>) -> Bool {
    autoreleasepool {
        while gameWindow != nil, events.isEmpty,
              let next = NSApp.nextEvent(matching: .any, until: nil, inMode: .default, dequeue: true) {
            take(next)
        }
    }
    guard !events.isEmpty else { return false }
    let event = events.removeFirst()
    memory.update(from: event.words, count: 32)
    return true
}

@_cdecl("mac_push_event")
public func macPushEvent(_ memory: UnsafePointer<UInt32>) { events.append(Event(copyOf: memory)) }

// Joystick bits of the first game controller: up, down, left, right, and two buttons.
@_cdecl("mac_stick")
public func macStick() -> UInt32 {
    guard gameWindow != nil else { return 0 }
    return autoreleasepool {
        guard let pad = GCController.controllers().lazy.compactMap(\.extendedGamepad).first else { return 0 }
        let (stick, cross, half) = (pad.leftThumbstick, pad.dpad, Float(0.5))
        return (cross.up.isPressed || stick.yAxis.value > half ? 1 : 0)
            | (cross.down.isPressed || stick.yAxis.value < -half ? 2 : 0)
            | (cross.left.isPressed || stick.xAxis.value < -half ? 4 : 0)
            | (cross.right.isPressed || stick.xAxis.value > half ? 8 : 0)
            | (pad.buttonA.isPressed ? 16 : 0) | (pad.buttonB.isPressed ? 32 : 0)
    }
}

@_cdecl("mac_capture_mouse")
public func macCaptureMouse(_ on: Bool) {
    captureWanted = on
    applyCapture(on && gameWindow?.isKeyWindow == true)
}

@_cdecl("mac_toggle_fullscreen")
public func macToggleFullscreen() { gameWindow?.toggleFullScreen(nil) }

// 50 or 60 pictures a second.
@_cdecl("mac_set_rate")
public func macSetRate(_ rate: Double) {
    wantedRate = rate
    if let window = gameWindow, window.isKeyWindow, window.styleMask.contains(.fullScreen) { changeRate(true) }
}

@_cdecl("mac_fullscreen")
public func macFullscreen() -> Bool { fullscreen }

@_cdecl("mac_visible")
public func macVisible() -> Bool {
    guard let window = gameWindow else { return false }
    return !window.isMiniaturized && window.occlusionState.contains(.visible)
}

@_cdecl("mac_refresh_rate")
public func macRefreshRate() -> Double {
    autoreleasepool {
        let screen = gameWindow?.screen ?? NSScreen.main
        let rate = CGDisplayCopyDisplayMode(displayNumber(screen))?.refreshRate ?? 0
        // Some displays do not say.
        let most = screen?.maximumFramesPerSecond ?? 0
        return rate > 0 ? rate : most > 0 ? Double(most) : 60
    }
}

@_cdecl("mac_upload")
public func macUpload(_ pixels: UnsafeRawPointer, _ half: Int32) {
    autoreleasepool { gpu?.upload(pixels, half: Int(half)) }
}

@_cdecl("mac_output_size")
public func macOutputSize(_ width: UnsafeMutablePointer<Int32>, _ height: UnsafeMutablePointer<Int32>) {
    let (w, h) = outputSize()
    width.pointee = Int32(w)
    height.pointee = Int32(h)
}

@_cdecl("mac_draw")
public func macDraw(_ values: UnsafePointer<Float>) {
    autoreleasepool { gpu?.draw(values) }
}

// Show what was drawn at the next refresh, and wait for that.
@_cdecl("mac_present")
public func macPresent() {
    guard let gpu, let layer, gpu.drawn, macVisible() else { return }
    autoreleasepool {
        let (w, h) = outputSize()
        let size = CGSize(width: w, height: h)
        if layer.drawableSize != size { layer.drawableSize = size }
        guard let drawable = layer.nextDrawable() else { return }
        ticker.afterRefresh {
            gpu.work {
                gpu.drawDisplay($0, to: drawable.texture)
                $0.present(drawable)
            }
        }
    }
}

@_cdecl("mac_pixel")
public func macPixel(_ x: Int32, _ y: Int32) -> UInt32 {
    autoreleasepool {
        var pixel: UInt32 = 0
        try? gpu?.finished().getBytes(&pixel, bytesPerRow: 4, from: MTLRegionMake2D(Int(x), Int(y), 1, 1),
                                      mipmapLevel: 0)
        return pixel & 0xFFFFFF
    }
}

@_cdecl("mac_save")
public func macSave(_ path: UnsafePointer<CChar>) -> UnsafePointer<CChar> {
    autoreleasepool {
        let name = String(cString: path)
        guard let picture = try? gpu?.finished() else { return message("there is no picture") }
        let row = picture.width * 4
        var data = Data(count: row * picture.height)
        data.withUnsafeMutableBytes {
            picture.getBytes($0.baseAddress!, bytesPerRow: row,
                             from: MTLRegionMake2D(0, 0, picture.width, picture.height), mipmapLevel: 0)
        }
        let layout = CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipFirst.rawValue
            | CGBitmapInfo.byteOrder32Little.rawValue)
        guard let colors = CGColorSpace(name: CGColorSpace.sRGB), let provider = CGDataProvider(data: data as CFData),
              let image = CGImage(width: picture.width, height: picture.height, bitsPerComponent: 8,
                                  bitsPerPixel: 32, bytesPerRow: row, space: colors, bitmapInfo: layout,
                                  provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent),
              let out = CGImageDestinationCreateWithURL(URL(fileURLWithPath: name) as CFURL, "public.png" as CFString,
                                                        1, nil)
        else { return message("cannot write \(name)") }
        CGImageDestinationAddImage(out, image, nil)
        return message(CGImageDestinationFinalize(out) ? "" : "cannot write \(name)")
    }
}

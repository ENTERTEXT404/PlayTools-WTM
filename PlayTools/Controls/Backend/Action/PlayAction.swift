//
//  PlayAction.swift
//  PlayTools
//

// swiftlint:disable file_length
import Foundation

protocol Action {
    func invalidate()
}
// Actions hold touch point IDs, perform fake touch

class ButtonAction: Action {
    func invalidate() {
        Toucher.touchcam(point: point, phase: UITouch.Phase.ended, tid: &id,
                         actionName: "Button", keyName: keyName)
    }

    let keyCode: Int
    let keyName: String
    let point: CGPoint
    var id: Int?

    init(keyCode: Int, keyName: String, point: CGPoint) {
        self.keyCode = keyCode
        self.keyName = keyName
        self.point = point
        let code = keyCode
        let codeName = KeyCodeNames.keyCodes[code] ?? "Btn"
        // TODO: set both key names in draggable button, so as to depracate key code
        ActionDispatcher.register(key: code == KeyCodeNames.defaultCode ? keyName: codeName, handler: self.update)
    }

    convenience init(data: Button) {
        let keyCode = data.keyCode
        self.init(
            keyCode: keyCode,
            keyName: data.keyName,
            point: CGPoint(
                x: data.transform.xCoord.absoluteX,
                y: data.transform.yCoord.absoluteY))
    }

    func update(pressed: Bool) {
        if pressed {
            Toucher.touchcam(point: point, phase: UITouch.Phase.began, tid: &id,
                             actionName: "Button", keyName: keyName)
        } else {
            Toucher.touchcam(point: point, phase: UITouch.Phase.ended, tid: &id,
                             actionName: "Button", keyName: keyName)
            // A mapped keyboard button may open/close an in-game UI (scoreboard, map, menus,
            // ...). After it closes, release the long-lived camera swipe so the next mouse
            // move starts a fresh touch instead of sending moves on a touch the game no
            // longer tracks. Mouse buttons (negative keyCode: LMB/RMB/MMB/extra) and the
            // keyboard keys below stay excluded: they must not reset the camera swipe and
            // reintroduce the small initial dead zone after every press. Every other
            // mapped keyboard button should trigger the camera reset.
            // A(4), B(5), C(6), D(7), E(8), Q(20), R(21), S(22), T(23), V(25),
            // W(26), X(27), Z(29), 1(30), 2(31), 3(32), 4(33), 5(34),
            // Space(44), `(53), Lshft(225).
            let combatKeyCodes: Set<Int> = [
                4, 5, 6, 7, 8, 20, 21, 22, 23, 25, 26, 27, 29,
                30, 31, 32, 33, 34, 44, 53, 225
            ]
            if keyCode >= 0 && !combatKeyCodes.contains(keyCode) {
                ActionDispatcher.invalidateNonButtonActions()
            }
        }
    }
}

class DraggableButtonAction: ButtonAction {
    var releasePoint: CGPoint

    override init(keyCode: Int, keyName: String, point: CGPoint) {
        self.releasePoint = point
        super.init(keyCode: keyCode, keyName: keyName, point: point)
    }

    override func update(pressed: Bool) {
        if pressed {
            Toucher.touchcam(point: point, phase: UITouch.Phase.began, tid: &id,
                             actionName: "DraggableButton", keyName: keyName)
            self.releasePoint = point
            ActionDispatcher.register(key: KeyCodeNames.mouseMove,
                                      handler: self.onMouseMoved,
                                      priority: .DRAGGABLE)
            if !mode.cursorHidden() {
                AKInterface.shared!.hideCursor()
            }
        } else {
            Toucher.touchcam(point: releasePoint, phase: UITouch.Phase.ended, tid: &id,
                             actionName: "DraggableButton", keyName: keyName)
            if id == nil {
                ActionDispatcher.unregister(key: KeyCodeNames.mouseMove)
                if !mode.cursorHidden() {
                    AKInterface.shared!.unhideCursor()
                }
            }
        }
    }

    override func invalidate() {
        ActionDispatcher.unregister(key: KeyCodeNames.mouseMove)
        super.invalidate()
    }

    func onMouseMoved(deltaX: CGFloat, deltaY: CGFloat) {
        self.releasePoint.x += deltaX
        self.releasePoint.y -= deltaY
        Toucher.touchcam(point: self.releasePoint, phase: UITouch.Phase.moved, tid: &id,
                         actionName: "DraggableButton", keyName: keyName)
    }
}

class ContinuousJoystickAction: Action {
    var key: String
    var center: CGPoint
    var position: CGPoint!
    private var id: Int?
    var sensitivity: CGFloat
    var mode: JoystickMode
    var begun = false

    init(data: Joystick) {
        self.center = CGPoint(
            x: data.transform.xCoord.absoluteX,
            y: data.transform.yCoord.absoluteY)
        self.key = data.keyName
        position = center
        self.sensitivity = data.transform.size.absoluteSize / 4
        self.mode = data.mode ?? Joystick.defaultMode
        if key == KeyCodeNames.mouseMove {
            ActionDispatcher.register(key: key, handler: self.mouseUpdate)
        } else {
            ActionDispatcher.register(key: key, handler: self.thumbstickUpdate)
        }
    }

    func update(_ point: CGPoint) {
        let dis = (center.x - point.x).magnitude + (center.y - point.y).magnitude
        if dis < 16 {
            if begun {
                begun = false
                Toucher.touchcam(point: point, phase: UITouch.Phase.ended, tid: &id,
                                 actionName: "ControllerJoystick", keyName: key)
            }
        } else if !begun {
            begun = true
            beginTouch(point)
        } else {
            Toucher.touchcam(point: point, phase: UITouch.Phase.moved, tid: &id,
                             actionName: "ControllerJoystick", keyName: key)
        }
    }

    func beginTouch(_ point: CGPoint) {
        if mode == .FIXED {
            Toucher.touchcam(point: point, phase: UITouch.Phase.began, tid: &id,
                             actionName: "ControllerJoystick", keyName: key)
        } else if mode == .FLOATING {
            Toucher.touchcam(point: self.center, phase: UITouch.Phase.began, tid: &id,
                             actionName: "ControllerJoystick", keyName: key)
            PlayInput.touchQueue.asyncAfter(deadline: .now() + 0.04, qos: .userInitiated) {
                if self.id == nil {
                    return
                }
                Toucher.touchcam(point: point, phase: UITouch.Phase.moved, tid: &self.id,
                                 actionName: "ControllerJoystick", keyName: self.key)
            }
        }
    }

    func thumbstickUpdate(_ deltaX: CGFloat, _ deltaY: CGFloat) {
        let pos = CGPoint(x: center.x + deltaX * sensitivity,
                          y: center.y - deltaY * sensitivity)
        self.update(pos)
    }

    func mouseUpdate(_ deltaX: CGFloat, _ deltaY: CGFloat) {
        position.x += deltaX
        position.y -= deltaY
        self.update(position)
    }

    func invalidate() {
        Toucher.touchcam(point: CGPoint(x: 10, y: 10), phase: UITouch.Phase.ended, tid: &id,
                         actionName: "ControllerJoystick", keyName: key)
    }
}

class JoystickAction: Action {
    let keys: [Int]
    let center: CGPoint
    var touch: CGPoint
    let shift: CGFloat
    var mode: JoystickMode
    var id: Int?
    private var keyPressed = [Bool](repeating: false, count: 4)
    init(keys: [Int], center: CGPoint, shift: CGFloat, mode: JoystickMode) {
        self.keys = keys
        self.center = center
        self.touch = center
        self.shift = shift / 4
        self.mode = mode
        for index in 0..<keys.count {
            let key = keys[index]
            ActionDispatcher.register(key: KeyCodeNames.keyCodes[key]!,
                                     handler: self.getPressedHandler(index: index))
        }
    }

    convenience init(data: Joystick) {
        self.init(
            keys: [
                data.upKeyCode,
                data.downKeyCode,
                data.leftKeyCode,
                data.rightKeyCode
            ],
            center: CGPoint(
                x: data.transform.xCoord.absoluteX,
                y: data.transform.yCoord.absoluteY),
            shift: data.transform.size.absoluteSize,
            mode: data.mode ?? Joystick.defaultMode)
    }

    func invalidate() {
        Toucher.touchcam(point: center, phase: UITouch.Phase.ended, tid: &id,
                         actionName: "KeyboardJoystick", keyName: "Keyboard")
    }

    func getPressedHandler(index: Int) -> (Bool) -> Void {
        if mode == .FIXED {
            return { pressed in
                self.updateTouch(index: index, pressed: pressed)
                self.handleFixed()
            }
        } else if mode == .FLOATING {
            return { pressed in
                self.updateTouch(index: index, pressed: pressed)
                self.handleFree()
            }
        } else {
            return { _ in
                // do nothing
            }
        }
    }

    func updateTouch(index: Int, pressed: Bool) {
        self.keyPressed[index] = pressed
        let isPlus = index & 1 != 0
        let realShift = isPlus ? shift : -shift
        if index > 1 {
            if pressed {
                touch.x = center.x + realShift
            } else if self.keyPressed[index ^ 1] {
                touch.x = center.x - realShift
            } else {
                touch.x = center.x
            }
        } else {
            if pressed {
                touch.y = center.y + realShift
            } else if self.keyPressed[index ^ 1] {
                touch.y = center.y - realShift
            } else {
                touch.y = center.y
            }
        }
    }

    func atCenter() -> Bool {
        return (center.x - touch.x).magnitude + (center.y - touch.y).magnitude < 8
    }

    func handleCommon(_ begin: () -> Void) {
        let moving = id != nil
        if atCenter() {
            if moving {
                Toucher.touchcam(point: touch, phase: UITouch.Phase.ended, tid: &id,
                                 actionName: "KeyboardJoystick", keyName: "Keyboard")
            }
        } else {
            if moving {
                Toucher.touchcam(point: touch, phase: UITouch.Phase.moved, tid: &id,
                                 actionName: "KeyboardJoystick", keyName: "Keyboard")
            } else {
                begin()
            }
        }
    }

    func handleFree() {
        handleCommon {
            Toucher.touchcam(point: self.center, phase: UITouch.Phase.began, tid: &id,
                             actionName: "KeyboardJoystick", keyName: "Keyboard")
            PlayInput.touchQueue.asyncAfter(deadline: .now() + 0.04, qos: .userInitiated) {
                if self.id == nil {
                    return
                }
                Toucher.touchcam(point: self.touch, phase: UITouch.Phase.moved, tid: &self.id,
                                 actionName: "KeyboardJoystick", keyName: "Keyboard")
            } // end closure
        }
    }

    func handleFixed() {
        handleCommon {
            Toucher.touchcam(point: self.touch, phase: UITouch.Phase.began, tid: &id,
                             actionName: "KeyboardJoystick", keyName: "Keyboard")
        }
    }
}

class CameraAction: Action {
    var swipeMove, swipeScale1, swipeScale2: SwipeAction
    static var swipeDrag = SwipeAction(actionName: "Drag", keyName: "ScrollWheel")
    var key: String!
    var center: CGPoint

    init(data: MouseArea) {
        self.key = data.keyName
        let centerX = data.transform.xCoord.absoluteX
        let centerY = data.transform.yCoord.absoluteY
        center = CGPoint(x: centerX, y: centerY)
        // Camera look keeps its touch alive at the window edge. Lifting and restarting at
        // center there made War Thunder Mobile's air-battle camera fling on large swipes.
        swipeMove = SwipeAction(actionName: "Camera", keyName: key, stopsAtEdge: true)
        swipeScale1 = SwipeAction(actionName: "Zoom1", keyName: "ScrollWheel")
        swipeScale2 = SwipeAction(actionName: "Zoom2", keyName: "ScrollWheel")
        ActionDispatcher.register(key: key, handler: self.moveUpdated,
                                  priority: .CAMERA)
        ActionDispatcher.register(key: KeyCodeNames.scrollWheelScale,
                                  handler: self.scaleUpdated)
        ActionDispatcher.register(key: KeyCodeNames.scrollWheelDrag,
                                  handler: CameraAction.dragUpdated)
    }
    func moveUpdated(_ deltaX: CGFloat, _ deltaY: CGFloat) {
        swipeMove.move(from: {return center}, deltaX: deltaX, deltaY: deltaY)
    }

    func scaleUpdated(_ deltaX: CGFloat, _ deltaY: CGFloat) {
        let centerY = screen.height/2
        let centerX = screen.width/2
        swipeScale1.move(from: {
            CGPoint(x: centerX, y: centerY/2)
        }, deltaX: 0, deltaY: deltaY)

        swipeScale2.move(from: {
            CGPoint(x: centerX, y: centerY + (centerY/2))
        }, deltaX: 0, deltaY: -deltaY)
        // a move can't be longer than `centerY/16` due to the velocity limiter of `CameraAction`
        // so lifting off before two touches meet
        if swipeScale2.location.y - centerY < centerY/16 {
            swipeScale1.doLiftOff()
            swipeScale2.doLiftOff()
        }
    }

    static func dragUpdated(_ deltaX: CGFloat, _ deltaY: CGFloat) {
        swipeDrag.move(from: TouchscreenMouseEventAdapter.cursorPos, deltaX: deltaX * 4, deltaY: -deltaY * 4)
    }

    func invalidate() {
        swipeMove.invalidate()
        swipeScale1.invalidate()
        swipeScale2.invalidate()
    }
}

class SwipeAction: Action {
    var location: CGPoint = CGPoint.zero
    private var id: Int?
    let timer = DispatchSource.makeTimerSource(flags: [], queue: PlayInput.touchQueue)
    private let actionName: String, keyName: String
    private let stopsAtEdge: Bool
    init(actionName: String, keyName: String, stopsAtEdge: Bool = false) {
        self.actionName = actionName
        self.keyName = keyName
        self.stopsAtEdge = stopsAtEdge
        timer.schedule(deadline: DispatchTime.now() + 1, repeating: 0.1, leeway: DispatchTimeInterval.milliseconds(50))
        timer.setEventHandler(qos: .userInteractive, handler: self.checkEnded)
        timer.activate()
        timer.suspend()
    }

    deinit {
        timer.cancel()
    }

    func delay(_ delay: Double, closure: @escaping () -> Void) {
        let when = DispatchTime.now() + delay
        PlayInput.touchQueue.asyncAfter(deadline: when, execute: closure)
    }
    // Count swipe duration
    var counter = 0
    // if should wait before beginning next touch
    var cooldown = false
    var lastCounter = 0
    var shouldEdgeReset = false
    // Consecutive 0.1 s timer ticks without any new mouse movement.
    // Unlike `counter`, this is not cumulative across the whole swipe.
    var idleTicks = 0
    // True while a stopsAtEdge swipe is clamped against the window edge.
    private var isAtEdge = false

    func checkEnded() {
        if self.counter == self.lastCounter {
            // Time-based idle timeout: 100 ticks ≈ 10 s, independent of how many
            // movement events this swipe has already generated.
            idleTicks += 1
            // At the edge, let the touch rest for ~0.2 s before lifting. The following
            // reset from center then happens after the swipe velocity has reached zero.
            let idleLimit = stopsAtEdge && isAtEdge ? 2 : 100
            if idleTicks >= idleLimit {
                idleTicks = 0
                self.doLiftOff()
            }
        } else {
            idleTicks = 0
        }
        self.lastCounter = self.counter
     }

    private func checkXYOutOfWindow(coordX: CGFloat, coordY: CGFloat) -> Bool {
        return coordX < 0 || coordY < 0 || coordX > screen.width || coordY > screen.height
    }

    /**
     get a multiplier to current velocity, so as to make the predicted coordinate inside window
     */
    private func getVelocityScaler(predictX: CGFloat, predictY: CGFloat,
                                   nowX: CGFloat, nowY: CGFloat) -> CGFloat {
        var scaler = 1.0
        if predictX < 0 {
            let scale =  (0 - nowX) / (predictX - nowX)
            scaler = min(scaler, scale)
        } else if predictX > screen.width {
            let scale =  (screen.width - nowX) / (predictX - nowX)
            scaler = min(scaler, scale)
        }

        if predictY < 0 {
            let scale =  (0 - nowY) / (predictY - nowY)
            scaler = min(scaler, scale)
        } else if predictY > screen.height {
            let scale =  (screen.height - nowY) / (predictY - nowY)
            scaler = min(scaler, scale)
        }
        return scaler
    }

    // Move inside the window. A camera swipe that reaches the edge is clamped there;
    // checkEnded() lifts it after a short rest so the next move restarts at center.
    // Returns true when the caller should count and send this movement.
    private func applyMovement(scaledDeltaX: CGFloat, scaledDeltaY: CGFloat) -> Bool {
        let oldX = location.x
        let oldY = location.y
        let newX = location.x + scaledDeltaX
        let newY = location.y - scaledDeltaY
        if stopsAtEdge && checkXYOutOfWindow(coordX: newX, coordY: newY) {
            location = CGPoint(x: min(max(newX, 0), screen.width),
                               y: min(max(newY, 0), screen.height))
            isAtEdge = true
            return location.x != oldX || location.y != oldY
        }
        isAtEdge = false
        location = CGPoint(x: newX, y: newY)
        // Other swipe gestures (scroll-wheel drag / zoom) keep the original edge reset.
        if !stopsAtEdge && checkXYOutOfWindow(coordX: location.x + scaledDeltaX,
                                             coordY: location.y - scaledDeltaY) {
            // Wait until next event to lift off, so as to maintain smooth scrolling speed
            shouldEdgeReset = true
        }
        return !stopsAtEdge || location.x != oldX || location.y != oldY
    }

    public func move(from: () -> CGPoint?, deltaX: CGFloat, deltaY: CGFloat) {
        var beganNewTouch = false
        if id == nil {
            if cooldown {
                return
            }
            guard let start = from() else {return}
            location = start
            counter = 0
            idleTicks = 0
            isAtEdge = false
            Toucher.touchcam(point: location, phase: UITouch.Phase.began, tid: &id,
                             actionName: actionName, keyName: keyName)
            beganNewTouch = true
            timer.resume()
        } else if shouldEdgeReset {
            doLiftOff()
            return
        }
        // Scale movement down, so that an edge reset won't cause a too short touch sequence
        var scaledDeltaX = deltaX
        var scaledDeltaY = deltaY
        // A scroll must have this number of touch events to get inertia
        let minTotalCounter = 16
        if counter < minTotalCounter {
            // Suppose the touch velocity doesn't change
            let predictX = self.location.x + CGFloat((minTotalCounter - counter)) * deltaX
            let predictY = self.location.y - CGFloat((minTotalCounter - counter)) * deltaY
            if checkXYOutOfWindow(coordX: predictX, coordY: predictY) {
                // Velocity needs scale down
                let scaler = getVelocityScaler(predictX: predictX, predictY: predictY,
                                               nowX: self.location.x, nowY: self.location.y)
                scaledDeltaX *= scaler
                scaledDeltaY *= scaler
            }
        }
        let didMove = applyMovement(scaledDeltaX: scaledDeltaX, scaledDeltaY: scaledDeltaY)
        if didMove {
            // count touch duration
            counter += 1
            if beganNewTouch {
                sendMovedAfterBegan()
            } else if id != nil {
                sendMoved()
            }
        }
    }

    // Send the first delta one frame after began, now that `location` includes it.
    // This removes the one-event delay after an idle lift-off while avoiding a
    // began+moved conflict in the same touch event. A second fallback at 20 ms
    // covers the case where the 8 ms moved races with began and gets dropped.
    private func sendMovedAfterBegan() {
        guard let touchId = id else { return }
        for delay in [0.008, 0.020] {
            PlayInput.touchQueue.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self = self, self.id == touchId else { return }
                Toucher.touchcam(point: self.location, phase: UITouch.Phase.moved, tid: &self.id,
                                 actionName: self.actionName, keyName: self.keyName)
            }
        }
    }

    private func sendMoved() {
        // Existing touch: `location` has already been updated above, so send `.moved`
        // at the new point. The old order sent the previous location first, adding
        // one throttled event (~8 ms at 125 Hz) of lag to every continuous move.
        Toucher.touchcam(point: self.location, phase: UITouch.Phase.moved, tid: &id,
                         actionName: actionName, keyName: keyName)
    }

    public func doLiftOff() {
        isAtEdge = false
        if id == nil {
            return
        }
        Toucher.touchcam(point: self.location, phase: UITouch.Phase.ended, tid: &id,
                         actionName: actionName, keyName: keyName)
        // Touch might somehow fail to end
        if id == nil {
            timer.suspend()
            delay(0.02) {
                self.cooldown = false
            }
            cooldown = true
            shouldEdgeReset = false
        }
    }

    func invalidate() {
        PlayInput.touchQueue.async(execute: self.doLiftOff)
    }
}

class FakeMouseAction: Action {
    var id: Int?
    var pos: CGPoint = CGPoint()
    public init() {
        ActionDispatcher.register(key: KeyCodeNames.fakeMouse, handler: buttonPressHandler)
        ActionDispatcher.register(key: KeyCodeNames.fakeMouse, handler: buttonLiftHandler)
    }

    func buttonPressHandler(xValue: CGFloat, yValue: CGFloat) {
        pos = CGPoint(x: xValue, y: yValue)
//        DispatchQueue.main.async {
//            Toast.showHint(title: "Fake mouse pressed", text: ["\(self.pos)"])
//        }
        Toucher.touchcam(point: pos, phase: UITouch.Phase.began, tid: &id,
                         actionName: "FakeMouse", keyName: "FakeMouse")
        ActionDispatcher.register(key: KeyCodeNames.fakeMouse,
                                  handler: movementHandler,
                                  priority: .DRAGGABLE)
    }

    func buttonLiftHandler(pressed: Bool) {
        if pressed {
            Toast.showHint(title: "Error", text: ["Fake mouse lift handler received a press event"])
            return
        }
//        DispatchQueue.main.async {
//            Toast.showHint(title: " lift Fake mouse", text: ["\(self.pos)"])
//        }
        Toucher.touchcam(point: pos, phase: UITouch.Phase.ended, tid: &id,
                         actionName: "FakeMouse", keyName: "FakeMouse")
        if id == nil {
            ActionDispatcher.unregister(key: KeyCodeNames.fakeMouse)
        }
    }

    func movementHandler(xValue: CGFloat, yValue: CGFloat) {
        pos.x = xValue
        pos.y = yValue
        Toucher.touchcam(point: pos, phase: UITouch.Phase.moved, tid: &id,
                         actionName: "FakeMouse", keyName: "FakeMouse")
    }

    func invalidate() {
        ActionDispatcher.unregister(key: KeyCodeNames.fakeMouse)
        Toucher.touchcam(point: pos ?? CGPoint(x: 10, y: 10),
                         phase: UITouch.Phase.ended, tid: &self.id,
                         actionName: "FakeMouse", keyName: "FakeMouse")
    }

}

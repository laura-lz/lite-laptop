import ApplicationServices
import CoreGraphics
import Foundation

private func currentMouseLocation() -> CGPoint {
    CGEvent(source: nil)?.location ?? CGPoint(x: 0, y: 0)
}

private func postMove(dx: Double, dy: Double) {
    let current = currentMouseLocation()
    let next = CGPoint(x: current.x + dx, y: current.y + dy)
    CGEvent(
        mouseEventSource: nil,
        mouseType: .mouseMoved,
        mouseCursorPosition: next,
        mouseButton: .left
    )?.post(tap: .cghidEventTap)
}

private func postClick() {
    let location = currentMouseLocation()
    CGEvent(
        mouseEventSource: nil,
        mouseType: .leftMouseDown,
        mouseCursorPosition: location,
        mouseButton: .left
    )?.post(tap: .cghidEventTap)
    CGEvent(
        mouseEventSource: nil,
        mouseType: .leftMouseUp,
        mouseCursorPosition: location,
        mouseButton: .left
    )?.post(tap: .cghidEventTap)
}

private func postScroll(dx: Int32, dy: Int32) {
    CGEvent(
        scrollWheelEvent2Source: nil,
        units: .pixel,
        wheelCount: 2,
        wheel1: dy,
        wheel2: dx,
        wheel3: 0
    )?.post(tap: .cghidEventTap)
}

print("Pointer injector ready. Grant Accessibility permission if macOS prompts.")

while let line = readLine() {
    let parts = line.split(separator: " ")
    guard let command = parts.first else { continue }

    switch command {
    case "move" where parts.count == 3:
        if let dx = Double(parts[1]), let dy = Double(parts[2]) {
            postMove(dx: dx, dy: dy)
        }
    case "click":
        postClick()
    case "scroll" where parts.count == 3:
        if let dx = Int32(parts[1]), let dy = Int32(parts[2]) {
            postScroll(dx: dx, dy: dy)
        }
    default:
        fputs("Ignoring unknown command: \(line)\n", stderr)
    }
}

import AppKit

enum DeviceIcon {
    static func label(for type: String) -> String {
        switch type {
        case "keyboard": return "键盘"
        case "mouse": return "鼠标"
        case "headset": return "耳机"
        case "speaker": return "音箱"
        case "watch": return "手表"
        case "phone": return "手机"
        default: return "设备"
        }
    }

    static func image(for type: String, size: CGFloat = 18) -> NSImage {
        let image = NSImage(size: NSSize(width: size, height: size))
        image.lockFocus()
        NSColor.black.setFill()
        NSColor.black.setStroke()
        let transform = NSAffineTransform()
        transform.scale(by: size / 18)
        transform.concat()

        switch type {
        case "keyboard": drawKeyboard()
        case "mouse": drawMouse()
        case "headset": drawHeadset()
        case "speaker": drawSpeaker()
        case "watch": drawWatch()
        case "phone": drawPhone()
        default: drawBattery()
        }

        image.unlockFocus()
        image.isTemplate = true
        return image
    }

    private static func outline(_ rect: NSRect, radius: CGFloat, width: CGFloat) {
        let path = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
        path.lineWidth = width
        path.stroke()
    }

    private static func line(from start: NSPoint, to end: NSPoint, width: CGFloat = 1.0) {
        let path = NSBezierPath()
        path.move(to: start)
        path.line(to: end)
        path.lineWidth = width
        path.stroke()
    }

    private static func key(_ rect: NSRect, radius: CGFloat = 0.3) {
        NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
    }

    private static func drawKeyboard() {
        outline(NSRect(x: 1, y: 4.2, width: 16, height: 9.6), radius: 1.6, width: 1.1)
        for row in 0..<3 {
            for column in 0..<6 {
                key(NSRect(x: 2.5 + CGFloat(column) * 2.25,
                           y: 10.6 - CGFloat(row) * 2.3,
                           width: 1.5, height: 1.3))
            }
        }
        key(NSRect(x: 5.5, y: 4.8, width: 7, height: 1.2), radius: 0.4)
    }

    private static func drawMouse() {
        outline(NSRect(x: 5, y: 1.2, width: 8, height: 15.6), radius: 4, width: 1.2)
        line(from: NSPoint(x: 5, y: 10.5), to: NSPoint(x: 13, y: 10.5))
        line(from: NSPoint(x: 9, y: 10.5), to: NSPoint(x: 9, y: 16.8))
        key(NSRect(x: 8.4, y: 12.4, width: 1.2, height: 2.2), radius: 0.6)
    }

    private static func drawHeadset() {
        let band = NSBezierPath()
        band.move(to: NSPoint(x: 2.6, y: 9.5))
        band.curve(to: NSPoint(x: 15.4, y: 9.5),
                   controlPoint1: NSPoint(x: 2.6, y: 17.6),
                   controlPoint2: NSPoint(x: 15.4, y: 17.6))
        band.lineWidth = 1.6
        band.stroke()
        key(NSRect(x: 1.4, y: 5.4, width: 4.2, height: 5.4), radius: 1.6)
        key(NSRect(x: 12.4, y: 5.4, width: 4.2, height: 5.4), radius: 1.6)
    }

    private static func drawSpeaker() {
        outline(NSRect(x: 4.5, y: 1.2, width: 9, height: 15.6), radius: 1.8, width: 1.2)
        NSBezierPath(ovalIn: NSRect(x: 6.6, y: 9.4, width: 4.8, height: 4.8)).fill()
        let tweeter = NSBezierPath(ovalIn: NSRect(x: 7.7, y: 4.4, width: 2.6, height: 2.6))
        tweeter.lineWidth = 1.0
        tweeter.stroke()
    }

    private static func drawWatch() {
        outline(NSRect(x: 4.8, y: 5.6, width: 8.4, height: 8.4), radius: 2.0, width: 1.2)
        key(NSRect(x: 6.4, y: 14, width: 5.2, height: 2.6), radius: 0.8)
        key(NSRect(x: 6.4, y: 3, width: 5.2, height: 2.6), radius: 0.8)
        NSBezierPath(ovalIn: NSRect(x: 13.2, y: 9.2, width: 1.2, height: 1.6)).fill()
    }

    private static func drawPhone() {
        outline(NSRect(x: 5.5, y: 0.9, width: 7, height: 16.2), radius: 1.6, width: 1.2)
        line(from: NSPoint(x: 7.6, y: 2.6), to: NSPoint(x: 10.4, y: 2.6))
    }

    private static func drawBattery() {
        outline(NSRect(x: 2.2, y: 5.2, width: 12.4, height: 7.6), radius: 1.4, width: 1.1)
        key(NSRect(x: 14.8, y: 7.4, width: 1.2, height: 3.2), radius: 0.4)
        key(NSRect(x: 3.6, y: 6.6, width: 7.2, height: 4.8), radius: 0.8)
    }
}

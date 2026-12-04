// Usage: set-icon <image.png> <app bundle>. Attaches the image as the bundle's custom icon.
// macOS 26 draws a legacy .icns small on a grey tile; a custom icon is shown exactly as drawn.
import AppKit
let a = CommandLine.arguments
guard a.count == 3, let img = NSImage(contentsOfFile: a[1]) else { print("usage: set-icon <png> <app>"); exit(1) }
exit(NSWorkspace.shared.setIcon(img, forFile: a[2], options: []) ? 0 : 1)

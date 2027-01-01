import CoreGraphics
import Darwin
import Foundation

let ownerName = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "DesktopItemsSampleApp"

func matchesOwner(_ name: String) -> Bool {
    return name == ownerName || name.contains("DesktopItemsSampleApp")
}

func findWindowNumber() -> Int? {
    guard let infos = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] else {
        return nil
    }
    var best: (number: Int, area: Double)?
    for info in infos {
        guard let owner = info[kCGWindowOwnerName as String] as? String, matchesOwner(owner) else { continue }
        guard let layer = info[kCGWindowLayer as String] as? Int, layer == 0 else { continue }
        guard let bounds = info[kCGWindowBounds as String] as? [String: Any],
              let width = bounds["Width"] as? Double,
              let height = bounds["Height"] as? Double,
              let number = info[kCGWindowNumber as String] as? Int else { continue }
        let area = width * height
        if best == nil || area > best!.area {
            best = (number, area)
        }
    }
    return best?.number
}

let deadline = Date().addingTimeInterval(10)
while true {
    if let number = findWindowNumber() {
        print(number)
        exit(0)
    }
    if Date() >= deadline {
        break
    }
    Thread.sleep(forTimeInterval: 0.25)
}
FileHandle.standardError.write(Data("no on-screen window found for owner: \(ownerName)\n".utf8))
exit(1)

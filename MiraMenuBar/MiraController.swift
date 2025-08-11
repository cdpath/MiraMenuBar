//
//  MiraController.swift
//  MiraMenuBar
//
//
//

import Foundation

enum MiraMode: CaseIterable {
    case speed
    case text
    case image
    case video
    case read
    
    var displayName: String {
        switch self {
        case .speed: return "Speed"
        case .text: return "Text"
        case .image: return "Image"
        case .video: return "Video"
        case .read: return "Read"
        }
    }
    
    var settings: MiraSettings {
        switch self {
        case .speed:
            return MiraSettings(
                refreshMode: .a2,
                contrast: 8,
                speed: 7,
                ditherMode: 0,
                whiteFilter: 0,
                blackFilter: 0
            )
        case .text:
            return MiraSettings(
                refreshMode: .a2,
                contrast: 7,
                speed: 6,
                ditherMode: 1,
                whiteFilter: 0,
                blackFilter: 0
            )
        case .image:
            return MiraSettings(
                refreshMode: .directUpdate,
                contrast: 7,
                speed: 5,
                ditherMode: 0,
                whiteFilter: 0,
                blackFilter: 0
            )
        case .video:
            return MiraSettings(
                refreshMode: .a2,
                contrast: 7,
                speed: 6,
                ditherMode: 2,
                whiteFilter: 10,
                blackFilter: 0
            )
        case .read:
            return MiraSettings(
                refreshMode: .directUpdate,
                contrast: 7,
                speed: 5,
                ditherMode: 3,
                whiteFilter: 12,
                blackFilter: 10
            )
        }
    }
}

struct MiraSettings {
    let refreshMode: MiraHIDController.RefreshMode
    let contrast: Int
    let speed: Int
    let ditherMode: Int
    let whiteFilter: Int
    let blackFilter: Int
}

class MiraController {
    private let hidController = MiraHIDController()
    private(set) var lastAppliedMode: MiraMode?
    
    init() {
        print("MiraController initialized with native HID support")
        // Try to connect immediately
        _ = hidController.connect()
    }
    
    func applyMode(_ mode: MiraMode) async {
        let settings = mode.settings
        
        // Apply all settings in sequence
        var success = true
        
        success = hidController.setRefreshMode(settings.refreshMode) && success
        success = hidController.setContrast(settings.contrast) && success
        success = hidController.setSpeed(settings.speed) && success
        success = hidController.setDitherMode(settings.ditherMode) && success
        success = hidController.setColorFilter(whiteFilter: settings.whiteFilter, blackFilter: settings.blackFilter) && success
        // Force a refresh to visibly apply settings
        success = hidController.refresh() && success
        
        if success {
            print("Successfully applied \(mode.displayName) mode")
            lastAppliedMode = mode
            let displayName = mode.displayName
            await MainActor.run {
                NotificationCenter.default.post(name: .MiraModeChanged, object: nil, userInfo: ["mode": displayName])
            }
        } else {
            print("Failed to apply \(mode.displayName) mode")
        }
    }
    
    func refreshDisplay() async {
        if hidController.refresh() {
            print("Display refreshed successfully")
        } else {
            print("Failed to refresh display")
        }
    }
    
    func antishake() async {
        if hidController.setAutoDitherMode() {
            print("Antishake applied successfully")
        } else {
            print("Failed to apply antishake")
        }
    }
    
    func isConnected() -> Bool {
        return hidController.connect()
    }

    func isCurrentlyConnected() -> Bool {
        return hidController.isCurrentlyConnected()
    }

    func currentMode() -> MiraMode? {
        return lastAppliedMode
    }

    func rescan() {
        hidController.rescan()
    }
}

extension Notification.Name {
    static let MiraModeChanged = Notification.Name("MiraModeChanged")
}
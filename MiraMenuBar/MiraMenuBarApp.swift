//
//  MiraMenuBarApp.swift
//  MiraMenuBar
//
//
//

import AppKit
import SwiftUI

@main
struct MiraMenuBarApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    
    var body: some Scene {
        Settings {
            EmptyView()
        }
    }
}

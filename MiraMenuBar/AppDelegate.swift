//
//  AppDelegate.swift
//  MiraMenuBar
//
//
//

import AppKit
import SwiftUI

class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusBarController: StatusBarController?
    
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Set up as menu bar only app
        NSApp.setActivationPolicy(.accessory)
        
        // Initialize status bar controller
        statusBarController = StatusBarController()
        
        print("MiraMenuBar launched successfully")
    }
    
    func applicationWillTerminate(_ notification: Notification) {
        statusBarController = nil
        print("MiraMenuBar terminated")
    }
}
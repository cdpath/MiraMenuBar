//
//  StatusBarController.swift
//  MiraMenuBar
//
//
//

import AppKit
import SwiftUI

class StatusBarController: NSObject {
    private var statusItem: NSStatusItem?
    private var miraController = MiraController()
    
    override init() {
        super.init()
        setupStatusBar()
        observeConnectionChanges()
    }
    
    private func setupStatusBar() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        
        updateStatusBarAppearance()
        
        if let statusItem = statusItem, let button = statusItem.button {
            button.action = #selector(statusItemClicked)
            button.target = self
        }
        
        updateMenu()
        
        // Check device connection after a short delay
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            self.checkDeviceConnection()
        }
    }
    
    @objc private func statusItemClicked() {
        updateMenu()
    }
    
    private func updateStatusBarAppearance() {
        guard let statusItem = statusItem, let button = statusItem.button else { return }
        
        let isConnected = miraController.isCurrentlyConnected()
        button.title = ""
        button.image = statusBarIcon(isConnected: isConnected)
        button.imagePosition = .imageOnly
        button.contentTintColor = isConnected ? NSColor.systemGreen : NSColor.labelColor
        button.toolTip = isConnected ? "Mira display connected" : "Mira display not found"
    }
    
    @objc private func checkDeviceConnection() {
        miraController.rescan()
        updateStatusBarAppearance()
        updateMenu()
    }
    
    private func updateMenu() {
        let menu = NSMenu()
        
        // Device status
        let isConnected = miraController.isCurrentlyConnected()
        let statusItem = NSMenuItem(
            title: isConnected ? "Device: Connected" : "Device: Not Found",
            action: nil,
            keyEquivalent: ""
        )
        statusItem.isEnabled = false
        menu.addItem(statusItem)
        
        menu.addItem(NSMenuItem.separator())
        
        // Modes section (inline in root menu)
        let modesHeader = NSMenuItem(title: "Modes", action: nil, keyEquivalent: "")
        modesHeader.isEnabled = false
        menu.addItem(modesHeader)

        for mode in MiraMode.allCases {
            let item = NSMenuItem(
                title: mode.displayName,
                action: #selector(applyMode(_:)),
                keyEquivalent: ""
            )
            item.target = self
            item.representedObject = mode
            item.isEnabled = isConnected
            menu.addItem(item)
        }

        menu.addItem(NSMenuItem.separator())
        
        // Actions
        let actionsHeader = NSMenuItem(title: "Actions", action: nil, keyEquivalent: "")
        actionsHeader.isEnabled = false
        menu.addItem(actionsHeader)

        let antishakeItem = NSMenuItem(
            title: "Antishake",
            action: #selector(antishake),
            keyEquivalent: ""
        )
        antishakeItem.target = self
        antishakeItem.isEnabled = isConnected
        menu.addItem(antishakeItem)

        let refreshItem = NSMenuItem(
            title: "Refresh Display",
            action: #selector(refreshDisplay),
            keyEquivalent: ""
        )
        refreshItem.target = self
        refreshItem.isEnabled = isConnected
        menu.addItem(refreshItem)
        
        menu.addItem(NSMenuItem.separator())
        
        // Reconnect option
        let reconnectItem = NSMenuItem(
            title: "Detect Display",
            action: #selector(checkDeviceConnection),
            keyEquivalent: ""
        )
        reconnectItem.target = self
        menu.addItem(reconnectItem)
        
        menu.addItem(NSMenuItem.separator())
        
        // Quit
        let quitItem = NSMenuItem(
            title: "Quit MiraMenuBar",
            action: #selector(quitApp),
            keyEquivalent: "q"
        )
        quitItem.target = self
        menu.addItem(quitItem)
        
        self.statusItem?.menu = menu
    }

    private func observeConnectionChanges() {
        NotificationCenter.default.addObserver(self, selector: #selector(onConnectionChanged(_:)), name: .MiraHIDConnectionChanged, object: nil)
    }

    @objc private func onConnectionChanged(_ notification: Notification) {
        DispatchQueue.main.async {
            self.updateStatusBarAppearance()
            self.updateMenu()
        }
    }

    private func statusBarIcon(isConnected: Bool) -> NSImage? {
        // Use SF Symbols for a clean menu bar icon
        // We use "display" for both states and tint it green when connected
        let symbolName = "display"
        guard let baseImage = NSImage(systemSymbolName: symbolName, accessibilityDescription: "Mira") else {
            return nil
        }
        let config = NSImage.SymbolConfiguration(pointSize: 16, weight: .regular)
        return baseImage.withSymbolConfiguration(config)
    }
    
    @objc private func applyMode(_ sender: NSMenuItem) {
        guard let mode = sender.representedObject as? MiraMode else { return }
        
        Task {
            await miraController.applyMode(mode)
        }
    }
    
    @objc private func refreshDisplay() {
        Task {
            await miraController.refreshDisplay()
        }
    }
    
    @objc private func antishake() {
        Task {
            await miraController.antishake()
        }
    }
    
    @objc private func quitApp() {
        NSApp.terminate(nil)
    }
}
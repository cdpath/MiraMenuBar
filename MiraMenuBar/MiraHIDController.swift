//
//  MiraHIDController.swift
//  MiraMenuBar
//
//
//

import Foundation
import IOKit.hid

class MiraHIDController {
    private let vendorID: UInt16 = 0x0416
    private let productID: UInt16 = 0x5020
    private let usbReportID: UInt8 = 0x00
    private let sleepAfterWriteMS: UInt32 = 500
    
    private var device: IOHIDDevice?
    private var manager: IOHIDManager?
    var useFeatureReports: Bool = false
    
    // Operation codes
    enum OpCode: UInt8 {
        case refresh = 0x01
        case setRefreshMode = 0x02
        case setSpeed = 0x04
        case setContrast = 0x05
        case setColdLight = 0x06
        case setWarmLight = 0x07
        case setDitherMode = 0x09
        case setColorFilter = 0x11
        case setAutoDitherMode = 0x12
    }
    
    // Refresh modes
    enum RefreshMode: UInt8 {
        case directUpdate = 0x01
        case grayUpdate = 0x02
        case a2 = 0x03
    }
    
    init() {
        setupHIDManager()
    }
    
    deinit {
        disconnect()
    }
    
    private func setupHIDManager() {
        let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        
        let matchingDict: [String: Any] = [
            kIOHIDVendorIDKey: vendorID,
            kIOHIDProductIDKey: productID
        ]
        
        IOHIDManagerSetDeviceMatching(manager, matchingDict as CFDictionary)
        print("[HID] Set device matching to VID=0x\(String(format: "%04X", vendorID)) PID=0x\(String(format: "%04X", productID))")
        
        let context = UnsafeMutableRawPointer(Unmanaged.passUnretained(self).toOpaque())
        IOHIDManagerRegisterDeviceMatchingCallback(manager, { inContext, _, _, device in
            guard let inContext = inContext else { return }
            let controller = Unmanaged<MiraHIDController>.fromOpaque(inContext).takeUnretainedValue()
            controller.deviceConnected(device)
        }, context)
        
        IOHIDManagerRegisterDeviceRemovalCallback(manager, { inContext, _, _, device in
            guard let inContext = inContext else { return }
            let controller = Unmanaged<MiraHIDController>.fromOpaque(inContext).takeUnretainedValue()
            controller.deviceDisconnected(device)
        }, context)
        
        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
        let openResult = IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))
        if openResult != kIOReturnSuccess {
            print("[HID] IOHIDManagerOpen failed: \(openResult)")
        }
        
        self.manager = manager

        // Immediately enumerate visible devices for debugging and to catch already-plugged devices
        enumerateAndAttachMatchingDevice()
    }
    
    private func deviceConnected(_ device: IOHIDDevice) {
        // Filter to only consider interfaces that can accept output/feature reports
        let maxOut = IOHIDDeviceGetProperty(device, kIOHIDMaxOutputReportSizeKey as CFString) as? Int ?? 0
        let maxFeat = IOHIDDeviceGetProperty(device, kIOHIDMaxFeatureReportSizeKey as CFString) as? Int ?? 0
        if maxOut <= 0 && maxFeat <= 0 {
            print("[HID] Skipping interface with no writable report channel (maxOut=\(maxOut), maxFeat=\(maxFeat))")
            return
        }

        // Open the device for communication with retries and multiple strategies
        if tryOpenDevice(device) {
            self.device = device
            print("Mira device connected and opened successfully")
            DispatchQueue.main.async {
                NotificationCenter.default.post(name: .MiraHIDConnectionChanged, object: nil, userInfo: ["connected": true])
            }
        } else {
            self.device = nil
        }
    }
    
    private func deviceDisconnected(_ device: IOHIDDevice) {
        if self.device == device {
            IOHIDDeviceClose(device, IOOptionBits(kIOHIDOptionsTypeNone))
            self.device = nil
            print("Mira device disconnected")
            DispatchQueue.main.async {
                NotificationCenter.default.post(name: .MiraHIDConnectionChanged, object: nil, userInfo: ["connected": false])
            }
        }
    }
    
    func connect() -> Bool {
        if device == nil {
            // Try to enumerate now (in case callbacks have not fired yet)
            enumerateAndAttachMatchingDevice()
        }
        guard device != nil else {
            print("No Mira device found")
            return false
        }
        return true
    }
    
    func disconnect() {
        if let device = device {
            IOHIDDeviceClose(device, IOOptionBits(kIOHIDOptionsTypeNone))
        }
        if let manager = manager {
            IOHIDManagerClose(manager, IOOptionBits(kIOHIDOptionsTypeNone))
            self.manager = nil
        }
        device = nil
        print("Mira device disconnected")
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: .MiraHIDConnectionChanged, object: nil, userInfo: ["connected": false])
        }
    }

    func rescan() {
        // Re-enumerate devices and try to attach
        print("[HID] Rescanning for Mira device...")
        enumerateAndAttachMatchingDevice()
    }
    
    private func writeReport(_ data: [UInt8]) -> Bool {
        guard let device = device else {
            print("No device connected")
            return false
        }
        
        var report = data
        let reportID = report.removeFirst()
        
        let reportType: IOHIDReportType = useFeatureReports ? kIOHIDReportTypeFeature : kIOHIDReportTypeOutput
        let result = report.withUnsafeBufferPointer { buffer in
            IOHIDDeviceSetReport(device, reportType, CFIndex(reportID), buffer.baseAddress!, buffer.count)
        }
        
        if result == noErr {
            usleep(sleepAfterWriteMS * 1000) // Convert ms to microseconds
            return true
        } else {
            print("Failed to write report (type=\(useFeatureReports ? "Feature" : "Output")): \(result) (kIOUSBNotOpen2: -536870195). ReportID=0x\(String(format: "%02X", reportID)) Bytes=\(report.map { String(format: "%02X", $0) }.joined(separator: " "))")
            if result == -536870195 {
                print("Device not properly opened - trying to reopen...")
                let reopenResult = IOHIDDeviceOpen(device, IOOptionBits(kIOHIDOptionsTypeNone))
                if reopenResult == noErr {
                    print("Device reopened successfully")
                    // Try the write again
                    let retryResult = report.withUnsafeBufferPointer { buffer in
                        IOHIDDeviceSetReport(device, reportType, CFIndex(reportID), buffer.baseAddress!, buffer.count)
                    }
                    if retryResult == noErr {
                        usleep(sleepAfterWriteMS * 1000)
                        return true
                    }
                }
            }
            // Fallback: if using Output reports and it failed, try Feature reports once
            if !useFeatureReports {
                let fallbackResult = report.withUnsafeBufferPointer { buffer in
                    IOHIDDeviceSetReport(device, kIOHIDReportTypeFeature, CFIndex(reportID), buffer.baseAddress!, buffer.count)
                }
                if fallbackResult == noErr {
                    print("Write succeeded via Feature report fallback")
                    usleep(sleepAfterWriteMS * 1000)
                    return true
                }
            }
            return false
        }
    }

    // MARK: - Device enumeration

    private func enumerateAndAttachMatchingDevice() {
        guard let manager = manager else { return }
        guard let deviceSet = IOHIDManagerCopyDevices(manager) else {
            print("[HID] No devices visible to IOHIDManager (nil set)")
            return
        }
        let count = CFSetGetCount(deviceSet)
        if count == 0 {
            print("[HID] No HID devices currently visible")
            return
        }
        var values = Array(repeating: UnsafeRawPointer?.none, count: count)
        CFSetGetValues(deviceSet, &values)
        for rawPointer in values {
            guard let rawPointer = rawPointer else { continue }
            let hidDevice: IOHIDDevice = unsafeBitCast(rawPointer, to: IOHIDDevice.self)

            let vid = IOHIDDeviceGetProperty(hidDevice, kIOHIDVendorIDKey as CFString) as? Int ?? -1
            let pid = IOHIDDeviceGetProperty(hidDevice, kIOHIDProductIDKey as CFString) as? Int ?? -1
            let product = IOHIDDeviceGetProperty(hidDevice, kIOHIDProductKey as CFString) as? String ?? "<unknown>"
            let transport = IOHIDDeviceGetProperty(hidDevice, kIOHIDTransportKey as CFString) as? String ?? "<unknown>"
            print("[HID] Found device VID=0x\(String(format: "%04X", vid)) PID=0x\(String(format: "%04X", pid)) Product=\(product) Transport=\(transport)")

            if vid == Int(vendorID) && pid == Int(productID) {
                // Prefer interfaces that support writing
                let maxOut = IOHIDDeviceGetProperty(hidDevice, kIOHIDMaxOutputReportSizeKey as CFString) as? Int ?? 0
                let maxFeat = IOHIDDeviceGetProperty(hidDevice, kIOHIDMaxFeatureReportSizeKey as CFString) as? Int ?? 0
                print("[HID] Candidate interface maxOut=\(maxOut) maxFeat=\(maxFeat)")
                guard maxOut > 0 || maxFeat > 0 else {
                    continue
                }

                if tryOpenDevice(hidDevice) {
                    self.device = hidDevice
                    print("[HID] Attached to Mira device: \(product)")
                    DispatchQueue.main.async {
                        NotificationCenter.default.post(name: .MiraHIDConnectionChanged, object: nil, userInfo: ["connected": true])
                    }
                    return
                }
            }
        }
        print("[HID] No matching device attached (VID=0x\(String(format: "%04X", vendorID)) PID=0x\(String(format: "%04X", productID)) )")
    }

    private func tryOpenDevice(_ device: IOHIDDevice) -> Bool {
        // Log interface details to help diagnose permission/interface issues
        let usagePage = IOHIDDeviceGetProperty(device, kIOHIDPrimaryUsagePageKey as CFString) as? Int ?? -1
        let usage = IOHIDDeviceGetProperty(device, kIOHIDPrimaryUsageKey as CFString) as? Int ?? -1
        let maxOut = IOHIDDeviceGetProperty(device, kIOHIDMaxOutputReportSizeKey as CFString) as? Int ?? -1
        let maxFeat = IOHIDDeviceGetProperty(device, kIOHIDMaxFeatureReportSizeKey as CFString) as? Int ?? -1
        print("[HID] Interface info usagePage=0x\(String(format: "%04X", usagePage)) usage=0x\(String(format: "%04X", usage)) maxOut=\(maxOut) maxFeat=\(maxFeat)")

        // Some interfaces may deny open; retry a few times with small delays
        let strategies: [IOOptionBits] = [IOOptionBits(kIOHIDOptionsTypeNone), IOOptionBits(kIOHIDOptionsTypeSeizeDevice)]
        for attempt in 1...4 {
            for option in strategies {
                let result = IOHIDDeviceOpen(device, option)
                if result == noErr {
                    return true
                }
                print("IOHIDDeviceOpen failed (attempt \(attempt), option=\(option == IOOptionBits(kIOHIDOptionsTypeNone) ? "none" : "seize")): \(result)")
            }
            usleep(150_000) // 150ms
        }
        return false
    }
    
    // MARK: - Public Methods
    
    func refresh() -> Bool {
        return writeReport([usbReportID, OpCode.refresh.rawValue])
    }
    
    func setRefreshMode(_ mode: RefreshMode) -> Bool {
        return writeReport([usbReportID, OpCode.setRefreshMode.rawValue, mode.rawValue])
    }
    
    func setSpeed(_ speed: Int) -> Bool {
        guard speed >= 1 && speed <= 7 else {
            print("Speed must be between 1 and 7")
            return false
        }
        let adjustedSpeed = 11 - speed
        return writeReport([usbReportID, OpCode.setSpeed.rawValue, UInt8(adjustedSpeed)])
    }
    
    func setContrast(_ contrast: Int) -> Bool {
        guard contrast >= 0 && contrast <= 15 else {
            print("Contrast must be between 0 and 15")
            return false
        }
        return writeReport([usbReportID, OpCode.setContrast.rawValue, UInt8(contrast)])
    }
    
    func setDitherMode(_ mode: Int) -> Bool {
        guard mode >= 0 && mode <= 3 else {
            print("Dither mode must be between 0 and 3")
            return false
        }
        return writeReport([usbReportID, OpCode.setDitherMode.rawValue, UInt8(mode)])
    }
    
    func setColorFilter(whiteFilter: Int, blackFilter: Int) -> Bool {
        guard whiteFilter >= 0 && whiteFilter <= 254 && blackFilter >= 0 && blackFilter <= 254 else {
            print("Filter values must be between 0 and 254")
            return false
        }
        let adjustedWhite = 255 - whiteFilter
        return writeReport([usbReportID, OpCode.setColorFilter.rawValue, UInt8(adjustedWhite), UInt8(blackFilter)])
    }
    
    func setAutoDitherMode() -> Bool {
        // High auto dither mode: {1, 0, 50, 30}
        let autoDitherMode: [UInt8] = [1, 0, 50, 30]
        var report = [usbReportID, OpCode.setAutoDitherMode.rawValue]
        report.append(contentsOf: autoDitherMode)
        return writeReport(report)
    }
    
    // MARK: - Status helpers
    func isCurrentlyConnected() -> Bool {
        return device != nil
    }
}

extension Notification.Name {
    static let MiraHIDConnectionChanged = Notification.Name("MiraHIDConnectionChanged")
}
MiraMenuBar

A small macOS menu bar app to control Mira E‑ink displays via native HID.

Features

- Native HID control (no external tools)
- Modes: Speed, Text, Image, Video, Read
- Detect Display: manually rescan and refresh the connection state
- Actions: Antishake, Refresh Display
- Menu bar only, runs in the background

Requirements

- macOS 13.0+
- Mira E‑ink display (VID: 0x0416, PID: 0x5020)

Install

1) Open `MiraMenuBar.xcodeproj` in Xcode
2) Build and Run

Usage

- The menu bar icon indicates connection. It tints green when connected.
- Menu structure:
  - Device: Connected / Not Found
  - Modes: Speed, Text, Image, Video, Read
  - Actions: Antishake, Refresh Display
  - Detect Display
  - Quit MiraMenuBar
- The current mode is not displayed; only switching is provided.

Mode notes

- Speed: favors responsiveness
- Text: tuned for reading text
- Image: direct updates for static images
- Video: balanced for motion
- Read: for long reading sessions

Technical

- Uses IOKit HID with USB reports
- Vendor ID 0x0416, Product ID 0x5020

Troubleshooting

- If the device isn’t detected, click Detect Display to rescan
- Replug the USB cable if needed
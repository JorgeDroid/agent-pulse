import AppKit
import SwiftUI

/// A borderless, always-on-top NSPanel for displaying agent status.
class FloatingPanel: NSPanel {
    
    init(contentRect: NSRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.nonactivatingPanel, .borderless, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        
        // Always on top system-wide
        level = .statusBar
        
        // Transparent titlebar with no visible chrome
        titlebarAppearsTransparent = true
        titleVisibility = .hidden
        
        // Make it a floating utility panel
        isFloatingPanel = true
        
        // Allow it to be visible on all Spaces
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        
        // Visual: rounded corners
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        
        // Don't hide when app loses focus
        hidesOnDeactivate = false
        
        // Allow moving by dragging anywhere
        isMovableByWindowBackground = true
        
        // Remember position
        setFrameAutosaveName("AgentMonitorFloatingPanel")
        
        // Auto-reanchor to top right when the content resizes dynamically
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleResize),
            name: NSWindow.didResizeNotification,
            object: self
        )
        
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleMove),
            name: NSWindow.didMoveNotification,
            object: self
        )
    }
    
    private var lastTopRight: NSPoint?
    
    @objc private func handleMove() {
        lastTopRight = NSPoint(x: frame.maxX, y: frame.maxY)
    }
    
    @objc private func handleResize() {
        guard let targetTopRight = lastTopRight else {
            anchorTopRight()
            return
        }
        let w = frame.width
        let h = frame.height
        let x = targetTopRight.x - w
        let y = targetTopRight.y - h
        setFrameOrigin(NSPoint(x: x, y: y))
    }
    
    func anchorTopRight() {
        if let screen = NSScreen.main {
            let screenFrame = screen.visibleFrame
            // Position panel at top right corner with 20pt padding
            let w = frame.width
            let h = frame.height
            let x = screenFrame.maxX - w - 20
            let y = screenFrame.maxY - h - 20
            setFrameOrigin(NSPoint(x: x, y: y))
            lastTopRight = NSPoint(x: x + w, y: y + h)
        }
    }
}


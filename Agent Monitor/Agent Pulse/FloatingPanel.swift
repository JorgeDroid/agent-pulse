import AppKit
import SwiftUI

/// A borderless, always-on-top NSPanel for displaying agent status.
class FloatingPanel: NSPanel {
    
    init(contentRect: NSRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.nonactivatingPanel, .titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        
        // Always on top
        level = .floating
        
        // Transparent titlebar with no visible chrome
        titlebarAppearsTransparent = true
        titleVisibility = .hidden
        
        // Make it a floating utility panel
        isFloatingPanel = true
        
        // Allow it to be visible on all Spaces
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        
        // Visual: rounded corners, shadow
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        
        // Don't hide when app loses focus
        hidesOnDeactivate = false
        
        // Allow moving by dragging anywhere
        isMovableByWindowBackground = true
        
        // Remember position
        setFrameAutosaveName("AgentMonitorFloatingPanel")
    }
}

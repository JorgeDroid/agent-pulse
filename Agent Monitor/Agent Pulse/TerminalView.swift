import SwiftUI
import SwiftTerm
import AppKit

struct NativeTerminalView: NSViewRepresentable {
    @ObservedObject var launcher: TerminalLauncher
    
    func makeNSView(context: Context) -> LocalProcessTerminalView {
        let terminalView = LocalProcessTerminalView(frame: .zero)
        
        // We set the processDelegate to handle lifecycle and resizing.
        terminalView.processDelegate = context.coordinator
        
        launcher.setup(view: terminalView)
        
        // Request focus after the view is added to the window
        DispatchQueue.main.async {
            terminalView.window?.makeFirstResponder(terminalView)
        }
        
        return terminalView
    }
    
    func updateNSView(_ nsView: LocalProcessTerminalView, context: Context) {
        // Re-focus when switching tabs
        if nsView.window?.firstResponder != nsView {
            DispatchQueue.main.async {
                nsView.window?.makeFirstResponder(nsView)
            }
        }
    }
    
    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }
    
    class Coordinator: NSObject, LocalProcessTerminalViewDelegate, TerminalViewDelegate {
        var parent: NativeTerminalView
        
        init(_ parent: NativeTerminalView) {
            self.parent = parent
        }
        
        // MARK: - Overloads to satisfy both protocols
        
        func sizeChanged(source: TerminalView, newCols: Int, newRows: Int) {
            if let lpView = source as? LocalProcessTerminalView {
                lpView.terminal.resize(cols: newCols, rows: newRows)
            }
        }

        func sizeChanged(source: LocalProcessTerminalView, newCols: Int, newRows: Int) {
            source.terminal.resize(cols: newCols, rows: newRows)
        }
        
        func setTerminalTitle(source: TerminalView, title: String) {}
        func setTerminalTitle(source: LocalProcessTerminalView, title: String) {}
        
        func processTerminated(source: TerminalView, exitCode: Int32?) {
            #if DEBUG
            PulseLogger.debug("Process terminated with exit code: \(String(describing: exitCode))", category: .terminal)
            #endif
        }
        
        // MARK: - Required TerminalViewDelegate methods
        
        func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {}
        
        func clipboardCopy(source: TerminalView, content: Data) {
            if let str = String(data: content, encoding: .utf8) {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(str, forType: .string)
            }
        }
        
        func rangeChanged(source: TerminalView, startY: Int, endY: Int) {}
        
        func send(source: TerminalView, data: ArraySlice<UInt8>) {
            // LocalProcessTerminalView has a send(data:) method that forwards to terminal.send
            if let lpView = source as? LocalProcessTerminalView {
                lpView.send(data: data)
            }
        }
        
        func scrolled(source: TerminalView, position: Double) {}
        func handlePop(source: TerminalView) {}
        func handleBell(source: TerminalView) {}
        func requestRedraw(source: TerminalView) {}
        func showCursor(source: TerminalView) {}
        func hideCursor(source: TerminalView) {}
    }
}

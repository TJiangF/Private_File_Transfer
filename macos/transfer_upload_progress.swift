import Cocoa
import Foundation

final class Uploader: NSObject, NSApplicationDelegate, URLSessionTaskDelegate, URLSessionDataDelegate {
    var window: NSWindow!
    var progress: NSProgressIndicator!
    var label: NSTextField!
    var session: URLSession!
    var responseData = Data()
    let token: String
    let permanent: String
    let files: [URL]

    init(token: String, permanent: String, files: [URL]) {
        self.token = token
        self.permanent = permanent
        self.files = files
        super.init()
    }

    func start() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.delegate = self
        buildUI()
        app.run()
    }

    func buildUI() {
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 440, height: 130),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "上传到 transfer.tfworks.cn"
        window.center()
        label = NSTextField(labelWithString: "准备上传…")
        label.frame = NSRect(x: 20, y: 78, width: 400, height: 22)
        label.font = NSFont.systemFont(ofSize: 13)
        progress = NSProgressIndicator(frame: NSRect(x: 20, y: 42, width: 400, height: 20))
        progress.minValue = 0
        progress.maxValue = 100
        progress.doubleValue = 0
        progress.isIndeterminate = false
        window.contentView?.addSubview(label)
        window.contentView?.addSubview(progress)
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        upload()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return true
    }

    func upload() {
        let boundary = "----Transfer" + UUID().uuidString
        var body = Data()
        func append(_ text: String) {
            body.append(Data(text.utf8))
        }
        for file in files {
            guard let data = try? Data(contentsOf: file) else {
                continue
            }
            append("--\(boundary)\r\n")
            append("Content-Disposition: form-data; name=\"files\"; filename=\"\(file.lastPathComponent)\"\r\n")
            append("Content-Type: application/octet-stream\r\n\r\n")
            body.append(data)
            append("\r\n")
        }
        append("--\(boundary)\r\n")
        append("Content-Disposition: form-data; name=\"permanent\"\r\n\r\n")
        append(permanent)
        append("\r\n--\(boundary)--\r\n")
        guard let url = URL(string: "https://transfer.tfworks.cn/api/upload") else {
            finish(ok: false)
            return
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        let config = URLSessionConfiguration.default
        session = URLSession(configuration: config, delegate: self, delegateQueue: OperationQueue.main)
        let task = session.uploadTask(with: request, from: body)
        task.resume()
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didSendBodyData bytesSent: Int64, totalBytesSent: Int64, totalBytesExpectedToSend: Int64) {
        let pct = totalBytesExpectedToSend > 0 ? Double(totalBytesSent) / Double(totalBytesExpectedToSend) * 100 : 0
        DispatchQueue.main.async {
            self.progress.doubleValue = pct
            self.label.stringValue = String(format: "已上传 %.0f%%", pct)
        }
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        responseData.append(data)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        var ok = false
        if error == nil, let obj = try? JSONSerialization.jsonObject(with: responseData) as? [String: Any] {
            ok = (obj["ok"] as? Bool) ?? false
        }
        finish(ok: ok)
    }

    func finish(ok: Bool) {
        DispatchQueue.main.async {
            self.progress.doubleValue = ok ? 100 : 0
            self.label.stringValue = ok ? "上传完成" : "上传失败"
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                NSApp.terminate(nil)
            }
        }
    }
}

let token = String(data: FileHandle.standardInput.readDataToEndOfFile(), encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
let args = CommandLine.arguments
guard args.count >= 3 else {
    exit(2)
}
let permanent = args[1] == "1" ? "1" : "0"
let files = args.dropFirst(2).map { URL(fileURLWithPath: $0) }.filter { FileManager.default.fileExists(atPath: $0.path) }
guard !token.isEmpty, !files.isEmpty else {
    exit(2)
}
let uploader = Uploader(token: token, permanent: permanent, files: files)
uploader.start()

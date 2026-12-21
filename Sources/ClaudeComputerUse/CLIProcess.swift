import Darwin
import Foundation

/// One short-lived process per operation. No shell, inherited API credentials, or payload in argv.
enum CLIProcess {
    static func run(_ executable: URL, arguments: [String], input: Data) async throws -> Data {
        try Task.checkCancellation()
        let files = FileManager.default
        let directory = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try files.createDirectory(
            at: directory, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { try? files.removeItem(at: directory) }
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        process.currentDirectoryURL = directory
        process.environment = [
            // Claude Code needs the local account name to locate its existing macOS sign-in.
            "USER": NSUserName(),
            "HOME": files.homeDirectoryForCurrentUser.path,
            "TMPDIR": directory.path, "PATH": "/usr/bin:/bin:/usr/local/bin:/opt/homebrew/bin",
            "LANG": "en_US.UTF-8", "DISABLE_AUTOUPDATER": "1",
            "CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC": "1",
        ]
        let stdin = Pipe()
        let stdout = Pipe()
        process.standardInput = stdin
        process.standardOutput = stdout
        process.standardError = FileHandle.nullDevice
        let writer = stdin.fileHandleForWriting
        let reader = stdout.fileHandleForReading
        let sink = writer.fileDescriptor
        let source = reader.fileDescriptor
        guard fcntl(sink, F_SETNOSIGPIPE, 1) == 0,
            fcntl(sink, F_SETFL, O_NONBLOCK) == 0, fcntl(source, F_SETFL, O_NONBLOCK) == 0
        else { throw Failure.cli }
        do { try process.run() } catch { throw Failure.cli }
        defer {
            try? writer.close()
            try? reader.close()
            if process.isRunning { process.terminate() }
        }

        // Drain while writing so a full pipe in either direction cannot block Stop.
        var sent = 0
        var closed = false
        var ended = false
        var output = Data()
        var buffer = [UInt8](repeating: 0, count: 65_536)
        let deadline = ContinuousClock.now.advanced(by: .seconds(60))
        while true {
            try Task.checkCancellation()
            guard ContinuousClock.now < deadline else { throw Failure.cli }
            var progressed = false
            if sent < input.count {
                let count = input.withUnsafeBytes { raw in
                    Darwin.write(sink, raw.baseAddress!.advanced(by: sent), min(65_536, input.count - sent))
                }
                if count > 0 {
                    sent += count
                    progressed = true
                } else if count < 0 && errno != EAGAIN && errno != EINTR {
                    throw Failure.cli
                }
            } else if !closed {
                try writer.close()
                closed = true
            }
            if !ended {
                let count = Darwin.read(source, &buffer, buffer.count)
                if count > 0 {
                    guard output.count + count <= 1_000_000 else { throw Failure.limit }
                    output.append(contentsOf: buffer.prefix(count))
                    progressed = true
                } else if count == 0 {
                    ended = true
                } else if errno != EAGAIN && errno != EINTR {
                    throw Failure.cli
                }
            }
            if ended && !process.isRunning {
                guard process.terminationStatus == 0, sent == input.count else { throw Failure.cli }
                return output
            }
            if !progressed { try await Task.sleep(for: .milliseconds(10)) }
        }
    }
}

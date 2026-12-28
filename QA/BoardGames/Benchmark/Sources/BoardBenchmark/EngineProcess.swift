import Darwin
import Foundation

/// Only the optional QA command starts a process. Its pipes carry standard protocol text.
final class EngineProcess {
    private let process = Process()
    private let input = Pipe()
    private let output = Pipe()
    private var buffer = Data()
    private let exitCommand: String
    private let timeoutMs: Int32

    init(_ binary: URL, arguments: [String] = [], exitCommand: String = "quit", timeoutMs: Int32 = 30_000) throws {
        self.exitCommand = exitCommand
        self.timeoutMs = timeoutMs
        process.executableURL = binary
        process.arguments = arguments
        process.standardInput = input
        process.standardOutput = output
        let fd = input.fileHandleForWriting.fileDescriptor
        guard fcntl(fd, F_SETNOSIGPIPE, 1) == 0, fcntl(fd, F_SETFL, O_NONBLOCK) == 0 else {
            throw Failure("Cannot configure engine input pipe")
        }
        try process.run()
    }

    private var deadline: UInt64 { DispatchTime.now().uptimeNanoseconds + UInt64(timeoutMs) * 1_000_000 }

    private func wait(_ fd: Int32, for event: Int32, until end: UInt64) throws {
        var descriptor = pollfd(fd: fd, events: Int16(event), revents: 0)
        let now = DispatchTime.now().uptimeNanoseconds
        guard now < end, poll(&descriptor, 1, Int32((end - now) / 1_000_000)) > 0 else {
            throw Failure("Engine protocol timed out")
        }
        guard descriptor.revents & Int16(event) != 0 else { throw Failure("Engine pipe closed") }
    }

    func send(_ command: String) throws {
        let end = deadline
        let fd = input.fileHandleForWriting.fileDescriptor
        try Data((command + "\n").utf8).withUnsafeBytes { data in
            var index = 0
            while index < data.count {
                try wait(fd, for: POLLOUT, until: end)
                let count = Darwin.write(fd, data.baseAddress! + index, data.count - index)
                if count < 0 && errno == EAGAIN { continue }
                guard count > 0 else { throw Failure("Engine input closed") }
                index += count
            }
        }
    }

    func read(until complete: (String) -> Bool) throws -> [String] {
        let fd = output.fileHandleForReading.fileDescriptor
        let end = deadline
        var lines: [String] = []
        var total = 0
        while lines.count < 4096, total < 1_048_576 {
            if let i = buffer.firstIndex(of: 10) {
                let line = String(decoding: buffer[..<i], as: UTF8.self).trimmingCharacters(in: .newlines)
                buffer.removeSubrange(...i)
                if ["ERROR", "No such option", "Unknown command", "UNKNOWN", "info string ERROR",
                    "MESSAGE Unknown", "MESSAGE Load config"].contains(where: line.hasPrefix) {
                    throw Failure(line)
                }
                lines.append(line)
                if complete(line) { return lines }
            } else {
                try wait(fd, for: POLLIN, until: end)
                var bytes = [UInt8](repeating: 0, count: 8192)
                let count = Darwin.read(fd, &bytes, bytes.count)
                guard count > 0 else { throw Failure("Engine output closed") }
                buffer.append(contentsOf: bytes.prefix(count))
                total += count
            }
        }
        throw Failure("Oversized engine response")
    }

    func stop() {
        guard process.isRunning else { return }
        try? send(exitCommand)
        for _ in 0..<100 {
            if !process.isRunning { return }
            usleep(10_000)
        }
        if process.isRunning { kill(process.processIdentifier, SIGKILL) }
        process.waitUntilExit()
    }

    func finish() throws {
        guard process.isRunning else { throw Failure("Engine exited early") }
        stop()
        guard process.terminationStatus == 0 else { throw Failure("Abnormal engine exit") }
    }

    deinit { stop() }
}

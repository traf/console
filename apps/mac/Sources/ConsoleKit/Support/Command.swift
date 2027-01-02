import Foundation

/// Runs a system command and returns its standard output, so utilities never build `Process` by hand.
public enum Command {
    /// Standard output, or nil when the command fails or takes longer than `limit`, which ends it so a hung
    /// command never holds up what's waiting on it. `environment` is added to Console's own.
    @discardableResult
    public static func run(
        _ path: String, _ arguments: [String], environment: [String: String] = [:], limit: Duration = .seconds(30)
    ) -> Data? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        if !environment.isEmpty {
            process.environment = ProcessInfo.processInfo.environment.merging(environment) { $1 }
        }
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return nil }
        end(process, after: limit)
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return process.terminationStatus == 0 ? data : nil
    }

    /// Starts a tool that answers over its own input and output, a line of JSON each way, says `lines`, and gives back
    /// what `answer` makes of the first line it knows. Then the tool is ended. Nil when it quits first or takes longer
    /// than `limit`. `folders` are where it may find what it runs on.
    public static func ask<Answer>(
        _ path: String, _ arguments: [String], lines: [String], folders: [String], environment: [String: String] = [:],
        limit: Duration = .seconds(30), answer: (Data) -> Answer?
    ) -> Answer? {
        let process = Process(), input = Pipe(), output = Pipe()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        process.environment = ProcessInfo.processInfo.environment
            .merging(["PATH": (folders + ["/usr/bin", "/bin", "/usr/sbin", "/sbin"]).joined(separator: ":")]) { $1 }
            .merging(environment) { $1 }
        // Not in one of the user's projects, so it reads none.
        process.currentDirectoryURL = URL(fileURLWithPath: "/")
        process.qualityOfService = .utility
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        // Writing to a tool that already quit would otherwise end Console too.
        _ = fcntl(input.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
        do { try process.run() } catch { return nil }
        end(process, after: limit)
        defer {
            try? input.fileHandleForWriting.close()
            if process.isRunning { process.terminate() }
        }
        let message = Data(lines.map { $0 + "\n" }.joined().utf8)
        do { try input.fileHandleForWriting.write(contentsOf: message) } catch { return nil }
        var rest = Data()
        while case let more = output.fileHandleForReading.availableData, !more.isEmpty {
            rest += more
            while let end = rest.firstIndex(of: UInt8(ascii: "\n")) {
                if let found = answer(Data(rest[..<end])) { return found }
                rest = Data(rest[rest.index(after: end)...])
            }
        }
        return nil
    }

    private static func end(_ process: Process, after limit: Duration) {
        let seconds = Double(limit.components.seconds) + Double(limit.components.attoseconds) / 1e18
        DispatchQueue.global().asyncAfter(deadline: .now() + seconds) { [process] in
            if process.isRunning { process.terminate() }
        }
    }
}

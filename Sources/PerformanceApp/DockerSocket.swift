import Foundation
import Darwin
import PerformanceAppCore

/// A GET over a unix socket, for the Docker engine API.
///
/// `URLSession` cannot talk to a unix socket, and the `docker` command may not
/// be installed, so this speaks HTTP/1.1 directly: one request per connection,
/// `Connection: close`, with the reply decoded by `DockerHTTP` in Core. It only
/// ever sends GET, so it can read the engine but never change it.
///
/// It blocks, so call it off the main thread. Every read and write has a 2
/// second timeout.
enum DockerSocket {
    static func get(_ path: String, socket socketPath: String, timeout: Int = 2) -> DockerHTTPResponse? {
        let fd = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { return nil }
        defer { close(fd) }

        var tv = timeval(tv_sec: timeout, tv_usec: 0)
        let tvSize = socklen_t(MemoryLayout<timeval>.size)
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, tvSize)
        setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &tv, tvSize)
        var noSigPipe: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &noSigPipe, socklen_t(MemoryLayout<Int32>.size))

        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        let bytes = Array(socketPath.utf8)
        // sun_path is a fixed 104-byte array; a longer path cannot be addressed.
        guard bytes.count < MemoryLayout.size(ofValue: address.sun_path) else { return nil }
        withUnsafeMutableBytes(of: &address.sun_path) { raw in
            for (i, byte) in bytes.enumerated() { raw[i] = byte }
            raw[bytes.count] = 0
        }
        let connected = withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        guard connected == 0 else { return nil }

        let request = Array("GET \(path) HTTP/1.1\r\nHost: docker\r\nUser-Agent: PerformanceMonitor\r\nAccept: application/json\r\nConnection: close\r\n\r\n".utf8)
        var sent = 0
        while sent < request.count {
            let n = request[sent...].withUnsafeBytes { send(fd, $0.baseAddress, $0.count, 0) }
            guard n > 0 else { return nil }
            sent += n
        }

        var reply = Data()
        var buffer = [UInt8](repeating: 0, count: 64 * 1024)
        let limit = 4 * 1024 * 1024
        while reply.count < limit {
            let n = recv(fd, &buffer, buffer.count, 0)
            if n <= 0 { break }      // closed by the engine, or timed out
            reply.append(buffer, count: n)
        }
        return DockerHTTP.parse(reply)
    }
}

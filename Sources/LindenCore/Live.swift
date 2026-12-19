import Darwin
import Foundation

public struct LiveRequest: Codable, Sendable {
  public enum Action: String, Codable, Sendable { case read, apply, undo, redo }
  public let action: Action
  public let revision: UUID?
  public let patch: Data?

  public init(_ action: Action, revision: UUID? = nil, patch: Data? = nil) {
    self.action = action
    self.revision = revision
    self.patch = patch
  }
}

public struct LiveState: Codable, Sendable {
  public let revision: UUID
  public let map: MindMap
  public let selected: UUID
  public let canUndoLive: Bool
  public let canRedoLive: Bool

  public init(revision: UUID, map: MindMap, selected: UUID, canUndoLive: Bool, canRedoLive: Bool) {
    self.revision = revision
    self.map = map
    self.selected = selected
    self.canUndoLive = canUndoLive
    self.canRedoLive = canRedoLive
  }
}

public enum LiveError: String, Error, LocalizedError, Codable, Sendable {
  case unavailable, conflict, busy, invalidPatch, noLiveEdit, saveFailed, uncertain, tooLarge
  public var errorDescription: String? {
    switch self {
    case .unavailable: "Open Linden 0.6.0 or later in this macOS account."
    case .conflict: "The map or selection changed. Read the live state and replan."
    case .busy: "Finish editing or close the open panel in Linden first."
    case .invalidPatch: "Invalid operation batch. Nothing changed."
    case .noLiveEdit: "No matching live edit at the top of this map’s history."
    case .saveFailed: "The map could not be saved. Nothing changed."
    case .uncertain: "Connection interrupted. Check linden live read before retrying."
    case .tooLarge: "Live request or response exceeds the size limit."
    }
  }
}

// One request and reply per connection. No TCP listener, shell commands or input paths.
public enum LiveChannel {
  public static var endpoint: URL {
    URL.applicationSupportDirectory.appending(path: "Linden/live.sock")
  }

  private enum Reply: Codable {
    case success(LiveState)
    case failure(LiveError)
  }

  private static func socketFD() throws -> Int32 {
    let fd = socket(AF_UNIX, SOCK_STREAM, 0)
    guard fd >= 0 else { throw LiveError.unavailable }
    return fd
  }

  private static func address(
    _ path: String, _ block: (UnsafePointer<sockaddr>, socklen_t) -> Int32
  ) throws {
    var address = sockaddr_un()
    address.sun_family = sa_family_t(AF_UNIX)
    let bytes = path.utf8CString
    guard bytes.count <= MemoryLayout.size(ofValue: address.sun_path) else {
      throw LiveError.unavailable
    }
    withUnsafeMutableBytes(of: &address.sun_path) { buffer in
      bytes.withUnsafeBytes { buffer.copyBytes(from: $0) }
    }
    let size = socklen_t(MemoryLayout<sockaddr_un>.size)
    address.sun_len = UInt8(size)
    let result = withUnsafePointer(to: &address) {
      $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { block($0, size) }
    }
    guard result == 0 else { throw LiveError.unavailable }
  }

  private static func verify(_ fd: Int32, timeout: Int) throws {
    var uid: uid_t = 0
    var gid: gid_t = 0
    var on: Int32 = 1
    var limit = timeval(tv_sec: timeout, tv_usec: 0)
    guard getpeereid(fd, &uid, &gid) == 0, uid == geteuid(),
      setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout.size(ofValue: on))) == 0,
      setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &limit, socklen_t(MemoryLayout<timeval>.size)) == 0,
      setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &limit, socklen_t(MemoryLayout<timeval>.size)) == 0
    else { throw LiveError.unavailable }
  }

  // Covers the base64 encoding of an 8 MiB patch and a complete map.
  private static let maxFrame = 16 * 1024 * 1024

  private static func receive<T: Decodable>(_ fd: Int32) throws -> T {
    func readExactly(_ count: Int) throws -> Data {
      var data = Data(count: count)
      try data.withUnsafeMutableBytes { buffer in
        var offset = 0
        while offset < count {
          let n = recv(fd, buffer.baseAddress!.advanced(by: offset), count - offset, 0)
          if n < 0 && errno == EINTR { continue }
          guard n > 0 else { throw LiveError.uncertain }
          offset += n
        }
      }
      return data
    }
    let header = try readExactly(4)
    let count = Int(header.withUnsafeBytes { $0.loadUnaligned(as: UInt32.self).bigEndian })
    guard (1...maxFrame).contains(count) else { throw LiveError.tooLarge }
    return try JSONDecoder().decode(T.self, from: readExactly(count))
  }

  private static func transmit(_ value: some Encodable, _ fd: Int32) throws {
    let data = try JSONEncoder().encode(value)
    guard data.count <= maxFrame else { throw LiveError.tooLarge }
    let header = withUnsafeBytes(of: UInt32(data.count).bigEndian) { Data($0) }
    for part in [header, data] {
      try part.withUnsafeBytes { buffer in
        var offset = 0
        while offset < buffer.count {
          let n = send(fd, buffer.baseAddress!.advanced(by: offset), buffer.count - offset, 0)
          if n < 0 && errno == EINTR { continue }
          guard n > 0 else { throw LiveError.uncertain }
          offset += n
        }
      }
    }
  }

  public static func request(_ request: LiveRequest, at url: URL = endpoint) throws -> LiveState {
    let fd = try socketFD()
    defer { close(fd) }
    try address(url.path) { connect(fd, $0, $1) }
    try verify(fd, timeout: 15)
    try transmit(request, fd)
    let reply: Reply = try receive(fd)
    switch reply {
    case .success(let state): return state
    case .failure(let error): throw error
    }
  }

  public typealias Handler = @MainActor @Sendable (LiveRequest) throws -> LiveState

  /// Keep the returned source alive for the lifetime of the editor.
  public static func listen(at url: URL = endpoint, handle: @escaping Handler) throws
    -> DispatchSourceRead
  {
    let path = url.path
    try FileManager.default.createDirectory(
      at: url.deletingLastPathComponent(),
      withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    let lock = open(path + ".lock", O_CREAT | O_RDWR | O_NOFOLLOW | O_CLOEXEC, 0o600)
    guard lock >= 0 else { throw LiveError.unavailable }
    var listening = false
    defer { if !listening { close(lock) } }
    guard flock(lock, LOCK_EX | LOCK_NB) == 0 else { throw LiveError.unavailable }
    let fd = try socketFD()
    defer { if !listening { close(fd) } }
    var info = stat()
    if lstat(path, &info) == 0 {
      guard info.st_uid == geteuid(), info.st_mode & S_IFMT == S_IFSOCK,
        unlink(path) == 0
      else { throw LiveError.unavailable }
    }
    try address(path) { bind(fd, $0, $1) }
    guard chmod(path, 0o600) == 0, Darwin.listen(fd, 8) == 0,
      fcntl(fd, F_SETFL, O_NONBLOCK) == 0
    else { throw LiveError.unavailable }
    let queue = DispatchQueue(label: "app.woodti.linden.live", qos: .userInitiated)
    let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: queue)
    source.setCancelHandler {
      close(fd)
      unlink(path)
      close(lock)
    }
    source.setEventHandler {
      let client = accept(fd, nil, nil)
      guard client >= 0 else { return }
      defer { close(client) }
      guard fcntl(client, F_SETFL, 0) == 0 else { return }
      do {
        try verify(client, timeout: 3)
        let request: LiveRequest = try receive(client)
        let reply: Reply
        do {
          reply = .success(try DispatchQueue.main.sync { try handle(request) })
        } catch {
          reply = .failure(error as? LiveError ?? .invalidPatch)
        }
        try transmit(reply, client)
      } catch { return }
    }
    listening = true
    source.resume()
    return source
  }
}

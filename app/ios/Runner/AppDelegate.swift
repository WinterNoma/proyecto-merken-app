import CoreFoundation
import Darwin
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var isCopyingReport = false

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    guard let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "PulsysEnvironment")
    else { return }

    let channel = FlutterMethodChannel(
      name: "com.pulsys.app/environment",
      binaryMessenger: registrar.messenger()
    )
    channel.setMethodCallHandler { call, result in
      guard call.method == "getEnvironment" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard
        let directory = try? FileManager.default.url(
          for: .applicationSupportDirectory,
          in: .userDomainMask,
          appropriateFor: nil,
          create: true
        ),
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
      else {
        result(FlutterError(
          code: "storage_error",
          message: "The private application directory is unavailable.",
          details: nil
        ))
        return
      }
      result(["privateDirectory": directory.path, "appVersion": version])
    }

    let reports = FlutterMethodChannel(
      name: "com.pulsys.app/reports",
      binaryMessenger: registrar.messenger()
    )
    reports.setMethodCallHandler { [weak self] call, result in
      guard call.method == "saveExportCopy" else {
        result(FlutterMethodNotImplemented)
        return
      }
      DispatchQueue.main.async {
        guard let self = self else {
          result(Self.exportStorageError())
          return
        }
        self.saveExportCopy(arguments: call.arguments, result: result)
      }
    }
  }

  private func saveExportCopy(arguments: Any?, result: @escaping FlutterResult) {
    guard !isCopyingReport else {
      result(FlutterError(code: "busy", message: nil, details: nil))
      return
    }
    guard let receipt = LocalReportCopy.Receipt(arguments) else {
      result(Self.exportStorageError())
      return
    }

    isCopyingReport = true
    DispatchQueue.global(qos: .utility).async {
      let saved = (try? LocalReportCopy.save(receipt)) != nil
      DispatchQueue.main.async {
        self.isCopyingReport = false
        if saved {
          result("saved")
        } else {
          result(Self.exportStorageError())
        }
      }
    }
  }

  private static func exportStorageError() -> FlutterError {
    FlutterError(code: "storage_error", message: nil, details: nil)
  }
}

private enum LocalReportCopy {
  struct Receipt {
    let path: String
    let byteCount: Int64

    init?(_ arguments: Any?) {
      guard let arguments = arguments as? [String: Any],
        let path = arguments["path"] as? String,
        !path.utf8.contains(0),
        let byteCount = arguments["bytes"] as? NSNumber,
        CFGetTypeID(byteCount) == CFNumberGetTypeID(),
        ["c", "s", "i", "l", "q"].contains(String(cString: byteCount.objCType)),
        byteCount.int64Value > 0
      else { return nil }
      self.path = path
      self.byteCount = byteCount.int64Value
    }
  }

  private enum CopyError: Error { case storage }

  static func save(_ receipt: Receipt) throws {
    let files = FileManager.default
    let source = try exportSource(receipt.path, files: files)
    let reports = try reportsDirectory(files)
    let reportsDescriptor = open(reports.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW)
    guard reportsDescriptor >= 0 else { throw CopyError.storage }
    defer { close(reportsDescriptor) }
    try excludeFromBackup(reports)

    let copyId = UUID().uuidString.lowercased()
    let temporary = files.temporaryDirectory.appendingPathComponent(
      "pulsys-report-copy-\(copyId)", isDirectory: true
    )
    try files.createDirectory(at: temporary, withIntermediateDirectories: false,
                              attributes: [.posixPermissions: 0o700])
    defer { try? files.removeItem(at: temporary) }

    let staging = temporary.appendingPathComponent("report.json", isDirectory: false)
    try createProtectedFile(staging, files: files)
    try transfer(source, to: staging, byteCount: receipt.byteCount)
    let copyName = "\(source.deletingPathExtension().lastPathComponent)-\(copyId).json"
    guard renameatx_np(AT_FDCWD, staging.path, reportsDescriptor, copyName, UInt32(RENAME_EXCL)) == 0
    else { throw CopyError.storage }
  }

  private static func exportSource(_ path: String, files: FileManager) throws -> URL {
    let fileName = (path as NSString).lastPathComponent
    guard fileName.hasPrefix("pulsys-export-"), fileName.hasSuffix(".json"),
      fileName.count > "pulsys-export-.json".count
    else { throw CopyError.storage }

    let support = try files.url(
      for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: false
    )
    let exports = support.resolvingSymlinksInPath()
      .appendingPathComponent("exports", isDirectory: false)
    let source = exports.appendingPathComponent(fileName, isDirectory: false)
    let reportedPath = support.appendingPathComponent("exports", isDirectory: true)
      .appendingPathComponent(fileName, isDirectory: false).path
    guard (path == reportedPath || path == source.path), isDirectory(exports) else {
      throw CopyError.storage
    }
    return source
  }

  private static func reportsDirectory(_ files: FileManager) throws -> URL {
    let documents = try files.url(
      for: .documentDirectory, in: .userDomainMask, appropriateFor: nil, create: false
    )
    guard isDirectory(documents) else { throw CopyError.storage }
    let reports = documents.appendingPathComponent("Reports", isDirectory: false)
    guard mkdir(reports.path, 0o700) == 0 || errno == EEXIST else { throw CopyError.storage }
    return reports
  }

  private static func isDirectory(_ directory: URL) -> Bool {
    var metadata = stat()
    return lstat(directory.path, &metadata) == 0
      && metadata.st_mode & mode_t(S_IFMT) == mode_t(S_IFDIR)
  }

  private static func createProtectedFile(_ file: URL, files: FileManager) throws {
    var attributes: [FileAttributeKey: Any] = [.posixPermissions: 0o600]
#if !targetEnvironment(simulator)
    attributes[.protectionKey] = FileProtectionType.complete
#endif
    guard files.createFile(atPath: file.path, contents: nil, attributes: attributes) else {
      throw CopyError.storage
    }
    try excludeFromBackup(file)
  }

  private static func excludeFromBackup(_ file: URL) throws {
    var url = file
    var values = URLResourceValues()
    values.isExcludedFromBackup = true
    try url.setResourceValues(values)
  }

  private static func transfer(_ source: URL, to staging: URL, byteCount: Int64) throws {
    let sourceDescriptor = open(source.path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK)
    guard sourceDescriptor >= 0 else { throw CopyError.storage }
    let input = FileHandle(fileDescriptor: sourceDescriptor, closeOnDealloc: true)
    defer { try? input.close() }
    guard isCompleteExport(sourceDescriptor, byteCount: byteCount) else { throw CopyError.storage }

    let output = try FileHandle(forWritingTo: staging)
    defer { try? output.close() }
    var bytesRemaining = byteCount
    while bytesRemaining > 0 {
      let blockSize = Int(min(bytesRemaining, 64 * 1024))
      guard let block = try input.read(upToCount: blockSize), !block.isEmpty else {
        throw CopyError.storage
      }
      try output.write(contentsOf: block)
      bytesRemaining -= Int64(block.count)
    }
    guard isCompleteExport(sourceDescriptor, byteCount: byteCount) else { throw CopyError.storage }
    try output.synchronize()
  }

  private static func isCompleteExport(_ descriptor: Int32, byteCount: Int64) -> Bool {
    var metadata = stat()
    return fstat(descriptor, &metadata) == 0
      && metadata.st_mode & mode_t(S_IFMT) == mode_t(S_IFREG)
      && metadata.st_nlink == 1 && metadata.st_size == byteCount
  }
}

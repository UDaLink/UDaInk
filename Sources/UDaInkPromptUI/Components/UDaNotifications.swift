import Foundation

public extension Notification.Name {
    static let udaNewProjectRequested = Notification.Name("UDaNewProjectRequested")
    static let udaOpenProjectRequested = Notification.Name("UDaOpenProjectRequested")
    static let udaSaveRequested = Notification.Name("UDaSaveRequested")
    static let udaBackupRequested = Notification.Name("UDaBackupRequested")
    static let udaRestoreRequested = Notification.Name("UDaRestoreRequested")
    static let udaExportRequested = Notification.Name("UDaExportRequested")
}

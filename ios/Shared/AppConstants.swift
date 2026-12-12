import CoreGraphics
import Foundation

enum AppConstants {
    static let appGroupID = "group.com.pnrynote.app"
    static let keychainAccessGroupSuffix = "com.pnrynote.shared"
    static let notesPageSize = 20
    static let searchBatchSize = 100
    static let maxImagesPerNote = 4
    static let maxImageDimension: CGFloat = 1024
    static let maxImageRawBytes = 130_000
    static let jpegCompressionQuality: CGFloat = 0.75
}

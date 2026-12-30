// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import LinkPresentation
import SwiftUI

/// A button that opens the system share sheet.
///
/// Not `ShareLink`: that prepares its item in the background as soon as it is drawn, and on
/// iOS 17 two of those at once crash the app inside CoreTransferable. Opening Settings was
/// enough. Here nothing is prepared before the button is pressed.
struct ShareButton<Label: View>: View {
    private let item: () -> NSItemProvider?
    private let header: () -> LPLinkMetadata?
    private let message: String?
    private let label: Label

    /// Shares the app's link. The sheet shows the app's icon and name with it.
    init(app link: URL, message: String, @ViewBuilder label: () -> Label) {
        item = { NSItemProvider(object: link as NSURL) }
        header = {
            let header = LPLinkMetadata()
            header.title = "Glass Table"
            header.originalURL = link
            header.url = link
            header.iconProvider = Self.appIcon.map { NSItemProvider(object: $0) }
            return header
        }
        self.message = message
        self.label = label()
    }

    /// Shares a picture. The sheet shows it small beside its title.
    init(picture: UIImage, title: String, message: String, @ViewBuilder label: () -> Label) {
        item = { NSItemProvider(object: picture) }
        header = {
            let header = LPLinkMetadata()
            header.title = title
            header.iconProvider = NSItemProvider(object: picture)
            header.imageProvider = NSItemProvider(object: picture)
            return header
        }
        self.message = message
        self.label = label()
    }

    /// Shares a file. The sheet shows its name and size by itself.
    init(file: URL, @ViewBuilder label: () -> Label) {
        item = { NSItemProvider(contentsOf: file) }
        header = { nil }
        message = nil
        self.label = label()
    }

    var body: some View {
        Button(action: share) { label }
    }

    private func share() {
        guard let item = item(), let page = Self.pageInFront else { return }
        let shared = UIActivityItemsConfiguration(itemProviders: [item])
        shared.metadataProvider = { [message] key in key == .messageBody ? message : nil }
        // Given with the item, not with the whole share: there, iOS 17 leaves out the picture.
        let header = header()
        shared.perItemMetadataProvider = { _, key in key == .linkPresentationMetadata ? header : nil }
        let sheet = UIActivityViewController(activityItemsConfiguration: shared)
        // On a Mac the iPhone app shows the sheet as a popover, which needs a place to stand.
        sheet.popoverPresentationController?.sourceView = page.view
        page.present(sheet, animated: true)
    }

    /// The icon on the Home Screen. Info.plist knows the name that opens it.
    static var appIcon: UIImage? {
        let icons = Bundle.main.object(forInfoDictionaryKey: "CFBundleIcons") as? [String: Any]
        let primary = icons?["CFBundlePrimaryIcon"] as? [String: Any]
        return (primary?["CFBundleIconFiles"] as? [String])?.last.flatMap { UIImage(named: $0) }
    }

    /// Nil while a share sheet is up, so a double tap opens one.
    private static var pageInFront: UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        var page = scenes.first { $0.activationState == .foregroundActive }?.keyWindow?.rootViewController
        while let cover = page?.presentedViewController { page = cover }
        return page is UIActivityViewController ? nil : page
    }
}

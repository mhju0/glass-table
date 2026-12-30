// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import LinkPresentation
import SwiftUI

/// A button that opens the system share sheet.
///
/// Not `ShareLink`: that prepares its item in the background as soon as it is drawn, and on
/// iOS 17 two of those at once crash the app inside CoreTransferable. Opening Settings was
/// enough. Here nothing is prepared before the button is pressed.
struct ShareButton<Label: View>: View {
    /// What the sheet gets, made when the button is pressed.
    let items: () -> [Any]
    private let label: Label

    /// Shares the app's link. The sheet shows the app's icon and name with it.
    init(app link: URL, message: String, @ViewBuilder label: () -> Label) {
        items = { [SharedItem(link: link), message] }
        self.label = label()
    }

    /// Shares a picture. The sheet shows it small beside its title.
    init(picture: UIImage, title: String, message: String, @ViewBuilder label: () -> Label) {
        items = { [SharedItem(picture: picture, title: title), message] }
        self.label = label()
    }

    /// Shares a file. The sheet shows its name and size by itself.
    init(file: URL, @ViewBuilder label: () -> Label) {
        items = { [file] }
        self.label = label()
    }

    var body: some View {
        Button(action: share) { label }
    }

    private func share() {
        guard let page = Self.pageInFront else { return }
        let sheet = UIActivityViewController(activityItems: items(), applicationActivities: nil)
        // On a Mac the iPhone app shows the sheet as a popover, which needs a place to stand.
        sheet.popoverPresentationController?.sourceView = page.view
        page.present(sheet, animated: true)
    }

    /// Nil while a share sheet is up, so a double tap opens one.
    private static var pageInFront: UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        var page = scenes.first { $0.activationState == .foregroundActive }?.keyWindow?.rootViewController
        while let cover = page?.presentedViewController { page = cover }
        return page is UIActivityViewController ? nil : page
    }
}

/// A link or a picture, with the title and small picture the share sheet shows for it.
///
/// The receiver gets the link or picture itself. Handed over in an item provider, a link reached
/// Reminders on iOS 17 as a temporary path, and on iOS 26 a picture opened neither Reminders nor
/// Files.
final class SharedItem: NSObject, UIActivityItemSource {
    private let item: Any
    private let header = LPLinkMetadata()

    init(link: URL) {
        item = link
        super.init()
        header.title = "Glass Table"
        header.originalURL = link
        header.url = link
        header.iconProvider = Self.appIcon.map { NSItemProvider(object: $0) }
    }

    init(picture: UIImage, title: String) {
        item = picture
        super.init()
        header.title = title
        header.iconProvider = NSItemProvider(object: picture)
        header.imageProvider = NSItemProvider(object: picture)
    }

    func activityViewControllerPlaceholderItem(_ sheet: UIActivityViewController) -> Any { item }

    func activityViewController(_ sheet: UIActivityViewController,
                                itemForActivityType type: UIActivity.ActivityType?) -> Any? { item }

    func activityViewControllerLinkMetadata(_ sheet: UIActivityViewController) -> LPLinkMetadata? { header }

    /// The icon on the Home Screen. Info.plist knows the name that opens it.
    private static var appIcon: UIImage? {
        let icons = Bundle.main.object(forInfoDictionaryKey: "CFBundleIcons") as? [String: Any]
        let primary = icons?["CFBundlePrimaryIcon"] as? [String: Any]
        return (primary?["CFBundleIconFiles"] as? [String])?.last.flatMap { UIImage(named: $0) }
    }
}

// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import SwiftUI
import UIKit

/// Takes the touches that land on a page while a menu is open above it, so that they only close the menu.
private struct MenuShield: UIViewRepresentable {
    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> Mark {
        let mark = Mark()
        mark.isUserInteractionEnabled = false
        mark.coordinator = context.coordinator
        return mark
    }

    func updateUIView(_ mark: Mark, context: Context) {}

    static func dismantleUIView(_ mark: Mark, coordinator: Coordinator) { coordinator.attach(to: nil) }

    final class Mark: UIView {
        weak var coordinator: Coordinator?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            coordinator?.attach(to: window)
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        private lazy var press: UILongPressGestureRecognizer = {
            let press = UILongPressGestureRecognizer()
            press.minimumPressDuration = 0
            press.delegate = self
            return press
        }()

        func attach(to window: UIWindow?) {
            press.view?.removeGestureRecognizer(press)
            window?.addGestureRecognizer(press)
        }

        /// UIKit's own controls already know what to do with that touch: a switch ignores it, and the
        /// field of the open time picker closes the picker.
        func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            guard let view = touch.view, view.pageController?.isCovered == true else { return false }
            return !sequence(first: view, next: \.superview).contains { $0 is UIControl }
        }

        /// The window's own recognizers still close the menu, and the page may scroll along.
        func gestureRecognizer(_ recognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            other is UIPanGestureRecognizer || other.view?.pageController == nil
        }
    }
}

extension View {
    /// For the whole app: a tap beside an open menu closes it and presses nothing. On iOS 17, SwiftUI
    /// also gives that tap to the button under the finger: closing the table's menu confirmed a raise.
    func closesMenusWithoutPressing() -> some View {
        background {
            if #unavailable(iOS 18) {
                MenuShield().accessibilityHidden(true)
            }
        }
    }
}

// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import SwiftUI
import UIKit

/// A drag that takes its touch away from the button it started on, the way a scroll view does.
/// The view marks where the drag may start.
///
/// SwiftUI's `DragGesture` does not take it: the button stays pressed and acts when the finger lifts,
/// so a swipe back also gave the answer beside it. On iOS 17 that gesture also keeps the taps within
/// a fingertip of its view from the buttons of a scroll view next to it.
struct TouchTakingDrag: UIViewRepresentable {
    let axis: Axis
    var isEnabled = true
    /// The page scrolls, or its sheet moves, with the same drag.
    var movesThePage = false
    /// How far the finger went.
    var ended: (CGPoint) -> Void = { _ in }

    func makeCoordinator() -> Coordinator { Coordinator(drag: self) }

    func makeUIView(context: Context) -> Area {
        let area = Area()
        area.isUserInteractionEnabled = false
        area.coordinator = context.coordinator
        return area
    }

    func updateUIView(_ area: Area, context: Context) { context.coordinator.drag = self }

    static func dismantleUIView(_ area: Area, coordinator: Coordinator) { coordinator.detach() }

    final class Area: UIView {
        weak var coordinator: Coordinator?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            coordinator?.attach(to: self)
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var drag: TouchTakingDrag
        private weak var area: Area?
        private var start = CGPoint.zero
        private lazy var pan: UIPanGestureRecognizer = {
            let pan = UIPanGestureRecognizer(target: self, action: #selector(moved))
            pan.maximumNumberOfTouches = 1
            pan.delegate = self
            return pan
        }()

        init(drag: TouchTakingDrag) { self.drag = drag }

        /// The drag listens on the window. A view of the page would do, but while a cover opens,
        /// iOS 26 does not say yet which one belongs to the page.
        func attach(to area: Area) {
            detach()
            self.area = area
            area.window?.addGestureRecognizer(pan)
        }

        func detach() { pan.view?.removeGestureRecognizer(pan) }

        func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            guard drag.isEnabled, let area, area.bounds.contains(touch.location(in: area)),
                  let page = area.pageController, !page.isCovered,
                  touch.view?.isDescendant(of: page.view) == true else { return false }
            if recognizer.numberOfTouches == 0 { start = touch.location(in: nil) }
            return true
        }

        /// How far the finger is from where it landed. The recognizer's own translation leaves out the
        /// points it took to notice the drag, so it is still zero when a slow drag begins.
        private var way: CGPoint {
            let now = pan.location(in: nil)
            return CGPoint(x: now.x - start.x, y: now.y - start.y)
        }

        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            drag.axis == .horizontal ? abs(way.x) > abs(way.y) : abs(way.y) > abs(way.x)
        }

        func gestureRecognizer(_ recognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            drag.movesThePage && other is UIPanGestureRecognizer
        }

        @objc private func moved() {
            if pan.state == .ended { drag.ended(way) }
        }
    }
}

extension UIResponder {
    /// The controller of the page this view lies on. A sheet or an alert above it is another page.
    var pageController: UIViewController? {
        var responder: UIResponder? = self
        while let current = responder {
            if let controller = current as? UIViewController { return controller }
            responder = current.next
        }
        return nil
    }
}

extension UIViewController {
    /// A menu or another page lies open above this one.
    var isCovered: Bool { presentedViewController.map { !$0.isBeingDismissed } ?? false }
}

extension View {
    /// Goes back on a swipe from the left edge, as a pushed page does.
    func swipesBack(when allowed: Bool = true, _ action: @escaping () -> Void) -> some View {
        background(alignment: .leading) {
            TouchTakingDrag(axis: .horizontal, isEnabled: allowed) {
                if $0.x > 80, abs($0.y) < 60 { action() }
            }
            .frame(width: 24)
            .accessibilityHidden(true)
        }
    }

    /// For the content of a sheet: a scroll presses nothing, as on every other page. From iOS 18 on,
    /// SwiftUI leaves the button under the finger pressed there, and scrolling the course opened a lesson.
    func scrollsWithoutPressing(_ axis: Axis = .vertical) -> some View {
        background {
            if #available(iOS 18, *) {
                TouchTakingDrag(axis: axis, movesThePage: true).accessibilityHidden(true)
            }
        }
    }
}

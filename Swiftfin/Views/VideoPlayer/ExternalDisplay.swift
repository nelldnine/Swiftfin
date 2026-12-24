//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import SwiftUI
import UIKit

extension VideoPlayer {

    /// Presents the video on a connected display while the playback controls stay on this device.
    ///
    /// The system connects the scene while the registering view controller is presented and
    /// a display is available. Earlier iOS versions keep mirroring this device.
    @MainActor
    final class ExternalDisplay {

        private let content: () -> AnyView
        private let onConnectionChange: (Bool) -> Void
        private var registration: AnyObject?

        init(
            content: @escaping () -> AnyView,
            onConnectionChange: @escaping (Bool) -> Void
        ) {
            self.content = content
            self.onConnectionChange = onConnectionChange
        }

        @available(iOS 27, *)
        func register(on viewController: UIViewController) {
            guard registration == nil else { return }

            let configuration = UISceneConfiguration()
            configuration.delegateClass = ExternalDisplaySceneDelegate.self

            registration = viewController.registerSceneAccessory(
                .externalNonInteractive(sceneConfiguration: configuration, userInfo: self)
            )
        }

        fileprivate func connect(to windowScene: UIWindowScene) -> UIWindow {
            let controller = UIHostingController(rootView: content())
            controller.view.backgroundColor = .black

            let window = UIWindow(windowScene: windowScene)
            window.rootViewController = controller
            // Becoming key would take keyboard input away from the playback controls.
            window.isHidden = false

            onConnectionChange(true)

            return window
        }

        fileprivate func disconnect() {
            onConnectionChange(false)
        }
    }

    // MARK: - ExternalDisplayView

    /// The video as shown on the connected display.
    struct ExternalDisplayView: View {

        @Environment(ViewState.self)
        private var viewState

        let player: (VideoLayout) -> AnyView
        let videoSize: () -> CGSize

        @ContentBuilder
        var body: some View {
            GeometryReader { geometry in
                player(
                    VideoLayout(
                        videoSize: videoSize(),
                        viewportSize: geometry.size,
                        behavior: viewState.aspectFillBehavior
                    )
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .layoutContainer(size: geometry.size)
                // A display is watched from a distance, so captions follow its height.
                .environment(\.textSubtitleBaseSize, geometry.size.height / 30)
            }
            .background(.black)
            .ignoresSafeArea()
        }
    }

    // MARK: - ExternalDisplayPlaceholder

    /// Takes the place of the video on this device while it plays on the connected display.
    struct ExternalDisplayPlaceholder: View {

        @ContentBuilder
        var body: some View {
            Label(L10n.playingOnConnectedDisplay, systemImage: "tv")
                .font(.callout)
                .foregroundStyle(.white)
                // Clear the centered playback buttons.
                .padding(.bottom, 150)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(.black)
        }
    }
}

// MARK: - ExternalDisplaySceneDelegate

final class ExternalDisplaySceneDelegate: UIResponder, UIWindowSceneDelegate {

    private var externalDisplay: VideoPlayer.ExternalDisplay?

    var window: UIWindow?

    func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions
    ) {
        guard #available(iOS 27, *),
              let windowScene = scene as? UIWindowScene,
              let externalDisplay = connectionOptions.sceneAccessoryUserInfo as? VideoPlayer.ExternalDisplay
        else { return }

        self.externalDisplay = externalDisplay
        window = externalDisplay.connect(to: windowScene)

        // Locking this device would stop the video on the connected display.
        UIApplication.shared.isIdleTimerDisabled = true
    }

    func sceneDidDisconnect(_ scene: UIScene) {
        guard let externalDisplay else { return }

        window?.isHidden = true
        window?.rootViewController = nil
        window = nil

        externalDisplay.disconnect()
        self.externalDisplay = nil

        UIApplication.shared.isIdleTimerDisabled = false
    }
}

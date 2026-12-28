//
//  AnimationTweaksCatalog.swift
//  lara
//
//  UI animation speed, motion, and animation-related SpringBoard switches.
//  UIAnimationDragCoefficient / UIKit UIPreferences details are based on the
//  community TrollStore/Tapsmith notes for iOS 18–27.
//

import Foundation

enum AnimationTweaksCatalog {
    static let groups: [String] = [
        "Speed",
        "Parallel Animations",
        "Motion",
        "System Animations",
    ]

    static let tweaks: [PreferenceTweak] = [
        // MARK: Speed
        PreferenceTweak(
            group: "Speed",
            key: "UIAnimationDragCoefficient",
            domain: .uiKit,
            title: "UI animation speed",
            detail: "Controls UIKit's UIAnimationDragCoefficient. Lower values make animations faster; 1.00 is stock. Good fast values are 0.58 or 0.68.",
            companionWrites: [
                PreferenceCompanionWrite(
                    domain: .featureFlagsUIKit,
                    key: "UIPreferences",
                    value: ["Enabled": true]
                ),
            ],
            slider: PreferenceSliderSpec(
                minValue: 0.10,
                maxValue: 1.50,
                step: 0.01,
                defaultValue: 0.58,
                unit: ""
            ),
            note: "Enables UIKit/UIPreferences automatically. Reboot required."
        ),

        // MARK: Parallel Animations
        PreferenceTweak(
            group: "Parallel Animations",
            key: "SBAllowConcurrentAnimations",
            mirrors: [.springboard],
            title: "Allow concurrent SpringBoard animations",
            detail: "Lets SpringBoard run multiple animations at the same time instead of queuing them sequentially. App open/close, folder open, and icon rearrange animations can overlap."
        ),
        PreferenceTweak(
            group: "Parallel Animations",
            key: "SBParallelIconZoomAnimations",
            mirrors: [.springboard],
            title: "Parallel icon zoom animations",
            detail: "Runs app launch and close icon zoom animations in parallel with other transitions instead of waiting for each to finish."
        ),
        PreferenceTweak(
            group: "Parallel Animations",
            key: "SBConcurrentFolderAnimations",
            mirrors: [.springboard],
            title: "Concurrent folder open/close",
            detail: "Allows folder open and close animations to run concurrently with other Home Screen animations."
        ),
        PreferenceTweak(
            group: "Parallel Animations",
            key: "SBOverlappingTransitionAnimations",
            mirrors: [.springboard],
            title: "Overlapping transition animations",
            detail: "Enables overlapping app-to-app and app-to-home transition animations for a snappier feel."
        ),
        PreferenceTweak(
            group: "Parallel Animations",
            key: "CADisableAnimationCoalescing",
            domain: .coreAnimation,
            title: "Disable Core Animation coalescing",
            detail: "Prevents Core Animation from batching and serializing animations. Each animation runs independently, allowing true parallel rendering.",
            note: "May increase GPU usage. Respring required."
        ),

        // MARK: Motion
        PreferenceTweak(
            group: "Motion",
            key: "ReduceMotionEnabled",
            domain: .accessibility,
            title: "Reduce Motion",
            detail: "Uses simpler motion effects and cross-fades for system animations."
        ),

        // MARK: System Animations
        PreferenceTweak(
            group: "System Animations",
            key: "SBDisableIconFlyInAnimation",
            mirrors: [.springboard],
            title: "Skip unlock icon fly-in animation",
            detail: "Skips the animation of Home Screen icons flying in after unlocking or closing an app."
        ),
        PreferenceTweak(
            group: "System Animations",
            key: "SBDisableSnapshots",
            mirrors: [.springboard],
            title: "Disable App Switcher snapshots",
            detail: "Stops SpringBoard from capturing app preview snapshots when you leave an app."
        ),
        PreferenceTweak(
            group: "System Animations",
            key: "SBDisableParallax",
            mirrors: [.springboard],
            title: "Disable wallpaper & icon parallax",
            detail: "Turns off the tilt parallax motion effect on the Home Screen and wallpaper."
        ),
        PreferenceTweak(
            group: "System Animations",
            key: "SBDisableParallaxOnPageControl",
            mirrors: [.springboard],
            title: "Disable parallax on page dots",
            detail: "Turns off the parallax effect on the Home Screen page indicator."
        ),
        PreferenceTweak(
            group: "System Animations",
            key: "SBDisableClockIconSecondsHand",
            title: "Freeze the Clock icon second hand",
            detail: "Stops the live second hand animation on the Home Screen Clock app icon."
        ),
    ]

    static let domains: Set<PrefDomain> = Set(
        tweaks.flatMap { $0.domains + $0.companionWrites.map { $0.domain } }
    )
}

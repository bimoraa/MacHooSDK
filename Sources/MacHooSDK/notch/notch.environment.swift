import SwiftUI

/// Physical or visual display surface hosting notch activities.
public enum NotchSurfaceKind: String, CaseIterable, Sendable, Hashable, Codable {

    /// A built-in Mac display notch (for example, a MacBook Pro LCD notch).
    case hardwareNotch

    /// A top-center pill cutout surface (Dynamic Island style display).
    case dynamicIsland

    /// A floating pill rendered on displays without a physical camera cutout.
    case floating

}

/// Preferred appearance reported by the host surface.
public enum AppearanceMode: String, CaseIterable, Sendable, Hashable, Codable {

    /// Dark appearance.
    case dark

    /// Light appearance.
    case light

    /// Follow the active macOS system appearance.
    case system

}

/// Geometry describing a top-center camera cutout keepout zone in points.
///
/// Plugins and host layouts use these metrics to keep text, icons, waveforms, and controls
/// clear of a physical camera pill.
public struct CameraCutoutMetrics: Sendable, Hashable, Codable {

    /// Physical width of the camera cutout in points.
    public let width: Double

    /// Physical height of the camera cutout in points.
    public let height: Double

    /// Minimum horizontal clearance in points on each side of the camera cutout.
    public let horizontalClearance: Double

    /// Vertical inset from the top edge of the surface to the camera cutout.
    public let topInset: Double

    /// Creates camera cutout metrics in points.
    public init(
        width: Double,
        height: Double,
        horizontalClearance: Double = 6,
        topInset: Double = 0
    ) {

        self.width               = max(0, width)
        self.height              = max(0, height)
        self.horizontalClearance = max(0, horizontalClearance)
        self.topInset            = max(0, topInset)

    }

    /// No physical camera cutout is present on this display surface.
    public static let none = CameraCutoutMetrics(
        width: 0,
        height: 0,
        horizontalClearance: 0,
        topInset: 0
    )

    /// Standard pill camera cutout metrics for Dynamic Island style previews and defaults.
    public static let standardPill = CameraCutoutMetrics(
        width: 58,
        height: 31,
        horizontalClearance: 6,
        topInset: 0
    )

    /// `true` when the surface contains a non-zero camera cutout keepout zone.
    public var isPresent: Bool {

        width > 0 && height > 0

    }

    /// Total horizontal keepout width including leading and trailing clearance.
    public var keepoutWidth: Double {

        isPresent ? width + (horizontalClearance * 2) : 0

    }

    /// Minimum vertical offset from the top of the surface before full-width content may begin.
    public var minimumBelowCameraOffset: Double {

        isPresent ? topInset + height : 0

    }

}

/// Declares how a notch activity cooperates with a top-center camera cutout keepout zone.
public enum CameraCutoutLayout: String, CaseIterable, Sendable, Hashable, Codable {

    /// Let the host pick flanking or below-camera placement based on surface kind and tier.
    case automatic

    /// Split compact or header content into leading and trailing regions flanking the cutout.
    case flankCamera

    /// Keep leading and trailing ornaments centered while starting full-width text below the cutout.
    case belowCamera

}

/// Immutable snapshot of host display surface and accessibility settings passed to plugins.
public struct HostEnvironmentInfo: Sendable, Hashable, Codable {

    /// Active notch or island surface kind.
    public let surfaceKind: NotchSurfaceKind

    /// Camera cutout keepout geometry for the active surface.
    public let cameraCutout: CameraCutoutMetrics

    /// Whether the user has enabled macOS Reduce Motion.
    public let prefersReducedMotion: Bool

    /// Host appearance mode.
    public let appearance: AppearanceMode

    /// Creates a host environment snapshot.
    public init(
        surfaceKind: NotchSurfaceKind = .hardwareNotch,
        cameraCutout: CameraCutoutMetrics = .none,
        prefersReducedMotion: Bool = false,
        appearance: AppearanceMode = .dark
    ) {

        self.surfaceKind          = surfaceKind
        self.cameraCutout         = cameraCutout
        self.prefersReducedMotion = prefersReducedMotion
        self.appearance           = appearance

    }

    /// Default environment suitable for previews and unit tests.
    public static let `default` = HostEnvironmentInfo()

}

public extension EnvironmentValues {

    /// Current `MacHooSDK` host surface environment injected into plugin SwiftUI views.
    @Entry var macHooEnvironment: HostEnvironmentInfo = .default

}

import Foundation

/// Coarse device temperature, mirrored from the system's thermal state.
public enum ThermalLevel: String, Codable, Sendable {
    case nominal
    case fair
    case serious
    case critical
}

/// Snapshot of the baby unit, sent to the parent unit several times a second.
public struct MonitorStatus: Codable, Sendable, Equatable {
    /// Sound level in the room, from 0 (silence) to 1 (full scale).
    public var soundLevel: Double
    public var isNoiseActive: Bool
    /// Battery charge from 0 to 1, or nil when the system does not report it.
    public var batteryLevel: Double?
    public var isCharging: Bool
    public var thermal: ThermalLevel
    public var roomName: String
    public var sensitivity: Sensitivity
    public var isVideoEnabled: Bool
    public var isNightLightOn: Bool
    public var isLullabyPlaying: Bool
    /// When the white noise will stop by itself, or nil when it is off.
    public var whiteNoiseEndsAt: Date?
    /// The baby unit can recognise crying on this device. When false, `isCrying` says nothing.
    public var isCryDetectionActive: Bool
    public var isCrying: Bool

    public init(
        soundLevel: Double = 0,
        isNoiseActive: Bool = false,
        batteryLevel: Double? = nil,
        isCharging: Bool = false,
        thermal: ThermalLevel = .nominal,
        roomName: String = "",
        sensitivity: Sensitivity = .medium,
        isVideoEnabled: Bool = true,
        isNightLightOn: Bool = false,
        isLullabyPlaying: Bool = false,
        whiteNoiseEndsAt: Date? = nil,
        isCryDetectionActive: Bool = false,
        isCrying: Bool = false
    ) {
        self.soundLevel = soundLevel
        self.isNoiseActive = isNoiseActive
        self.batteryLevel = batteryLevel
        self.isCharging = isCharging
        self.thermal = thermal
        self.roomName = roomName
        self.sensitivity = sensitivity
        self.isVideoEnabled = isVideoEnabled
        self.isNightLightOn = isNightLightOn
        self.isLullabyPlaying = isLullabyPlaying
        self.whiteNoiseEndsAt = whiteNoiseEndsAt
        self.isCryDetectionActive = isCryDetectionActive
        self.isCrying = isCrying
    }

    /// A field that is missing, or that holds a value this build does not know, takes its
    /// default. The two units are updated separately: a status from a newer or an older
    /// build must still be read, or the parent unit loses every control.
    public init(from decoder: any Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        func value<Value: Decodable>(_ key: CodingKeys, or fallback: Value) -> Value {
            (try? fields.decodeIfPresent(Value.self, forKey: key)) ?? fallback
        }
        let defaults = MonitorStatus()
        soundLevel = value(.soundLevel, or: defaults.soundLevel)
        isNoiseActive = value(.isNoiseActive, or: defaults.isNoiseActive)
        batteryLevel = value(.batteryLevel, or: defaults.batteryLevel)
        isCharging = value(.isCharging, or: defaults.isCharging)
        thermal = value(.thermal, or: defaults.thermal)
        roomName = value(.roomName, or: defaults.roomName)
        sensitivity = value(.sensitivity, or: defaults.sensitivity)
        isVideoEnabled = value(.isVideoEnabled, or: defaults.isVideoEnabled)
        isNightLightOn = value(.isNightLightOn, or: defaults.isNightLightOn)
        isLullabyPlaying = value(.isLullabyPlaying, or: defaults.isLullabyPlaying)
        whiteNoiseEndsAt = value(.whiteNoiseEndsAt, or: defaults.whiteNoiseEndsAt)
        isCryDetectionActive = value(.isCryDetectionActive, or: defaults.isCryDetectionActive)
        isCrying = value(.isCrying, or: defaults.isCrying)
    }
}

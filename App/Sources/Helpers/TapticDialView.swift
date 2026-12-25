import BLEHIDOpenCore
import CoreHaptics
import SwiftUI

/// Pure-BLE CoreHaptics mechanical ratchet rotary dial for `BT 外设` (Open Edition).
///
/// Emits standard BLE HID scroll, consumer volume/brightness, and OS-aware shortcut chords
/// (`⌘` on macOS/iPadOS, `Ctrl` on Windows/Android) with zero companion or extra permission dependencies.
struct TapticDialView: View {
    let deviceType: HostDeviceType

    @EnvironmentObject private var controller: HIDDeviceController

    @AppStorage("settings.tapticDial.mode") private var modeRaw: Int = Int(TapticDialMode.scroll.rawValue)
    @State private var accumulator = DialDetentAccumulator(stepDegrees: TapticDialMode.scroll.defaultStepDegrees)
    @State private var visualRotationDegrees: Double = 0
    @State private var isDragging = false
    @State private var hapticEngine: CHHapticEngine?

    private var activeMode: TapticDialMode {
        TapticDialMode(rawValue: UInt8(clamping: modeRaw)) ?? .scroll
    }

    private var primaryModifier: KeyboardModifiers {
        switch deviceType {
        case .macOS, .iPadOS:
            return .leftGUI
        case .windows, .androidTablet, .androidTV:
            return .leftControl
        }
    }

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let ringSize = max(64, side - 12)
            let centerSize = max(36, ringSize * 0.48)

            ZStack {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color(uiColor: .secondarySystemGroupedBackground))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(
                                isDragging ? Color.accentColor.opacity(0.65) : Color.primary.opacity(0.08),
                                lineWidth: isDragging ? 1.5 : 1
                            )
                    )

                ZStack {
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [
                                    Color(uiColor: .tertiarySystemGroupedBackground),
                                    Color(uiColor: .systemFill).opacity(0.65)
                                ],
                                center: .center,
                                startRadius: centerSize * 0.35,
                                endRadius: ringSize * 0.52
                            )
                        )
                        .frame(width: ringSize, height: ringSize)

                    ForEach(0..<24, id: \.self) { idx in
                        Capsule()
                            .fill(idx % 6 == 0 ? Color.accentColor : Color.secondary.opacity(0.45))
                            .frame(width: idx % 6 == 0 ? 2.5 : 1.5, height: idx % 6 == 0 ? 8 : 5)
                            .offset(y: -(ringSize * 0.5 - 7))
                            .rotationEffect(.degrees(Double(idx) * 15.0))
                    }
                    .rotationEffect(.degrees(visualRotationDegrees))

                    Circle()
                        .fill(isDragging ? Color.accentColor : Color.accentColor.opacity(0.8))
                        .frame(width: 8, height: 8)
                        .offset(y: -(ringSize * 0.37))
                        .rotationEffect(.degrees(visualRotationDegrees))
                }
                .frame(width: ringSize, height: ringSize)
                .allowsHitTesting(false)

                Color.clear
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 2)
                            .onChanged { value in
                                let center = CGPoint(x: geo.size.width * 0.5, y: geo.size.height * 0.5)
                                let dx = value.location.x - center.x
                                let dy = value.location.y - center.y
                                guard hypot(dx, dy) > 8 else { return }
                                let angle = atan2(dy, dx)

                                if !isDragging {
                                    isDragging = true
                                    accumulator.stepDegrees = activeMode.defaultStepDegrees
                                    accumulator.begin(atAngleRadians: angle)
                                    return
                                }

                                let (steps, fractional) = accumulator.update(angleRadians: angle)
                                visualRotationDegrees += Double(fractional) * accumulator.stepDegrees
                                if steps != 0 {
                                    playRatchetClick(strong: abs(steps) > 1)
                                    dispatchBLEHID(steps: steps)
                                }
                            }
                            .onEnded { _ in
                                isDragging = false
                                accumulator.end()
                            }
                    )

                Button {
                    let next = activeMode.nextMode()
                    modeRaw = Int(next.rawValue)
                    accumulator.stepDegrees = next.defaultStepDegrees
                    HapticFeedback.medium()
                } label: {
                    VStack(spacing: 1) {
                        Image(systemName: activeMode.systemImage)
                            .font(.system(size: max(11, centerSize * 0.28), weight: .semibold))
                            .foregroundStyle(Color.accentColor)
                        Text(activeMode.shortLabel)
                            .font(.system(size: max(9, centerSize * 0.20), weight: .bold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                    }
                    .frame(width: centerSize, height: centerSize)
                    .background(
                        Circle()
                            .fill(Color(uiColor: .systemBackground))
                            .shadow(color: .black.opacity(0.12), radius: 3, y: 1)
                    )
                }
                .buttonStyle(.plain)
                .contextMenu {
                    ForEach(TapticDialMode.allCases) { mode in
                        Button {
                            modeRaw = Int(mode.rawValue)
                            accumulator.stepDegrees = mode.defaultStepDegrees
                            HapticFeedback.medium()
                        } label: {
                            Label(mode.title, systemImage: mode.systemImage)
                        }
                    }
                }
            }
        }
        .onAppear {
            prepareHaptics()
            accumulator.stepDegrees = activeMode.defaultStepDegrees
        }
    }

    private func dispatchBLEHID(steps: Int16) {
        guard steps != 0 else { return }
        let count = min(6, abs(Int(steps)))
        let positive = steps > 0
        switch activeMode {
        case .scroll:
            let delta = Int8(clamping: positive ? -count : count)
            controller.scrollWheel(delta: delta)
        case .volume:
            for _ in 0..<count {
                controller.tapConsumer(positive ? .volumeUp : .volumeDown)
            }
        case .brightness:
            for _ in 0..<count {
                controller.tapConsumer(positive ? .brightnessUp : .brightnessDown)
            }
        case .zoom:
            for _ in 0..<count {
                controller.pressShortcut(positive ? .equal : .minus, modifiers: primaryModifier)
            }
        case .timeline:
            for _ in 0..<count {
                controller.pressShortcut(positive ? .rightArrow : .leftArrow, modifiers: [])
            }
        case .tabSwitch:
            for _ in 0..<count {
                controller.pressShortcut(.tab, modifiers: positive ? .leftControl : [.leftControl, .leftShift])
            }
        case .undoRedo:
            for _ in 0..<count {
                if positive {
                    if deviceType == .windows || deviceType == .androidTablet || deviceType == .androidTV {
                        controller.pressShortcut(.y, modifiers: .leftControl)
                    } else {
                        controller.pressShortcut(.z, modifiers: [primaryModifier, .leftShift])
                    }
                } else {
                    controller.pressShortcut(.z, modifiers: primaryModifier)
                }
            }
        }
    }

    private func prepareHaptics() {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return }
        do {
            let engine = try CHHapticEngine()
            engine.isAutoShutdownEnabled = true
            try engine.start()
            hapticEngine = engine
        } catch {
            hapticEngine = nil
        }
    }

    private func playRatchetClick(strong: Bool) {
        if let engine = hapticEngine {
            let intensity = CHHapticEventParameter(parameterID: .hapticIntensity, value: strong ? 0.65 : 0.45)
            let sharpness = CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.88)
            let event = CHHapticEvent(eventType: .hapticTransient, parameters: [intensity, sharpness], relativeTime: 0)
            do {
                try engine.start()
                let pattern = try CHHapticPattern(events: [event], parameters: [])
                let player = try engine.makePlayer(with: pattern)
                try player.start(atTime: CHHapticTimeImmediate)
                return
            } catch {}
        }
        HapticFeedback.selection()
    }
}

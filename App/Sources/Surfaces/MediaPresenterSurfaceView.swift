import BLEHIDOpenCore
import SwiftUI

/// Dual-purpose Media Remote + Presentation Clicker surface (Layer 0).
struct MediaPresenterSurfaceView: View {
    @EnvironmentObject private var controller: HIDDeviceController
    @AppStorage(AppSettingsKey.shortcutPlatform) private var shortcutPlatformRaw = AppSettingsDefault.shortcutPlatform

    private var platform: HostDeviceType {
        controller.resolvedDeviceType(fallbackRaw: shortcutPlatformRaw)
    }

    var body: some View {
        GeometryReader { geo in
            let isLandscape = geo.size.width > geo.size.height
            ScrollView {
                if isLandscape {
                    HStack(alignment: .top, spacing: 14) {
                        mediaSection
                            .frame(maxWidth: .infinity)
                        presenterSection
                            .frame(maxWidth: .infinity)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                } else {
                    VStack(spacing: 16) {
                        mediaSection
                        presenterSection
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                }
            }
        }
    }

    // MARK: - Media Controls (HID Consumer Control Report ID 5)

    private var mediaSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("影音与音量遥控", systemImage: "music.note.tv")
                .font(.headline)
                .frame(minHeight: 38, alignment: .leading)
                .padding(.trailing, 52)

            // Primary playback cluster
            HStack(spacing: 10) {
                mediaTile("上一曲", icon: "backward.fill", height: 74) {
                    controller.tapConsumer(.scanPreviousTrack)
                }
                mediaTile("播放 / 暂停", icon: "playpause.fill", prominent: true, height: 74) {
                    controller.tapConsumer(.playPause)
                }
                mediaTile("下一曲", icon: "forward.fill", height: 74) {
                    controller.tapConsumer(.scanNextTrack)
                }
            }

            // Volume cluster
            HStack(spacing: 10) {
                mediaTile("音量 -", icon: "speaker.wave.1.fill", height: 64) {
                    controller.tapConsumer(.volumeDown)
                }
                mediaTile("静音", icon: "speaker.slash.fill", height: 64) {
                    controller.tapConsumer(.mute)
                }
                mediaTile("音量 +", icon: "speaker.wave.3.fill", height: 64) {
                    controller.tapConsumer(.volumeUp)
                }
            }

            // Brightness & navigation cluster
            HStack(spacing: 10) {
                mediaTile("亮度 -", icon: "sun.min.fill", height: 54) {
                    controller.tapConsumer(.brightnessDown)
                }
                mediaTile("亮度 +", icon: "sun.max.fill", height: 54) {
                    controller.tapConsumer(.brightnessUp)
                }
                mediaTile("返回", icon: "chevron.backward.circle.fill", height: 54) {
                    controller.tapConsumer(.acBack)
                }
                mediaTile("主页", icon: "house.fill", height: 54) {
                    controller.tapConsumer(.acHome)
                }
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color(uiColor: .secondarySystemBackground))
        )
    }

    // MARK: - Presentation Clicker (PPT / Keynote / Google Slides)

    private var presenterSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("PPT / Keynote 演讲翻页器", systemImage: "rectangle.on.rectangle.angled")
                .font(.headline)
                .frame(minHeight: 38, alignment: .leading)
                .padding(.trailing, 54)

            // Huge blind-operable Previous / Next slide buttons
            HStack(spacing: 12) {
                Button {
                    HapticFeedback.light()
                    controller.pressKey(.leftArrow)
                } label: {
                    VStack(spacing: 8) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 28, weight: .bold))
                        Text("上一页")
                            .font(.subheadline.weight(.semibold))
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 120)
                    .background(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(Color(uiColor: .tertiarySystemBackground))
                    )
                }
                .buttonStyle(.plain)

                Button {
                    HapticFeedback.medium()
                    controller.pressKey(.rightArrow)
                } label: {
                    VStack(spacing: 8) {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 30, weight: .bold))
                        Text("下一页")
                            .font(.headline)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 120)
                    .background(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(Color.orange)
                    )
                    .foregroundStyle(.white)
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 10) {
                mediaTile("开始放映", icon: "play.rectangle.fill", height: 54) {
                    if platform == .macOS {
                        controller.pressShortcut(.p, modifiers: [.leftGUI, .leftAlt])
                    } else {
                        controller.pressKey(.f5)
                    }
                }
                mediaTile("黑屏 (B)", icon: "moon.fill", height: 54) {
                    controller.pressKey(.b)
                }
                mediaTile("退出 (Esc)", icon: "xmark.rectangle.fill", height: 54) {
                    controller.pressKey(.escape)
                }
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color(uiColor: .secondarySystemBackground))
        )
    }

    private func mediaTile(
        _ title: String,
        icon: String,
        prominent: Bool = false,
        height: CGFloat,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            HapticFeedback.light()
            action()
        } label: {
            VStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: prominent ? 24 : 18, weight: .semibold))
                Text(title)
                    .font(.caption2.weight(.semibold))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(prominent ? Color.accentColor : Color(uiColor: .tertiarySystemBackground))
            )
            .foregroundStyle(prominent ? .white : .primary)
        }
        .buttonStyle(.plain)
    }
}

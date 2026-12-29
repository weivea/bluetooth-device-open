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
                mediaTile(AppL10n.tr("上一曲"), icon: "backward.fill", height: 74, action: .consumer(.scanPreviousTrack))
                mediaTile(AppL10n.tr("播放 / 暂停"), icon: "playpause.fill", prominent: true, height: 74, action: .consumer(.playPause))
                mediaTile(AppL10n.tr("下一曲"), icon: "forward.fill", height: 74, action: .consumer(.scanNextTrack))
            }

            // Volume cluster
            HStack(spacing: 10) {
                mediaTile(AppL10n.tr("音量 -"), icon: "speaker.wave.1.fill", height: 64, action: .consumer(.volumeDown))
                mediaTile(AppL10n.tr("静音"), icon: "speaker.slash.fill", height: 64, action: .consumer(.mute))
                mediaTile(AppL10n.tr("音量 +"), icon: "speaker.wave.3.fill", height: 64, action: .consumer(.volumeUp))
            }

            // Brightness & navigation cluster
            HStack(spacing: 10) {
                mediaTile(AppL10n.tr("亮度 -"), icon: "sun.min.fill", height: 54, action: .consumer(.brightnessDown))
                mediaTile(AppL10n.tr("亮度 +"), icon: "sun.max.fill", height: 54, action: .consumer(.brightnessUp))
                mediaTile(AppL10n.tr("返回"), icon: "chevron.backward.circle.fill", height: 54, action: .consumer(.acBack))
                mediaTile(AppL10n.tr("主页"), icon: "house.fill", height: 54, action: .consumer(.acHome))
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

            // Huge blind-operable Previous / Next slide buttons (true KeyDown / KeyUp)
            HStack(spacing: 12) {
                HIDHoldActionTouchView(action: .key(.leftArrow), hapticStyle: .light) { isPressed in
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
                            .fill(isPressed ? Color.accentColor : Color(uiColor: .tertiarySystemBackground))
                    )
                    .foregroundStyle(isPressed ? .white : .primary)
                    .scaleEffect(isPressed ? 0.96 : 1.0)
                    .animation(.easeOut(duration: 0.08), value: isPressed)
                }
                .accessibilityLabel("上一页")

                HIDHoldActionTouchView(action: .key(.rightArrow), hapticStyle: .medium) { isPressed in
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
                            .fill(isPressed ? Color.orange.opacity(0.82) : Color.orange)
                    )
                    .foregroundStyle(.white)
                    .scaleEffect(isPressed ? 0.96 : 1.0)
                    .animation(.easeOut(duration: 0.08), value: isPressed)
                }
                .accessibilityLabel("下一页")
            }

            HStack(spacing: 10) {
                mediaTile(
                    AppL10n.tr("开始放映"),
                    icon: "play.rectangle.fill",
                    height: 54,
                    action: ModularPresenterAction.startPresentation.holdAction(for: platform)
                )
                mediaTile(AppL10n.tr("黑屏 (B)"), icon: "moon.fill", height: 54, action: .key(.b))
                mediaTile(AppL10n.tr("退出 (Esc)"), icon: "xmark.rectangle.fill", height: 54, action: .key(.escape))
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
        action: HIDHoldAction
    ) -> some View {
        HIDHoldActionTouchView(action: action, hapticStyle: .light) { isPressed in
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
                    .fill(
                        prominent
                            ? (isPressed ? Color.accentColor.opacity(0.82) : Color.accentColor)
                            : (isPressed ? Color.accentColor : Color(uiColor: .tertiarySystemBackground))
                    )
            )
            .foregroundStyle((prominent || isPressed) ? .white : .primary)
            .scaleEffect(isPressed ? 0.96 : 1.0)
            .animation(.easeOut(duration: 0.08), value: isPressed)
        }
        .accessibilityLabel(title)
    }
}

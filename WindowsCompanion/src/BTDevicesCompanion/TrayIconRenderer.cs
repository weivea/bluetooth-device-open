using System.Drawing.Drawing2D;
using System.Reflection;
using System.Runtime.InteropServices;
using BTDevicesCompanion.Core;

namespace BTDevicesCompanion;

internal static class TrayIconRenderer
{
    [DllImport("user32.dll")]
    private static extern bool DestroyIcon(IntPtr handle);

    public static Color GetStatusColor(CompanionVisualSeverity severity) => severity switch
    {
        CompanionVisualSeverity.Online => Color.FromArgb(34, 197, 94),      // Vivid emerald green
        CompanionVisualSeverity.Listening => Color.FromArgb(37, 132, 255),  // Clean Bluetooth blue
        CompanionVisualSeverity.Reviving => Color.FromArgb(245, 158, 11),   // Amber orange
        CompanionVisualSeverity.Warning => Color.FromArgb(249, 115, 22),    // Warning orange-red
        CompanionVisualSeverity.Error => Color.FromArgb(239, 68, 68),       // Alert crimson
        _ => Color.FromArgb(148, 163, 184)                                  // Neutral slate gray
    };

    public static Icon CreateStatusIcon(CompanionVisualSeverity severity)
    {
        int size = Math.Max(32, Math.Min(64, SystemInformation.SmallIconSize.Width * 2));
        using var bitmap = new Bitmap(size, size);
        using var graphics = Graphics.FromImage(bitmap);
        graphics.SmoothingMode = SmoothingMode.AntiAlias;
        graphics.PixelOffsetMode = PixelOffsetMode.HighQuality;
        graphics.Clear(Color.Transparent);

        float s = size;
        float pad = s * 0.05f;
        float box = s - pad * 2f;
        float radius = s * 0.26f;

        Color badgeTop = severity switch
        {
            CompanionVisualSeverity.Online => Color.FromArgb(22, 68, 128),
            CompanionVisualSeverity.Listening => Color.FromArgb(24, 78, 154),
            CompanionVisualSeverity.Reviving => Color.FromArgb(52, 65, 92),
            CompanionVisualSeverity.Warning => Color.FromArgb(90, 48, 20),
            CompanionVisualSeverity.Error => Color.FromArgb(105, 26, 36),
            _ => Color.FromArgb(54, 62, 74)
        };
        Color badgeBottom = severity switch
        {
            CompanionVisualSeverity.Online => Color.FromArgb(16, 46, 86),
            CompanionVisualSeverity.Listening => Color.FromArgb(18, 52, 108),
            CompanionVisualSeverity.Reviving => Color.FromArgb(34, 42, 60),
            CompanionVisualSeverity.Warning => Color.FromArgb(62, 30, 14),
            CompanionVisualSeverity.Error => Color.FromArgb(72, 18, 26),
            _ => Color.FromArgb(36, 42, 50)
        };

        using (var bgPath = CreateRoundedRect(pad, pad, box, box, radius))
        using (var bgBrush = new LinearGradientBrush(
            new RectangleF(pad, pad, box, box), badgeTop, badgeBottom, LinearGradientMode.Vertical))
        using (var borderPen = new Pen(Color.FromArgb(95, 255, 255, 255), Math.Max(1f, s * 0.03f)))
        {
            graphics.FillPath(bgBrush, bgPath);
            graphics.DrawPath(borderPen, bgPath);
        }

        // Crisp Bluetooth rune shifted slightly left/up to leave clean room for the status dot
        float cx = s * 0.45f;
        float cy = s * 0.48f;
        float halfH = s * 0.28f;
        float wingW = s * 0.17f;
        float penW = Math.Max(1.8f, s * 0.075f);

        using (var btPen = new Pen(Color.FromArgb(245, 250, 255), penW)
        {
            StartCap = LineCap.Round,
            EndCap = LineCap.Round,
            LineJoin = LineJoin.Round
        })
        {
            var points = new PointF[]
            {
                new(cx - wingW * 0.85f, cy - halfH * 0.42f),
                new(cx + wingW,         cy + halfH * 0.42f),
                new(cx,                 cy + halfH),
                new(cx,                 cy - halfH),
                new(cx + wingW,         cy - halfH * 0.42f),
                new(cx - wingW * 0.85f, cy + halfH * 0.42f)
            };
            graphics.DrawLines(btPen, points);
        }

        // Status indicator dot at bottom-right with dark halo cutout
        float dotDiameter = s * 0.34f;
        float haloPad = Math.Max(1.5f, s * 0.055f);
        float dotX = s - dotDiameter - pad * 0.6f;
        float dotY = s - dotDiameter - pad * 0.6f;

        using (var haloBrush = new SolidBrush(Color.FromArgb(235, 18, 24, 34)))
            graphics.FillEllipse(haloBrush, dotX - haloPad, dotY - haloPad, dotDiameter + haloPad * 2f, dotDiameter + haloPad * 2f);

        using (var dotBrush = new SolidBrush(GetStatusColor(severity)))
            graphics.FillEllipse(dotBrush, dotX, dotY, dotDiameter, dotDiameter);

        IntPtr handle = bitmap.GetHicon();
        try { return (Icon)Icon.FromHandle(handle).Clone(); }
        finally { DestroyIcon(handle); }
    }

    public static Icon? TryLoadAppIcon()
    {
        try
        {
            var assembly = Assembly.GetExecutingAssembly();
            string? resourceName = assembly.GetManifestResourceNames()
                .FirstOrDefault(n => n.EndsWith("AppIcon.ico", StringComparison.OrdinalIgnoreCase));
            if (resourceName is not null)
            {
                using var stream = assembly.GetManifestResourceStream(resourceName);
                if (stream is not null)
                    return new Icon(stream);
            }
        }
        catch { }

        try
        {
            string exePath = AppPathsAndStartup.ResolveExecutablePath();
            if (File.Exists(exePath))
                return Icon.ExtractAssociatedIcon(exePath);
        }
        catch { }

        return null;
    }

    private static GraphicsPath CreateRoundedRect(float x, float y, float width, float height, float radius)
    {
        var path = new GraphicsPath();
        float d = radius * 2f;
        path.AddArc(x, y, d, d, 180, 90);
        path.AddArc(x + width - d, y, d, d, 270, 90);
        path.AddArc(x + width - d, y + height - d, d, d, 0, 90);
        path.AddArc(x, y + height - d, d, d, 90, 90);
        path.CloseFigure();
        return path;
    }
}

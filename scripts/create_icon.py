"""產生本專案 012.tw 午夜液態玻璃風格向量廣播圖示與三平台 App Icon（需要 Pillow）。"""
from pathlib import Path
import json
import math
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
SIZE = 2048
HALF = SIZE // 2


def lerp(a, b, t):
    return a + (b - a) * t


def build_midnight_backdrop(size=SIZE):
    """生成深海午夜漸層底圖（#04060D → #080D1A）與青／紫柔和環境光暈，不透明 RGB。"""
    low = 256
    base = Image.new("RGB", (low, low))
    pixels = base.load()
    for y in range(low):
        ny = y / (low - 1)
        for x in range(low):
            nx = x / (low - 1)
            # 主背景垂直微漸層
            r = lerp(6, 12, ny * 0.7 + nx * 0.3)
            g = lerp(10, 20, ny * 0.7 + nx * 0.3)
            b = lerp(22, 42, ny * 0.7 + nx * 0.3)

            # 右上青色光暈 (#22D3EE)
            d_cyan = math.hypot((nx - 0.82) * 1.05, (ny - 0.14) * 1.15)
            w_cyan = max(0.0, 1.0 - d_cyan / 0.85) ** 2.2 * 0.34
            r = lerp(r, 34, w_cyan)
            g = lerp(g, 211, w_cyan)
            b = lerp(b, 238, w_cyan)

            # 左下紫羅蘭光暈 (#A78BFA)
            d_violet = math.hypot((nx - 0.16) * 1.05, (ny - 0.84) * 1.10)
            w_violet = max(0.0, 1.0 - d_violet / 0.88) ** 2.2 * 0.30
            r = lerp(r, 167, w_violet)
            g = lerp(g, 139, w_violet)
            b = lerp(b, 250, w_violet)

            pixels[x, y] = (int(round(r)), int(round(g)), int(round(b)))

    return base.resize((size, size), Image.Resampling.BICUBIC)


def build_brand_gradient(size=SIZE):
    """生成青→淡紫品牌漸層（#67E8F9 → #22D3EE → #A78BFA）。"""
    low = 256
    grad = Image.new("RGBA", (low, low))
    pixels = grad.load()
    for y in range(low):
        ny = y / (low - 1)
        for x in range(low):
            nx = x / (low - 1)
            t = min(1.0, max(0.0, nx * 0.55 + ny * 0.45))
            if t < 0.45:
                k = t / 0.45
                r = lerp(103, 34, k)
                g = lerp(232, 211, k)
                b = lerp(249, 238, k)
            else:
                k = (t - 0.45) / 0.55
                r = lerp(34, 167, k)
                g = lerp(211, 139, k)
                b = lerp(238, 250, k)
            pixels[x, y] = (int(round(r)), int(round(g)), int(round(b)), 255)
    return grad.resize((size, size), Image.Resampling.BICUBIC)


def draw_waves_layer(size=SIZE):
    """繪製青紫漸層廣播電波弧線（含圓頭端點與柔和內玻璃框）。"""
    scale = size / 1024.0
    mask = Image.new("L", (size, size), 0)
    draw = ImageDraw.Draw(mask)

    for radius in (188, 314):
        width = int(round(46 * scale))
        r_px = int(round(radius * scale))
        bounds = (HALF - r_px, HALF - r_px, HALF + r_px, HALF + r_px)
        draw.arc(bounds, -48, 48, fill=255, width=width)
        draw.arc(bounds, 132, 228, fill=255, width=width)
        # 加上圓滑端點（Pillow arc 預設平頭，用圓角收口更精緻）
        cap_r = width / 2.0
        mid_r = r_px - width / 2.0
        for deg in (-48, 48, 132, 228):
            rad = math.radians(deg)
            cx = HALF + math.cos(rad) * mid_r
            cy = HALF + math.sin(rad) * mid_r
            draw.ellipse((cx - cap_r, cy - cap_r, cx + cap_r, cy + cap_r), fill=255)

    gradient = build_brand_gradient(size)
    waves = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    waves.paste(gradient, (0, 0), mask)
    return waves


def draw_center_layer(size=SIZE):
    """繪製居中玻璃亮核與青色發光圓心。"""
    scale = size / 1024.0
    layer = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    draw = ImageDraw.Draw(layer)

    # 柔和青色外暈環
    outer_r = int(round(108 * scale))
    draw.ellipse(
        (HALF - outer_r, HALF - outer_r, HALF + outer_r, HALF + outer_r),
        fill=(34, 211, 238, 52),
    )

    # 居中高對比亮白微青實心核心
    core_r = int(round(76 * scale))
    draw.ellipse(
        (HALF - core_r, HALF - core_r, HALF + core_r, HALF + core_r),
        fill=(238, 244, 255, 255),
    )

    # 中心精緻播放三角（呼應直播儀表板，非紅底白標）
    tri_offset_x = int(round(7 * scale))
    tri_half_h = int(round(30 * scale))
    tri_left = HALF - int(round(18 * scale)) + tri_offset_x
    tri_right = HALF + int(round(32 * scale)) + tri_offset_x
    draw.polygon(
        [
            (tri_left, HALF - tri_half_h),
            (tri_left, HALF + tri_half_h),
            (tri_right, HALF),
        ],
        fill=(8, 13, 26, 255),
    )
    return layer


def draw_subtle_glass_ring(size=SIZE):
    """在底圖上加一層極淡的液態玻璃內描邊，增加桌面與 iOS 圓角層次。"""
    scale = size / 1024.0
    overlay = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    draw = ImageDraw.Draw(overlay)
    inset = int(round(68 * scale))
    radius = int(round(186 * scale))
    draw.rounded_rectangle(
        (inset, inset, size - inset, size - inset),
        radius=radius,
        fill=(148, 163, 184, 14),
        outline=(103, 232, 249, 64),
        width=int(round(6 * scale)),
    )
    return overlay


def main():
    folder = ROOT / "NewsLiveApp/Resources/Assets.xcassets/AppIcon.appiconset"
    folder.mkdir(parents=True, exist_ok=True)

    backdrop = build_midnight_backdrop(SIZE)
    glass_ring = draw_subtle_glass_ring(SIZE)
    waves = draw_waves_layer(SIZE)
    center = draw_center_layer(SIZE)

    composed = backdrop.convert("RGBA")
    composed = Image.alpha_composite(composed, glass_ring)
    composed = Image.alpha_composite(composed, waves)
    composed = Image.alpha_composite(composed, center)
    opaque_rgb = composed.convert("RGB")

    # iOS 1024×1024 不透明 RGB PNG
    opaque_rgb.resize((1024, 1024), Image.Resampling.LANCZOS).save(folder / "AppIcon.png")
    (folder / "Contents.json").write_text(
        json.dumps(
            {
                "images": [{"filename": "AppIcon.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"}],
                "info": {"author": "xcode", "version": 1},
            },
            indent=2,
        ),
        encoding="utf-8",
    )
    (folder.parent / "Contents.json").write_text('{"info":{"author":"xcode","version":1}}\n', encoding="utf-8")

    # 同步更新 docs/app-icon.svg
    (ROOT / "docs/app-icon.svg").write_text(
        '''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024">
  <defs>
    <linearGradient id="bg" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0%" stop-color="#04060d"/>
      <stop offset="55%" stop-color="#080d1a"/>
      <stop offset="100%" stop-color="#0a1328"/>
    </linearGradient>
    <radialGradient id="glowCyan" cx="82%" cy="14%" r="72%">
      <stop offset="0%" stop-color="#22d3ee" stop-opacity="0.34"/>
      <stop offset="100%" stop-color="#22d3ee" stop-opacity="0"/>
    </radialGradient>
    <radialGradient id="glowViolet" cx="16%" cy="84%" r="72%">
      <stop offset="0%" stop-color="#a78bfa" stop-opacity="0.30"/>
      <stop offset="100%" stop-color="#a78bfa" stop-opacity="0"/>
    </radialGradient>
    <linearGradient id="brand" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0%" stop-color="#67e8f9"/>
      <stop offset="45%" stop-color="#22d3ee"/>
      <stop offset="100%" stop-color="#a78bfa"/>
    </linearGradient>
  </defs>
  <rect width="1024" height="1024" fill="url(#bg)"/>
  <rect width="1024" height="1024" fill="url(#glowCyan)"/>
  <rect width="1024" height="1024" fill="url(#glowViolet)"/>
  <rect x="68" y="68" width="888" height="888" rx="186" fill="#94a3b8" fill-opacity="0.06" stroke="#67e8f9" stroke-opacity="0.25" stroke-width="6"/>
  <g fill="none" stroke="url(#brand)" stroke-width="46" stroke-linecap="round">
    <path d="M638 372 A188 188 0 0 1 638 652 M386 652 A188 188 0 0 1 386 372"/>
    <path d="M722 279 A314 314 0 0 1 722 745 M302 745 A314 314 0 0 1 302 279"/>
  </g>
  <circle cx="512" cy="512" r="108" fill="#22d3ee" fill-opacity="0.20"/>
  <circle cx="512" cy="512" r="76" fill="#eef4ff"/>
  <polygon points="501,482 501,542 551,512" fill="#080d1a"/>
</svg>
''',
        encoding="utf-8",
    )
    print("已產生不透明 1024×1024 午夜液態玻璃 App Icon。")

    # macOS 標準尺寸
    assets = folder.parent
    mac = assets / "AppIconMac.appiconset"
    mac.mkdir(exist_ok=True)
    entries = []
    for points in (16, 32, 128, 256, 512):
        for density in (1, 2):
            name = f"icon-{points}@{density}x.png"
            opaque_rgb.resize((points * density, points * density), Image.Resampling.LANCZOS).save(mac / name)
            entries.append({"filename": name, "idiom": "mac", "size": f"{points}x{points}", "scale": f"{density}x"})
    (mac / "Contents.json").write_text(
        json.dumps({"images": entries, "info": {"author": "xcode", "version": 1}}, indent=2),
        encoding="utf8",
    )

    # visionOS 三層立體圖標（Back = 午夜光暈底、Middle = 青紫電波、Front = 居中亮核）
    stack = assets / "AppIconVision.solidimagestack"
    stack.mkdir(exist_ok=True)
    names = ["Front", "Middle", "Back"]
    (stack / "Contents.json").write_text(
        json.dumps(
            {"info": {"author": "xcode", "version": 1}, "layers": [{"filename": name + ".solidimagestacklayer"} for name in names]},
            indent=2,
        ),
        encoding="utf8",
    )
    vision_back = Image.alpha_composite(backdrop.convert("RGBA"), glass_ring).convert("RGB")
    layer_images = {"Back": vision_back, "Middle": waves, "Front": center}
    for name in names:
        layer = stack / (name + ".solidimagestacklayer")
        content = layer / "Content.imageset"
        content.mkdir(parents=True, exist_ok=True)
        (layer / "Contents.json").write_text('{"info":{"author":"xcode","version":1}}\n', encoding="utf8")
        layer_images[name].resize((1024, 1024), Image.Resampling.LANCZOS).save(content / "layer.png")
        (content / "Contents.json").write_text(
            json.dumps(
                {"images": [{"filename": "layer.png", "idiom": "vision", "scale": "2x"}], "info": {"author": "xcode", "version": 1}},
                indent=2,
            ),
            encoding="utf8",
        )
    print("已生成 macOS 全尺寸圖標與 visionOS 三層圖標。")


if __name__ == "__main__":
    main()

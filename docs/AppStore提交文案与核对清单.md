# YouTubeNewsLive App Store 提交文案与核对清单

本文件汇总 `YouTubeNewsLive`（Bundle ID: `com.luolihao.newslive`，Apple App ID: `6830361548`）提交 App Store 审核所需的全部三语文案、自动化脚本填写项以及仍需在 App Store Connect 网页端确认的少量人工项（**已设置排除中国大陆 `CHN`，无需中国大陆 ICP/合规备案文件**）。

---

## 1. 在线隐私政策与支持页面

已整合进 Cloudflare Worker（[cloudflare-worker/src/index.js](../cloudflare-worker/src/index.js)），仓库内亦保留 Markdown 备份（[PRIVACY_POLICY.md](./PRIVACY_POLICY.md) / [SUPPORT.md](./SUPPORT.md)）：
- **隐私政策 URL (`PRIVACY_POLICY_URL`)**: `https://youtube-news-live-feed.luolihao1234.workers.dev/privacy`
- **技术支持 URL (`SUPPORT_URL`)**: `https://youtube-news-live-feed.luolihao1234.workers.dev/support`
- **联系邮箱**: `luolihao1234@gmail.com`

---

## 2. 三语商店资料文案（已写入 `scripts/appstore.py`）

### English (`en-US`)
- **App Name**: `YouTubeNewsLive`
- **Subtitle** (26 chars ≤ 30): `Live World News & Channels`
- **Keywords** (64 bytes ≤ 100): `news,live,tv,broadcast,world,channels,headlines,favorites,stream`
- **Promotional Text** (135 chars ≤ 170):
  `Watch live news streams right at the top, switch channels in a tap, add your own YouTube channels, and follow breaking world coverage.`
- **Description**:
  > Follow live world news on {device} with YouTubeNewsLive. Designed around an always-ready inline player and clean channel guide, you can start watching immediately and switch between live broadcasts with a single tap.
  >
  > Key Features:
  > • Instant Inline Player: Watch the pinned live stream at the top while browsing channels below, with full-screen and landscape playback support.
  > • Live Channel Status: Check which international news channels are currently streaming live or recently active.
  > • Custom Channels & Favorites: Pin your most-watched channels to Favorites, or add any YouTube news channel by @handle, URL, or channel ID.
  > • Built for Comfort: Switch between English, Simplified Chinese, and Traditional Chinese interfaces, and set a sleep timer before bed.
  >
  > Playback Notice:
  > All videos play through the official YouTube embedded player. Stream availability depends on the broadcaster, your region, and YouTube. An internet connection is required. Some broadcasts may require signing in with your Google/YouTube account inside the player. YouTubeNewsLive is an independent app and is not affiliated with or endorsed by YouTube or any news broadcaster. All video content and trademarks belong to their respective owners.

### 简体中文 (`zh-Hans`)
- **应用名称**: `YouTubeNewsLive`
- **副标题** (11 字 ≤ 30): `全球新闻直播与频道导航`
- **关键词** (68 bytes ≤ 100): `新闻,直播,电视,全球,频道,头条,收藏,财经,国际资讯`
- **宣传文本**:
  `打开即看置顶直播播放器，点按切换全球新闻频道，支持自定义频道、我的收藏、定时关闭与横屏全屏播放。`
- **描述**:
  > 使用 YouTubeNewsLive，在 {device} 上随时关注全球新闻直播。应用采用顶部置顶播放器与下方频道列表的电视导视体验，打开即可观看，点按即可秒切不同直播视角。
  >
  > 核心功能：
  > • 置顶即时播放：边浏览频道列表边观看当前直播，支持横屏全屏与原生播放器控制。
  > • 直播状态导视：清晰展示主流国际与华语新闻频道的实时开播状态与近期节目。
  > • 自定义频道与收藏：一键收藏常看频道，并支持通过 @handle、频道链接或频道 ID 添加更多新闻频道。
  > • 贴心阅读与观看体验：内置简体中文、繁体中文与英文界面切换，支持睡眠定时关闭。
  >
  > 播放说明：
  > 所有视频均通过 YouTube 官方嵌入式播放器播放。直播是否可观看取决于频道方设置、所在地区网络条件及 YouTube 服务，需要互联网连接。部分直播内容可能需要在播放器内登录 Google/YouTube 账号后观看。YouTubeNewsLive 为独立应用，与 YouTube 及各新闻机构不存在隶属或官方背书关系。视频内容与商标归各自权利人所有。

### 繁體中文 (`zh-Hant`)
- **應用名稱**: `YouTubeNewsLive`
- **副標題** (11 字 ≤ 30): `全球新聞直播與頻道導覽`
- **關鍵詞** (68 bytes ≤ 100): `新聞,直播,電視,全球,頻道,頭條,收藏,財經,國際資訊`
- **宣傳文字**:
  `打開即看置頂直播播放器，點按切換全球新聞頻道，支援自訂頻道、我的收藏、定時關閉與橫向全螢幕播放。`
- **描述**: 与简体中文对应的完整繁体中文版本（已在 `scripts/appstore.py` 配置）。

---

## 3. 由自动化脚本 (`scripts/store_setup.py`) 配置的项目

- **分类 (Categories)**: 主分类 `NEWS`（新闻），副分类 `REFERENCE`（参考）
- **版权 (Copyright)**: `© 2026 YouTubeNewsLive`
- **发行地区 (Availability / Territories)**: 通过 App Store Connect v2 API **禁用 `CHN`（中国大陆）**，其余国家/地区保持可用
- **年龄分级 (Age Rating)**: 全部敏感项置 `NONE` / `false`
- **审核备注 (App Review Notes)**: 英文说明应用为免费新闻直播导视、内嵌官方 YouTube 播放器、Cloudflare Worker 状态缓存、可选 Google 登录、无内购与横屏支持；保留既有联系人信息并默认联系邮箱为 `luolihao1234@gmail.com`
- **构建版本关联**: 自动将对应平台最新且未过期的 `VALID` 构建绑定到 `1.0` 商店草稿

---

## 4. App Store Connect 网页端最终人工核对项

1. **App 隐私（App Privacy 营养标签）**: Apple 不提供公开 API 自动填写该页，请在网页端点击 **App 隐私 -> 开始设置**：
   - 如实申报“不收集数据”或仅关联必要匿名网络请求，因为用户收藏与自定义频道均仅存于本地，无开发者账号体系。
2. **内容版权（Content Rights）**: 确认“是否包含、显示或访问第三方内容”并说明仅通过 YouTube 官方嵌入播放器展示公开频道内容。
3. **审核联系人姓名与电话**: 如页面上 `First Name`、`Last Name` 或 `Phone Number` 仍为空，请补齐真实联系信息（脚本不会伪造电话号码）。
4. **价格与销售范围复核**: 如首次发布尚未设置基础价格（免费 Free / 0 美元），请在 **Pricing and Availability（定价与销售范围）** 中确认价格为 **免费 ($0.00)**，并复核中国大陆已取消勾选。
5. **macOS / visionOS 构建（若顺带一起发布）**: 若你希望 iPhone 先上架，可仅对 **iOS 1.0** 点击 **提交审核（Add for Review）**；若 macOS / visionOS 也一起提交，需先各运行一次 `ios-testflight.yml`（`operation=release` 或对应平台上传构建）。

# YouTubeNewsLive Cloudflare Worker

為 iOS / macOS / visionOS 提供共用的 YouTube 直播狀態快取服務，避免把 `YOUTUBE_API_KEY` 打包進用戶端，並大幅節省 Google Cloud 配額。

## 配額省流機制（為什麼不需要每 5 分鐘重查）

1. **Tier 1 — 在播複檢（每 15 分鐘，僅 1 unit）**：只用 1 次 `videos.list` 批次檢查全部已知直播是否仍在播並更新觀看人數。
2. **Tier 2 — 離線補掃（單頻道 60 分鐘冷卻，100 units/頻道）**：只對「當前無直播或剛下播」的頻道執行 `search.list`，全頻道定期補掃每 6 小時一次。
3. **Tier 3 — 台標同步（每 24 小時，僅 1 unit）**：批次更新全部頻道圖示與官方名稱。

## 部署方式

### 方式 A：Cloudflare 控制台手動貼上
1. 在 Cloudflare 建立 Worker（`從"Hello World"開始!`），貼入 `src/index.js` 與 `src/channels.js`（或合併為單一腳本）。
2. 進入 **Settings → Variables and Secrets**，新增 Secret `YOUTUBE_API_KEY`。
3. 複製 Worker 的 `https://*.workers.dev` 網址，填寫到 GitHub Repository Variable `FEED_BASE_URL` 或本機 `Config/Local.xcconfig`。

### 方式 B：Wrangler CLI 部署
```sh
cd cloudflare-worker
npx wrangler deploy
npx wrangler secret put YOUTUBE_API_KEY
```

> Google Cloud 控制台中的服務端 Key 請勿勾選「iOS App 限制」，僅保留「API 限制 → YouTube Data API v3」即可。

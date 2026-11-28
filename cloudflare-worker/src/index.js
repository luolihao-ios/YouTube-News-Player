import { CURATED_CHANNELS } from './channels.js';

const YOUTUBE_API_BASE = 'https://www.googleapis.com/youtube/v3';
const KV_STATE_KEY = 'feed:state:v1';
const EDGE_CACHE_URL = 'https://newslive-internal.cache/v1/feed-state.json';

const LIVE_CHECK_TTL_MS = 15 * 60 * 1000;        // Tier 1: videos.list（全部已知直播合為 1 次、僅耗 1 unit）
const OFFLINE_SEARCH_COOLDOWN_MS = 60 * 60 * 1000; // Tier 2: 無直播頻道冷卻 60 分鐘再 search.list
const FULL_RESCAN_MS = 6 * 60 * 60 * 1000;       // 全台定期補掃 6 小時（發現新開的多路備用流）
const CHANNEL_TTL_MS = 24 * 60 * 60 * 1000;      // Tier 3: 台標與頻道資訊 24 小時（1 次、僅耗 1 unit）

function jsonResponse(payload, { status = 200, cacheSeconds = 0 } = {}) {
  const headers = new Headers({
    'content-type': 'application/json; charset=utf-8',
    'access-control-allow-origin': '*',
    'access-control-allow-methods': 'GET, OPTIONS',
    'access-control-allow-headers': 'content-type, x-ios-bundle-identifier',
    'x-content-type-options': 'nosniff',
  });
  if (cacheSeconds > 0) {
    headers.set('cache-control', `public, max-age=${cacheSeconds}, stale-while-revalidate=${cacheSeconds}`);
  } else {
    headers.set('cache-control', 'no-store');
  }
  return new Response(JSON.stringify(payload), { status, headers });
}

function htmlResponse(html, { status = 200, cacheSeconds = 3600 } = {}) {
  return new Response(html, {
    status,
    headers: {
      'content-type': 'text/html; charset=utf-8',
      'cache-control': `public, max-age=${cacheSeconds}`,
      'x-content-type-options': 'nosniff',
    },
  });
}

function renderDocPage({ title, subtitle, bodyHtml }) {
  return `<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <title>${title} - YouTubeNewsLive</title>
  <style>
    :root { color-scheme: light dark; --bg: #f6f7f9; --card: #ffffff; --text: #14171a; --muted: #5c6670; --border: #e1e5ea; --accent: #c81e1e; }
    @media (prefers-color-scheme: dark) {
      :root { --bg: #0f1115; --card: #181c23; --text: #eef1f4; --muted: #9aa4b2; --border: #2a313d; --accent: #ff4d4d; }
    }
    * { box-sizing: border-box; }
    body { margin: 0; font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, "PingFang SC", "Noto Sans TC", sans-serif; background: var(--bg); color: var(--text); line-height: 1.65; }
    main { max-width: 820px; margin: 0 auto; padding: 32px 18px 56px; }
    header { margin-bottom: 24px; }
    .brand { display: inline-block; font-size: 13px; font-weight: 700; letter-spacing: .04em; text-transform: uppercase; color: var(--accent); margin-bottom: 6px; }
    h1 { margin: 0 0 8px; font-size: 28px; line-height: 1.25; }
    .subtitle { margin: 0; color: var(--muted); font-size: 15px; }
    .card { background: var(--card); border: 1px solid var(--border); border-radius: 14px; padding: 20px 22px; margin-bottom: 16px; }
    h2 { margin: 0 0 10px; font-size: 18px; }
    p, li { margin: 6px 0; font-size: 15px; }
    ul { padding-left: 20px; margin: 8px 0; }
    a { color: var(--accent); text-decoration: none; }
    a:hover { text-decoration: underline; }
    nav { margin-top: 24px; display: flex; gap: 16px; font-size: 14px; }
  </style>
</head>
<body>
  <main>
    <header>
      <div class="brand">YouTubeNewsLive</div>
      <h1>${title}</h1>
      <p class="subtitle">${subtitle}</p>
    </header>
    ${bodyHtml}
    <nav>
      <a href="/privacy">Privacy Policy / 隐私政策 / 隱私權政策</a>
      <a href="/support">Support / 技术支持 / 技術支援</a>
    </nav>
  </main>
</body>
</html>`;
}

function renderPrivacyHtml() {
  return renderDocPage({
    title: 'Privacy Policy / 隐私政策 / 隱私權政策',
    subtitle: 'Effective Date / 生效日期: 2026-11-28 · App: YouTubeNewsLive (com.luolihao.newslive)',
    bodyHtml: `
    <section class="card">
      <h2>English</h2>
      <p><strong>YouTubeNewsLive</strong> is a multi-platform live news channel guide for iOS, iPadOS, macOS, and visionOS. We respect your privacy and collect as little information as possible.</p>
      <ul>
        <li><strong>Local Preferences Only:</strong> Your favorite channels, custom channels, language preference, appearance setting, and sleep timer preferences are stored locally on your device. We do not require registration or store personal user profiles on our servers.</li>
        <li><strong>Live Channel Status Feed:</strong> The app fetches public live-broadcast status and channel metadata through our stateless Cloudflare Worker relay, which queries the YouTube Data API v3 and caches public channel snapshots without tracking individual users.</li>
        <li><strong>Embedded YouTube Player &amp; Google Sign-In:</strong> Streams are played using the official YouTube embedded player inside Apple's system web view. If you choose to sign in with Google/YouTube to satisfy YouTube playback or age checks, your authentication is handled directly with Google/YouTube inside the web view. YouTubeNewsLive never reads, collects, or stores your Google password or account credentials.</li>
        <li><strong>Third-Party Policies:</strong> Video playback and sign-in are subject to the <a href="https://policies.google.com/privacy" target="_blank" rel="noopener">Google Privacy Policy</a> and <a href="https://www.youtube.com/t/terms" target="_blank" rel="noopener">YouTube Terms of Service</a>.</li>
        <li><strong>Data Deletion &amp; Contact:</strong> You can clear local channels or web cookies inside App Settings or by deleting the app. For questions, contact <a href="mailto:luolihao1234@gmail.com">luolihao1234@gmail.com</a>.</li>
      </ul>
    </section>
    <section class="card">
      <h2>简体中文</h2>
      <p><strong>YouTubeNewsLive</strong> 是一款适用于 iOS、iPadOS、macOS 与 visionOS 的新闻直播频道导视应用。我们重视您的隐私，并遵循最小化数据原则。</p>
      <ul>
        <li><strong>仅本地保存设置：</strong>您收藏的频道、自定义频道、界面语言、外观模式与定时关闭设置仅保存在您的设备本地。我们不要求注册独立账号，也不在开发者服务器保存个人画像。</li>
        <li><strong>公开直播状态服务：</strong>应用通过无状态的 Cloudflare Worker 接口获取公开新闻频道的直播状态与频道元数据（源自 YouTube Data API v3 公开接口缓存），不会跟踪单个用户身份。</li>
        <li><strong>官方嵌入式播放器与可选登录：</strong>视频通过系统 WebView 中的 YouTube 官方嵌入式播放器播放。当部分频道需要登录 Google/YouTube 账号验证时，登录过程由您在页面中直接与 Google/YouTube 完成；本应用不会获取、读取或保存您的账号密码。</li>
        <li><strong>第三方条款：</strong>视频播放与登录受 <a href="https://policies.google.com/privacy" target="_blank" rel="noopener">Google 隐私政策</a> 及 <a href="https://www.youtube.com/t/terms" target="_blank" rel="noopener">YouTube 服务条款</a> 约束。</li>
        <li><strong>数据清理与联系我们：</strong>您可在应用设置中清理数据或卸载应用。如有隐私问题，请联系 <a href="mailto:luolihao1234@gmail.com">luolihao1234@gmail.com</a>。</li>
      </ul>
    </section>
    <section class="card">
      <h2>繁體中文</h2>
      <p><strong>YouTubeNewsLive</strong> 是一款適用於 iOS、iPadOS、macOS 與 visionOS 的新聞直播頻道導覽應用，我們致力於最小化資料存取。</p>
      <ul>
        <li><strong>僅於裝置本地儲存偏好：</strong>您收藏的頻道、自訂頻道、介面語言與定時關閉設定均儲存在您的裝置本地，我們不於自有伺服器建立個人檔案。</li>
        <li><strong>公開直播狀態查詢：</strong>應用透過 Cloudflare Worker 快取公開新聞頻道的直播狀態（來源為 YouTube Data API v3 公開資料），不追蹤個人身份。</li>
        <li><strong>官方嵌入式播放器與帳號登入：</strong>影片透過 YouTube 官方嵌入式播放器播放。若您選擇登入 Google/YouTube 帳號，認證流程僅在系統 WebView 中直接與 Google/YouTube 進行，本應用不會取得或儲存您的密碼。</li>
        <li><strong>聯絡方式：</strong>如有任何問題，請聯絡 <a href="mailto:luolihao1234@gmail.com">luolihao1234@gmail.com</a>。</li>
      </ul>
    </section>`,
  });
}

function renderSupportHtml() {
  return renderDocPage({
    title: 'Support & Help / 技术支持 / 技術支援',
    subtitle: 'Need help with YouTubeNewsLive? Find quick answers or reach the developer directly.',
    bodyHtml: `
    <section class="card">
      <h2>Quick Guide / 使用说明</h2>
      <ul>
        <li><strong>Watch Immediately / 即时观看：</strong>Open Home to watch the pinned live broadcast at the top, and tap any channel card below to switch streams immediately.</li>
        <li><strong>Landscape &amp; Fullscreen / 横屏全屏：</strong>Rotate your iPhone to landscape or tap the fullscreen button inside the player to expand video without interrupting active playback.</li>
        <li><strong>Add Custom Channels / 添加自定义频道：</strong>Go to the Channels tab and enter a YouTube <code>@handle</code>, channel URL, or <code>UC...</code> channel ID.</li>
        <li><strong>Account Sign-In / 播放器登录提示：</strong>If YouTube asks you to sign in to confirm you are not a bot or for age-restricted broadcasts, use the built-in Sign In option in Settings or before playback.</li>
      </ul>
    </section>
    <section class="card">
      <h2>Contact Support / 联系开发者</h2>
      <p>Email / 电子邮箱: <a href="mailto:luolihao1234@gmail.com">luolihao1234@gmail.com</a></p>
      <p>Please include your device model, OS version, and the channel name if reporting a playback issue. / 反馈播放问题时，建议附带设备型号、系统版本与对应频道名称。</p>
    </section>`,
  });
}

function bestThumbnail(thumbnails) {
  if (!thumbnails) return null;
  return thumbnails.maxres?.url ?? thumbnails.high?.url ?? thumbnails.medium?.url ?? thumbnails.default?.url ?? null;
}

function isValidVideoID(value) {
  return typeof value === 'string' && /^[A-Za-z0-9_-]{11}$/.test(value);
}

function isValidChannelID(value) {
  return typeof value === 'string' && /^UC[A-Za-z0-9_-]{22}$/.test(value);
}

async function callYouTube(path, params, apiKey, fetchFn) {
  if (!apiKey || apiKey.trim() === '') {
    const err = new Error('Missing YOUTUBE_API_KEY secret');
    err.status = 503;
    throw err;
  }
  const url = new URL(`${YOUTUBE_API_BASE}/${path}`);
  for (const [k, v] of Object.entries(params)) {
    if (v !== undefined && v !== null && v !== '') url.searchParams.set(k, String(v));
  }
  url.searchParams.set('key', apiKey.trim());

  const response = await fetchFn(url.toString(), { method: 'GET' });
  const text = await response.text();
  let data = null;
  try {
    data = JSON.parse(text);
  } catch {
    const err = new Error('Invalid JSON from YouTube API');
    err.status = 502;
    throw err;
  }

  if (!response.ok) {
    const reason = data?.error?.errors?.[0]?.reason;
    const err = new Error(reason === 'quotaExceeded' || reason === 'dailyLimitExceeded' || response.status === 429
      ? 'YouTube API quota exceeded'
      : `YouTube API error (${response.status})`);
    err.status = reason === 'quotaExceeded' || reason === 'dailyLimitExceeded' || response.status === 429 ? 429 : response.status;
    err.reason = reason;
    throw err;
  }
  return data;
}

async function resolveChannelsBatch(channelIDs, apiKey, fetchFn) {
  const unique = [...new Set(channelIDs.filter(isValidChannelID))];
  const resolved = {};
  for (let i = 0; i < unique.length; i += 50) {
    const batch = unique.slice(i, i + 50);
    const data = await callYouTube('channels', { id: batch.join(','), part: 'snippet' }, apiKey, fetchFn);
    for (const item of data.items ?? []) {
      resolved[item.id] = {
        id: item.id,
        title: item.snippet?.title ?? item.id,
        thumbnailURL: bestThumbnail(item.snippet?.thumbnails),
      };
    }
  }
  return resolved;
}

function mapVideos(items, channelID, nowIso) {
  return (items ?? [])
    .filter((video) => (
      video?.status?.embeddable === true
      && video?.status?.privacyStatus === 'public'
      && video?.snippet?.channelId === channelID
      && video?.snippet?.liveBroadcastContent === 'live'
      && !video?.liveStreamingDetails?.actualEndTime
      && isValidVideoID(video?.id)
    ))
    .map((video) => {
      const rawViewers = video.liveStreamingDetails?.concurrentViewers;
      const viewers = rawViewers !== undefined && /^\d+$/.test(String(rawViewers))
        ? Number.parseInt(String(rawViewers), 10)
        : null;
      return {
        id: video.id,
        channelID,
        title: video.snippet?.title ?? '',
        description: video.snippet?.description ?? '',
        thumbnailURL: bestThumbnail(video.snippet?.thumbnails),
        concurrentViewers: viewers,
        fetchedAt: nowIso,
      };
    })
    .sort((a, b) => (b.concurrentViewers ?? 0) - (a.concurrentViewers ?? 0));
}

async function searchLiveForChannel(channelID, apiKey, fetchFn, nowIso) {
  const search = await callYouTube('search', {
    part: 'snippet',
    channelId: channelID,
    type: 'video',
    eventType: 'live',
    videoEmbeddable: 'true',
    videoSyndicated: 'true',
    maxResults: '5',
  }, apiKey, fetchFn);

  const ids = (search.items ?? []).map((item) => item?.id?.videoId).filter(isValidVideoID);
  if (ids.length === 0) return [];

  const videos = await callYouTube('videos', {
    part: 'snippet,status,liveStreamingDetails',
    id: ids.join(','),
  }, apiKey, fetchFn);

  return mapVideos(videos.items, channelID, nowIso);
}

async function readState(env, cacheStorage) {
  if (env.NEWS_CACHE) {
    try {
      const stored = await env.NEWS_CACHE.get(KV_STATE_KEY, { type: 'json' });
      if (stored && typeof stored === 'object') return stored;
    } catch (err) {
      console.error(JSON.stringify({ event: 'kv_read_failed', message: err.message }));
    }
  }
  if (cacheStorage) {
    const hit = await cacheStorage.match(EDGE_CACHE_URL);
    if (hit) {
      try {
        return await hit.json();
      } catch {
        // Ignore corrupted edge cache entry
      }
    }
  }
  return null;
}

async function writeState(state, env, cacheStorage) {
  if (env.NEWS_CACHE) {
    try {
      await env.NEWS_CACHE.put(KV_STATE_KEY, JSON.stringify(state), { expirationTtl: 86400 });
    } catch (err) {
      console.error(JSON.stringify({ event: 'kv_write_failed', message: err.message }));
    }
  }
  if (cacheStorage) {
    const res = new Response(JSON.stringify(state), {
      headers: {
        'content-type': 'application/json; charset=utf-8',
        'cache-control': 'public, max-age=86400',
      },
    });
    await cacheStorage.put(EDGE_CACHE_URL, res);
  }
}

export async function getOrRefreshFeed({ env, fetchFn = fetch, cacheStorage = globalThis.caches?.default, now = new Date(), force = false } = {}) {
  const nowMs = now.getTime();
  const nowIso = now.toISOString();
  const liveTTL = Number(env.LIVE_CHECK_TTL_SECONDS || 900) * 1000;
  const offlineCooldown = Number(env.OFFLINE_SEARCH_COOLDOWN_SECONDS || 3600) * 1000;
  const fullRescanMs = Number(env.FULL_RESCAN_SECONDS || 21600) * 1000;
  const channelTTL = Number(env.CHANNEL_TTL_SECONDS || 86400) * 1000;

  const prev = await readState(env, cacheStorage);
  if (!force && prev && (nowMs - (prev.lastLiveCheckMs ?? 0)) < liveTTL) {
    return { state: prev, cacheHit: true };
  }

  const nextState = {
    generatedAt: nowIso,
    lastLiveCheckMs: nowMs,
    lastChannelSyncMs: prev?.lastChannelSyncMs ?? 0,
    lastFullRescanMs: prev?.lastFullRescanMs ?? 0,
    snapshots: { ...(prev?.snapshots ?? {}) },
    lastSearchAtMs: { ...(prev?.lastSearchAtMs ?? {}) },
    quotaLimitedUntilMs: prev?.quotaLimitedUntilMs ?? 0,
    stats: { videosCalls: 0, searchCalls: 0, channelsCalls: 0 },
  };

  if (nextState.quotaLimitedUntilMs > nowMs && prev) {
    return { state: prev, cacheHit: true, quotaLimited: true };
  }

  try {
    // Tier 3: 台標與頻道名稱每 24 小時批查 1 次（僅耗 1 unit）
    const needChannelSync = !prev
      || (nowMs - nextState.lastChannelSyncMs) >= channelTTL
      || CURATED_CHANNELS.some((ch) => !nextState.snapshots[ch.id]?.channel);

    if (needChannelSync) {
      const resolvedMap = await resolveChannelsBatch(
        CURATED_CHANNELS.map((c) => c.youtubeChannelID),
        env.YOUTUBE_API_KEY,
        fetchFn
      );
      nextState.stats.channelsCalls += 1;
      nextState.lastChannelSyncMs = nowMs;
      for (const seed of CURATED_CHANNELS) {
        const resolved = resolvedMap[seed.youtubeChannelID] ?? nextState.snapshots[seed.id]?.channel ?? {
          id: seed.youtubeChannelID,
          title: seed.id,
          thumbnailURL: null,
        };
        const existing = nextState.snapshots[seed.id];
        nextState.snapshots[seed.id] = {
          channel: resolved,
          videos: existing?.videos ?? [],
          checkedAt: existing?.checkedAt ?? nowIso,
          channelResolvedAt: nowIso,
        };
      }
    }

    // Tier 1: 用 1 次 videos.list（1 unit）複檢所有已知直播的在播狀態與觀看人數
    const knownVideoIDs = [];
    for (const seed of CURATED_CHANNELS) {
      const videos = nextState.snapshots[seed.id]?.videos ?? [];
      for (const v of videos) {
        if (isValidVideoID(v.id)) knownVideoIDs.push(v.id);
      }
    }

    const activeVideosByChannel = new Map();
    if (knownVideoIDs.length > 0) {
      const uniqueIDs = [...new Set(knownVideoIDs)];
      for (let i = 0; i < uniqueIDs.length; i += 50) {
        const batch = uniqueIDs.slice(i, i + 50);
        const videoResp = await callYouTube('videos', {
          part: 'snippet,status,liveStreamingDetails',
          id: batch.join(','),
        }, env.YOUTUBE_API_KEY, fetchFn);
        nextState.stats.videosCalls += 1;
        for (const item of videoResp.items ?? []) {
          const cid = item?.snippet?.channelId;
          if (!cid) continue;
          const mapped = mapVideos([item], cid, nowIso);
          if (mapped.length > 0) {
            const list = activeVideosByChannel.get(cid) ?? [];
            list.push(...mapped);
            activeVideosByChannel.set(cid, list);
          }
        }
      }
    }

    const dueForFullRescan = (nowMs - nextState.lastFullRescanMs) >= fullRescanMs;
    const channelsNeedingSearch = [];

    for (const seed of CURATED_CHANNELS) {
      const active = (activeVideosByChannel.get(seed.youtubeChannelID) ?? [])
        .sort((a, b) => (b.concurrentViewers ?? 0) - (a.concurrentViewers ?? 0));
      const snap = nextState.snapshots[seed.id];
      const hadPreviousLive = (snap?.videos?.length ?? 0) > 0;
      if (active.length > 0 && !dueForFullRescan) {
        nextState.snapshots[seed.id] = {
          ...snap,
          videos: active,
          checkedAt: nowIso,
        };
      } else {
        const lastSearch = nextState.lastSearchAtMs[seed.id] ?? 0;
        const streamJustEnded = hadPreviousLive && active.length === 0;
        if (force || streamJustEnded || (active.length === 0 && (nowMs - lastSearch) >= offlineCooldown) || dueForFullRescan) {
          channelsNeedingSearch.push(seed);
        } else if (snap) {
          nextState.snapshots[seed.id] = { ...snap, videos: [], checkedAt: nowIso };
        }
      }
    }

    // Tier 2: 只對「當前無直播 / 剛下播」的頻道或定期補掃執行 search.list
    for (const seed of channelsNeedingSearch) {
      const videos = await searchLiveForChannel(seed.youtubeChannelID, env.YOUTUBE_API_KEY, fetchFn, nowIso);
      nextState.stats.searchCalls += 1;
      nextState.lastSearchAtMs[seed.id] = nowMs;
      const snap = nextState.snapshots[seed.id];
      nextState.snapshots[seed.id] = {
        ...snap,
        videos,
        checkedAt: nowIso,
      };
    }

    if (dueForFullRescan && channelsNeedingSearch.length === CURATED_CHANNELS.length) {
      nextState.lastFullRescanMs = nowMs;
    }

    await writeState(nextState, env, cacheStorage);
    console.log(JSON.stringify({
      event: 'feed_refreshed',
      stats: nextState.stats,
      liveChannels: Object.values(nextState.snapshots).filter((s) => s.videos?.length > 0).length,
    }));
    return { state: nextState, cacheHit: false };
  } catch (err) {
    if (err.status === 429) {
      nextState.quotaLimitedUntilMs = nowMs + 30 * 60 * 1000;
      if (prev) await writeState({ ...prev, quotaLimitedUntilMs: nextState.quotaLimitedUntilMs }, env, cacheStorage);
    }
    console.error(JSON.stringify({ event: 'feed_refresh_error', status: err.status ?? 500, message: err.message }));
    if (prev) return { state: prev, cacheHit: true, staleError: err.message };
    throw err;
  }
}

export async function handleRequest(request, env, ctx, { fetchFn = fetch, cacheStorage = globalThis.caches?.default, now } = {}) {
  if (request.method === 'OPTIONS') {
    return jsonResponse({ ok: true }, { status: 204 });
  }
  if (request.method !== 'GET') {
    return jsonResponse({ error: 'Method not allowed' }, { status: 405 });
  }

  const url = new URL(request.url);
  const path = url.pathname;

  if (path === '/privacy' || path === '/privacy/') {
    return htmlResponse(renderPrivacyHtml());
  }

  if (path === '/support' || path === '/support/') {
    return htmlResponse(renderSupportHtml());
  }

  if (path === '/health' || path === '/') {
    return jsonResponse({
      ok: true,
      service: 'youtube-news-live-feed',
      configured: Boolean(env.YOUTUBE_API_KEY && env.YOUTUBE_API_KEY.trim() !== ''),
      kvBound: Boolean(env.NEWS_CACHE),
      channelCount: CURATED_CHANNELS.length,
    });
  }

  if (path === '/v1/feed') {
    try {
      const { state, cacheHit, staleError } = await getOrRefreshFeed({ env, fetchFn, cacheStorage, now });
      const liveTTL = Number(env.LIVE_CHECK_TTL_SECONDS || 900);
      return jsonResponse({
        generatedAt: state.generatedAt,
        nextRefreshAt: new Date(Date.parse(state.generatedAt) + liveTTL * 1000).toISOString(),
        snapshots: state.snapshots,
        meta: { cacheHit, staleError: staleError ?? null, stats: state.stats },
      }, { cacheSeconds: Math.min(300, liveTTL) });
    } catch (err) {
      return jsonResponse({ error: err.message }, { status: err.status ?? 500 });
    }
  }

  if (path === '/v1/resolve') {
    const channelId = url.searchParams.get('channelId')?.trim() ?? '';
    const handle = url.searchParams.get('handle')?.trim().replace(/^@/, '') ?? '';
    if (!channelId && !handle) {
      return jsonResponse({ error: 'Provide channelId or handle' }, { status: 400 });
    }
    try {
      const params = channelId ? { id: channelId, part: 'snippet' } : { forHandle: handle, part: 'snippet' };
      const data = await callYouTube('channels', params, env.YOUTUBE_API_KEY, fetchFn);
      const item = data.items?.[0];
      if (!item) return jsonResponse({ error: 'Channel not found' }, { status: 404 });
      return jsonResponse({
        id: item.id,
        title: item.snippet?.title ?? item.id,
        thumbnailURL: bestThumbnail(item.snippet?.thumbnails),
      }, { cacheSeconds: 3600 });
    } catch (err) {
      return jsonResponse({ error: err.message }, { status: err.status ?? 500 });
    }
  }

  const liveMatch = path.match(/^\/v1\/channel\/(UC[A-Za-z0-9_-]{22})\/live$/);
  if (liveMatch) {
    const channelID = liveMatch[1];
    try {
      const nowDate = now ?? new Date();
      const videos = await searchLiveForChannel(channelID, env.YOUTUBE_API_KEY, fetchFn, nowDate.toISOString());
      return jsonResponse({ videos }, { cacheSeconds: 300 });
    } catch (err) {
      return jsonResponse({ error: err.message }, { status: err.status ?? 500 });
    }
  }

  return jsonResponse({ error: 'Not found' }, { status: 404 });
}

export default {
  async fetch(request, env, ctx) {
    return handleRequest(request, env, ctx);
  },

  async scheduled(_controller, env, ctx) {
    ctx.waitUntil(getOrRefreshFeed({ env }));
  },
};

import test from 'node:test';
import assert from 'node:assert/strict';
import { CURATED_CHANNELS } from '../cloudflare-worker/src/channels.js';
import { getOrRefreshFeed, handleRequest } from '../cloudflare-worker/src/index.js';

function createMemoryCache() {
  const store = new Map();
  return {
    async match(key) {
      const body = store.get(key);
      return body ? new Response(body, { headers: { 'content-type': 'application/json' } }) : undefined;
    },
    async put(key, response) {
      store.set(key, await response.text());
    },
  };
}

function createMemoryKV() {
  const map = new Map();
  return {
    async get(key, opts) {
      const raw = map.get(key);
      if (!raw) return null;
      return opts?.type === 'json' ? JSON.parse(raw) : raw;
    },
    async put(key, value) {
      map.set(key, value);
    },
  };
}

test('/health reports configured status without exposing secrets', async () => {
  const res = await handleRequest(new Request('https://worker.test/health'), { YOUTUBE_API_KEY: 'secret-value' }, {});
  assert.equal(res.status, 200);
  const body = await res.json();
  assert.equal(body.ok, true);
  assert.equal(body.configured, true);
  assert.equal(body.channelCount, CURATED_CHANNELS.length);
  assert.equal(JSON.stringify(body).includes('secret-value'), false);
});

test('two-tier refresh batches channels, caches, and avoids search.list while live streams stay active', async () => {
  const cacheStorage = createMemoryCache();
  const kv = createMemoryKV();
  const env = {
    YOUTUBE_API_KEY: 'test-api-key',
    NEWS_CACHE: kv,
    LIVE_CHECK_TTL_SECONDS: '900',
    OFFLINE_SEARCH_COOLDOWN_SECONDS: '3600',
    FULL_RESCAN_SECONDS: '21600',
  };

  let calls = [];
  let streamEnded = false;

  const fetchFn = async (rawUrl) => {
    const u = new URL(rawUrl);
    calls.push(u.pathname.split('/').at(-1));
    if (u.pathname.endsWith('/channels')) {
      return new Response(JSON.stringify({
        items: CURATED_CHANNELS.map((c) => ({
          id: c.youtubeChannelID,
          snippet: { title: `Title-${c.id}`, thumbnails: { high: { url: `https://img.test/${c.id}.jpg` } } },
        })),
      }), { status: 200 });
    }
    if (u.pathname.endsWith('/search')) {
      const channelId = u.searchParams.get('channelId');
      if (channelId === CURATED_CHANNELS[0].youtubeChannelID && !streamEnded) {
        return new Response(JSON.stringify({
          items: [{ id: { videoId: 'aaaaaaaaaaa' } }, { id: { videoId: 'bbbbbbbbbbb' } }],
        }), { status: 200 });
      }
      return new Response(JSON.stringify({ items: [] }), { status: 200 });
    }
    if (u.pathname.endsWith('/videos')) {
      const ids = (u.searchParams.get('id') || '').split(',');
      const items = [];
      if (ids.includes('aaaaaaaaaaa')) {
        items.push({
          id: 'aaaaaaaaaaa',
          snippet: { title: 'Low', channelId: CURATED_CHANNELS[0].youtubeChannelID, liveBroadcastContent: 'live', thumbnails: {} },
          status: { embeddable: true, privacyStatus: 'public' },
          liveStreamingDetails: streamEnded ? { actualEndTime: '2026-11-28T00:00:00Z' } : { concurrentViewers: '120' },
        });
      }
      if (ids.includes('bbbbbbbbbbb')) {
        items.push({
          id: 'bbbbbbbbbbb',
          snippet: { title: 'High', channelId: CURATED_CHANNELS[0].youtubeChannelID, liveBroadcastContent: 'live', thumbnails: {} },
          status: { embeddable: true, privacyStatus: 'public' },
          liveStreamingDetails: streamEnded ? { actualEndTime: '2026-11-28T00:00:00Z' } : { concurrentViewers: '4500' },
        });
      }
      return new Response(JSON.stringify({ items }), { status: 200 });
    }
    throw new Error(`Unexpected endpoint: ${rawUrl}`);
  };

  // 1. Cold start: 1 channels call + search calls + videos calls
  const t0 = new Date('2026-11-28T00:00:00Z');
  const first = await getOrRefreshFeed({ env, fetchFn, cacheStorage, now: t0 });
  assert.equal(first.cacheHit, false);
  assert.equal(first.state.stats.channelsCalls, 1);
  assert.equal(first.state.snapshots[CURATED_CHANNELS[0].id].videos.map((v) => v.id).join(','), 'bbbbbbbbbbb,aaaaaaaaaaa');

  // 2. Within 15 min: 0 API calls
  calls = [];
  const t5m = new Date('2026-11-28T00:05:00Z');
  const second = await getOrRefreshFeed({ env, fetchFn, cacheStorage, now: t5m });
  assert.equal(second.cacheHit, true);
  assert.deepEqual(calls, []);

  // 3. After 16 min (within 60 min offline cooldown): ONLY 1 videos.list call, 0 search.list, 0 channels.list
  calls = [];
  const t16m = new Date('2026-11-28T00:16:00Z');
  const third = await getOrRefreshFeed({ env, fetchFn, cacheStorage, now: t16m });
  assert.equal(third.cacheHit, false);
  assert.deepEqual(calls, ['videos']);
  assert.equal(third.state.stats.searchCalls, 0);

  // 4. When live stream ends, search.list is triggered ONLY for that channel (after cooldown or ended)
  streamEnded = true;
  calls = [];
  const t32m = new Date('2026-11-28T00:32:00Z');
  const fourth = await getOrRefreshFeed({ env, fetchFn, cacheStorage, now: t32m });
  assert.equal(fourth.state.stats.videosCalls, 1);
  assert.equal(fourth.state.stats.searchCalls, 1);
  assert.equal(fourth.state.snapshots[CURATED_CHANNELS[0].id].videos.length, 0);
});

test('/v1/resolve validates input and returns channel identity', async () => {
  const bad = await handleRequest(new Request('https://worker.test/v1/resolve'), { YOUTUBE_API_KEY: 'k' }, {});
  assert.equal(bad.status, 400);

  const ok = await handleRequest(
    new Request('https://worker.test/v1/resolve?handle=BBCNews'),
    { YOUTUBE_API_KEY: 'k' },
    {},
    {
      fetchFn: async () => new Response(JSON.stringify({
        items: [{ id: 'UC16niRr50-MSBwiO3YDb3RA', snippet: { title: 'BBC News', thumbnails: { high: { url: 'https://img.test/bbc.jpg' } } } }],
      }), { status: 200 }),
    }
  );
  assert.equal(ok.status, 200);
  const json = await ok.json();
  assert.equal(json.id, 'UC16niRr50-MSBwiO3YDb3RA');
  assert.equal(json.title, 'BBC News');
});

test('/privacy and /support return localized HTML pages without requiring API key', async () => {
  const privacy = await handleRequest(new Request('https://worker.test/privacy'), {}, {});
  assert.equal(privacy.status, 200);
  assert.match(privacy.headers.get('content-type') || '', /text\/html/i);
  const privacyBody = await privacy.text();
  assert.match(privacyBody, /YouTubeNewsLive/);
  assert.match(privacyBody, /隐私政策/);
  assert.match(privacyBody, /luolihao1234@gmail\.com/);

  const support = await handleRequest(new Request('https://worker.test/support'), {}, {});
  assert.equal(support.status, 200);
  assert.match(support.headers.get('content-type') || '', /text\/html/i);
  const supportBody = await support.text();
  assert.match(supportBody, /Support/i);
  assert.match(supportBody, /技术支持/);
  assert.match(supportBody, /luolihao1234@gmail\.com/);
});

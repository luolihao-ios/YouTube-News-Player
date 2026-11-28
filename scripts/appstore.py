"""YouTubeNewsLive 的 Apple 记录只读检查、限定平台商店资料与签名管理。"""
import argparse
import base64
from datetime import datetime, timezone
import hashlib
import json
import os
import re
from pathlib import Path
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

BUNDLE = 'com.luolihao.newslive'
ROOT = Path(__file__).resolve().parents[1]
LABELS = {
    'en-US': {'name': 'YouTubeNewsLive', 'subtitle': 'Live World News & Channels'},
    'zh-Hans': {'name': 'YouTubeNewsLive', 'subtitle': '全球新闻直播与频道导航'},
    'zh-Hant': {'name': 'YouTubeNewsLive', 'subtitle': '全球新聞直播與頻道導覽'},
}
EDITABLE = {'PREPARE_FOR_SUBMISSION', 'DEVELOPER_REJECTED', 'REJECTED', 'METADATA_REJECTED'}

class AppleAPI:
    def __init__(self):
        import jwt
        names = ['APP_STORE_CONNECT_API_KEY_ID', 'APP_STORE_CONNECT_ISSUER_ID', 'APP_STORE_CONNECT_API_KEY_BASE64']
        missing = [name for name in names if not os.environ.get(name)]
        if missing: raise ValueError('缺少仓库 Secret: ' + ', '.join(missing))
        key = base64.b64decode(os.environ[names[2]])
        now = int(time.time())
        self.token = jwt.encode({'iss': os.environ[names[1]], 'iat': now-10, 'exp': now+1100, 'aud': 'appstoreconnect-v1'}, key,
                                algorithm='ES256', headers={'kid': os.environ[names[0]], 'typ': 'JWT'})

    def call(self, path, method='GET', data=None):
        if path.startswith('https://api.appstoreconnect.apple.com/'):
            url = path
        elif '://' in path or path.startswith('//'):
            raise ValueError('拒绝向 Apple 以外的主机发送认证')
        else: url = 'https://api.appstoreconnect.apple.com/v1/' + path
        request = urllib.request.Request(url, data=json.dumps(data).encode() if data is not None else None,
                                         headers={'Authorization': 'Bearer ' + self.token, 'Content-Type': 'application/json'}, method=method)
        try:
            with urllib.request.urlopen(request, timeout=40) as response:
                raw = response.read()
                return json.loads(raw) if raw else {}
        except urllib.error.HTTPError as error:
            try: details = json.load(error).get('errors', [])
            except (ValueError, OSError): details = []
            safe = [{'status': item.get('status'), 'code': item.get('code'), 'detail': item.get('detail')} for item in details]
            raise RuntimeError(f'Apple API HTTP {error.code}: ' + json.dumps(safe, ensure_ascii=False)) from None

    def all(self, path):
        items = []
        while path:
            result = self.call(path); items.extend(result.get('data', [])); path = result.get('links', {}).get('next')
        return items

def platforms():
    return json.loads((ROOT/'Config/platforms.json').read_text(encoding='utf8'))

def selected_platforms(values=None):
    values = list(platforms()) if not values or values == ['all'] else values
    if not values or any(value not in platforms() for value in values) or len(set(values)) != len(values):
        raise ValueError('平台仅支持 ios、macos、visionos，禁止处理 tvOS')
    return values

def query(path, **params):
    return path + '?' + urllib.parse.urlencode(params)

def find_bundle(api):
    matches = api.call(query('bundleIds', **{'filter[identifier]': BUNDLE, 'limit': '10'}))['data']
    if len(matches) > 1 or (matches and matches[0]['attributes']['identifier'] != BUNDLE):
        raise ValueError('不能唯一确认 YouTubeNewsLive 的 Bundle ID')
    return matches[0] if matches else None

def ensure_bundle(api):
    """兼容原入口；只在明确 provision 时才允许注册。prepare 不调用此函数。"""
    bundle = find_bundle(api)
    if bundle: return bundle
    return api.call('bundleIds', 'POST', {'data': {'type': 'bundleIds', 'attributes': {'identifier': BUNDLE, 'name': 'YouTubeNewsLive', 'platform': 'IOS'}}})['data']

def unique_app(items):
    if not items: return None
    if len(items) != 1 or items[0]['attributes']['bundleId'] != BUNDLE:
        raise ValueError('不能唯一确认 YouTubeNewsLive 应用记录，停止操作其他应用')
    return items[0]

def find_app(api):
    return unique_app(api.call(query('apps', **{'filter[bundleId]': BUNDLE, 'limit': '10'}))['data'])

def next_build_number(versions, run_number):
    existing = [int(value) for value in versions if str(value).isdigit()]
    return max(int(run_number), max(existing, default=0) + 1)

def output(name, value):
    if os.environ.get('GITHUB_OUTPUT'):
        with open(os.environ['GITHUB_OUTPUT'], 'a', encoding='utf8') as handle: handle.write(f'{name}={value}\n')

def report(name, data):
    destination = ROOT/'build/apple-report'
    destination.mkdir(parents=True, exist_ok=True)
    (destination / (name + '.json')).write_text(json.dumps(data, ensure_ascii=False, indent=2), encoding='utf8')

def prepare(api):
    """仅 GET：同时报告取消范围内的 tvOS，但不改变任何 Apple 资源。"""
    bundle = find_bundle(api)
    app = find_app(api)
    result = {'bundle_id': BUNDLE, 'apple_bundle_id': bundle['id'] if bundle else None,
              'bundle_platform': bundle['attributes'].get('platform') if bundle else None,
              'record_ready': app is not None, 'app_id': app['id'] if app else None,
              'versions': [], 'builds': [], 'app_infos': [], 'pre_release_versions': []}
    output('record_ready', 'true' if app else 'false')
    if bundle: output('bundle_resource_id', bundle['id'])
    if app:
        output('app_id', app['id'])
        result['versions'] = api.all(f"apps/{app['id']}/appStoreVersions?limit=200")
        result['app_infos'] = api.all(f"apps/{app['id']}/appInfos?limit=50")
        result['builds'] = api.all(query('builds', **{'filter[app]': app['id'], 'include': 'preReleaseVersion', 'limit': '200'}))
        result['pre_release_versions'] = api.all(query('preReleaseVersions', **{'filter[app]': app['id'], 'limit': '200'}))
        prerelease = {item['id']:item['attributes'] for item in result['pre_release_versions']}
        for build in result['builds']:
            relation = build.get('relationships',{}).get('preReleaseVersion',{}).get('data') or {}
            build['platform'] = prerelease.get(relation.get('id'),{}).get('platform')
        for item in result['versions']:
            item['localizations'] = api.all(f"appStoreVersions/{item['id']}/appStoreVersionLocalizations?limit=200")
        for item in result['app_infos']:
            item['localizations'] = api.all(f"appInfos/{item['id']}/appInfoLocalizations?limit=200")
        number = next_build_number([item['attributes']['version'] for item in result['builds']], os.environ.get('GITHUB_RUN_NUMBER', '1'))
        output('build_number', number); result['next_build'] = number
    else:
        result['required_action'] = '在 App Store Connect 新建 YouTubeNewsLive，选择 Bundle ID com.luolihao.newslive。脚本不会新建 App。'
    report('prepare', result)
    print(json.dumps(result, ensure_ascii=False))
    if os.environ.get('GITHUB_STEP_SUMMARY'):
        with open(os.environ['GITHUB_STEP_SUMMARY'], 'a', encoding='utf8') as handle:
            handle.write('## YouTubeNewsLive Apple 只读报告\n\n' + (f"已找到 App `{app['id']}`，版本/语言/二进制见附件。" if app else result['required_action']) + '\n')
    return result

def state(item):
    attrs = item['attributes']
    return attrs.get('appVersionState') or attrs.get('state') or attrs.get('appStoreState')

def select_editable_version(versions, platform):
    """从 API 实际版本中选择所需平台唯一可编辑草稿，拒绝替代平台与无效版本。"""
    selected_platforms([platform])
    matches = [item for item in versions if item['attributes'].get('platform') == platforms()[platform]['apple_platform'] and state(item) in EDITABLE]
    if len(matches) != 1: raise ValueError('没有唯一可编辑的平台草稿: ' + platform)
    version = matches[0]['attributes'].get('versionString', '')
    if not isinstance(version, str) or not re.fullmatch(r'[0-9]+(?:\.[0-9]+){0,2}', version):
        raise ValueError('Apple 草稿版本无效: ' + platform)
    return matches[0]

def version_labels(platform, locale):
    device = platforms()[platform]['name']
    if locale == 'en-US':
        description = (
            f'Follow live world news on {device} with YouTubeNewsLive. Designed around an always-ready inline player and clean channel guide, '
            'you can start watching immediately and switch between live broadcasts with a single tap.\n\n'
            'Key Features:\n'
            '• Instant Inline Player: Watch the pinned live stream at the top while browsing channels below, with full-screen and landscape playback support.\n'
            '• Live Channel Status: Check which international news channels are currently streaming live or recently active.\n'
            '• Custom Channels & Favorites: Pin your most-watched channels to Favorites, or add any YouTube news channel by @handle, URL, or channel ID.\n'
            '• Built for Comfort: Switch between English, Simplified Chinese, and Traditional Chinese interfaces, and set a sleep timer before bed.\n\n'
            'Playback Notice:\n'
            'All videos play through the official YouTube embedded player. Stream availability depends on the broadcaster, your region, and YouTube. '
            'An internet connection is required. Some broadcasts may require signing in with your Google/YouTube account inside the player. '
            'YouTubeNewsLive is an independent app and is not affiliated with or endorsed by YouTube or any news broadcaster. All video content and trademarks belong to their respective owners.'
        )
        if platform != 'ios':
            description += '\n\nDesigned with native desktop sidebar navigation and a flexible multi-pane window for comfortable big-screen news monitoring.'
        return {
            'description': description,
            'keywords': 'news,live,tv,broadcast,world,channels,headlines,favorites,stream',
            'promotionalText': 'Watch live news streams right at the top, switch channels in a tap, add your own YouTube channels, and follow breaking world coverage.',
        }
    if locale == 'zh-Hans':
        description = (
            f'使用 YouTubeNewsLive，在 {device} 上随时关注全球新闻直播。应用采用顶部置顶播放器与下方频道列表的电视导视体验，打开即可观看，点按即可秒切不同直播视角。\n\n'
            '核心功能：\n'
            '• 置顶即时播放：边浏览频道列表边观看当前直播，支持横屏全屏与原生播放器控制。\n'
            '• 直播状态导视：清晰展示主流国际与华语新闻频道的实时开播状态与近期节目。\n'
            '• 自定义频道与收藏：一键收藏常看频道，并支持通过 @handle、频道链接或频道 ID 添加更多新闻频道。\n'
            '• 贴心阅读与观看体验：内置简体中文、繁体中文与英文界面切换，支持睡眠定时关闭。\n\n'
            '播放说明：\n'
            '所有视频均通过 YouTube 官方嵌入式播放器播放。直播是否可观看取决于频道方设置、所在地区网络条件及 YouTube 服务，需要互联网连接。'
            '部分直播内容可能需要在播放器内登录 Google/YouTube 账号后观看。YouTubeNewsLive 为独立应用，与 YouTube 及各新闻机构不存在隶属或官方背书关系。视频内容与商标归各自权利人所有。'
        )
        if platform != 'ios':
            description += '\n\n针对桌面与空间计算平台提供原生侧栏导航与可自由调整的多栏窗口，适合同时浏览频道与观看新闻。'
        return {
            'description': description,
            'keywords': '新闻,直播,电视,全球,频道,头条,收藏,财经,国际资讯',
            'promotionalText': '打开即看置顶直播播放器，点按切换全球新闻频道，支持自定义频道、我的收藏、定时关闭与横屏全屏播放。',
        }
    description = (
        f'使用 YouTubeNewsLive，在 {device} 上隨時關注全球新聞直播。應用採用頂部置頂播放器與下方頻道列表的電視導視體驗，打開即可觀看，點按即可快速切換不同直播視角。\n\n'
        '核心功能：\n'
        '• 置頂即時播放：邊瀏覽頻道列表邊觀看目前直播，支援橫向全螢幕與原生播放器控制。\n'
        '• 直播狀態導視：清晰顯示主流國際與華語新聞頻道的即時開播狀態與近期節目。\n'
        '• 自訂頻道與收藏：一鍵收藏常看頻道，並支援透過 @handle、頻道連結或頻道 ID 新增更多新聞頻道。\n'
        '• 貼心閱讀與觀看體驗：內建繁體中文、簡體中文與英文介面切換，支援睡眠定時關閉。\n\n'
        '播放說明：\n'
        '所有影片均透過 YouTube 官方嵌入式播放器播放。直播是否可觀看取決於頻道方設定、所在地區網路條件及 YouTube 服務，需要網際網路連線。'
        '部分直播內容可能需要在播放器內登入 Google/YouTube 帳號後觀看。YouTubeNewsLive 為獨立應用程式，與 YouTube 及各新聞機構不存在隸屬或官方背書關係。影片內容與商標歸各自權利人所有。'
    )
    if platform != 'ios':
        description += '\n\n針對桌面與空間計算平台提供原生側邊欄導覽與可自由調整的多欄視窗，適合同時瀏覽頻道與觀看新聞。'
    return {
        'description': description,
        'keywords': '新聞,直播,電視,全球,頻道,頭條,收藏,財經,國際資訊',
        'promotionalText': '打開即看置頂直播播放器，點按切換全球新聞頻道，支援自訂頻道、我的收藏、定時關閉與橫向全螢幕播放。',
    }

def upsert_localizations(api, resource_type, parent_type, parent_id, desired):
    path = f'{parent_type}/{parent_id}/{resource_type}?limit=200'
    before = {item['attributes']['locale']: item for item in api.all(path)}
    relation = 'appInfo' if parent_type == 'appInfos' else 'appStoreVersion'
    for locale, attrs in desired.items():
        if locale in before:
            identity = before[locale]['id']
            api.call(f'{resource_type}/{identity}', 'PATCH', {'data': {'type':resource_type, 'id':identity, 'attributes':attrs}})
        else:
            api.call(resource_type, 'POST', {'data':{'type':resource_type,'attributes':{'locale':locale,**attrs},
                     'relationships':{relation:{'data':{'type':parent_type,'id':parent_id}}}}})
    after = {item['attributes']['locale']: item['attributes'] for item in api.all(path)}
    for locale, attrs in desired.items():
        if any(after.get(locale,{}).get(key)!=value for key,value in attrs.items()):
            raise RuntimeError('商店资料回读不匹配: '+parent_id+' '+locale)
    return after

def metadata(api, requested=None):
    chosen = selected_platforms(requested)
    app = find_app(api)
    if not app: raise ValueError('尚无 YouTubeNewsLive App Store 应用记录，请先在网页创建')
    infos = [item for item in api.all(f"apps/{app['id']}/appInfos?limit=50") if state(item) in EDITABLE]
    if len(infos)!=1: raise ValueError('没有唯一可编辑的应用共用资料，未改动已发布记录')
    versions = api.all(f"apps/{app['id']}/appStoreVersions?limit=200")
    targets = {}
    # 全部预检成功后才开始写入，避免误改其他平台或遇到缺失草稿后部分写入。
    for platform in chosen:
        targets[platform] = select_editable_version(versions, platform)
    for values in LABELS.values():
        if any(not value or len(value)>30 for value in values.values()): raise ValueError('名称/副标题超过 Apple 30 字符限制')
    result = {'app_id':app['id'],'platforms':chosen,'shared_app_info':infos[0]['id'], 'versions':{}}
    result['shared_localizations'] = upsert_localizations(api,'appInfoLocalizations','appInfos',infos[0]['id'],LABELS)
    for platform, version in targets.items():
        desired = {locale:version_labels(platform,locale) for locale in LABELS}
        if any(len(attrs['description'])>4000 or len(attrs['keywords'].encode('utf8'))>100 or len(attrs['promotionalText'])>170 for attrs in desired.values()):
            raise ValueError('版本资料超过 Apple 长度限制')
        result['versions'][platform] = {'id':version['id'],'localizations':upsert_localizations(api,'appStoreVersionLocalizations','appStoreVersions',version['id'],desired)}
    report('metadata',result)
    print('已写入并回读所选平台三语言商店资料；未操作 TV_OS 版本、URL、截图、审核或发布。')
    return result

def certificate_types(platform):
    return {'DISTRIBUTION','IOS_DISTRIBUTION'} if platform=='ios' else {'DISTRIBUTION','MAC_APP_DISTRIBUTION'} if platform=='macos' else {'DISTRIBUTION'}

def require_signing_secrets(platform, env):
    selected_platforms([platform])
    names = ['IOS_SIGNING_CERTIFICATE_BASE64','IOS_SIGNING_CERTIFICATE_PASSWORD']
    if platform=='macos': names += ['MAC_INSTALLER_P12_BASE64','MAC_INSTALLER_P12_PASSWORD']
    missing = [name for name in names if not env.get(name)]
    if missing: raise ValueError('缺少仓库 Secret: '+', '.join(missing))

def certificate_der(path, password_variable):
    command = ['openssl','pkcs12','-in',str(path),'-clcerts','-nokeys','-passin','env:'+password_variable]
    cert = subprocess.run(command,capture_output=True)
    if cert.returncode: cert = subprocess.run(command+['-legacy'],capture_output=True)
    if cert.returncode: raise ValueError('无法从现有 P12 读取签名证书，未输出密码')
    return subprocess.run(['openssl','x509','-outform','DER'],input=cert.stdout,capture_output=True,check=True).stdout

def match_certificate(api, der, allowed):
    digest = hashlib.sha256(der).digest()
    now = datetime.now(timezone.utc)
    matches = []
    for item in api.all('certificates?limit=200'):
        attrs = item['attributes']
        expiry = attrs.get('expirationDate')
        if expiry and datetime.fromisoformat(expiry.replace('Z','+00:00'))<=now: continue
        if attrs.get('certificateType') in allowed and hashlib.sha256(base64.b64decode(attrs['certificateContent'])).digest()==digest:
            matches.append(item)
    if len(matches)!=1: raise ValueError('现有 P12 未对应本团队唯一有效的所需发行证书: '+','.join(sorted(allowed)))
    return matches[0]

def provision(api, destination, platform='ios'):
    selected_platforms([platform])
    bundle = find_bundle(api)
    if not bundle: raise ValueError('本应用 Bundle ID 未注册，未自动创建其他平台记录')
    bundle_platform = bundle['attributes'].get('platform')
    permitted = {'UNIVERSAL','MAC_OS'} if platform=='macos' else {'UNIVERSAL','IOS'}
    if bundle_platform not in permitted:
        raise ValueError(f'Bundle 平台 {bundle_platform} 不支持 {platform}，请在开发者后台启用本 App ID 所需平台；未自动修改标识符')
    cert = match_certificate(api,certificate_der(os.environ['SIGNING_CERTIFICATE_PATH'],'IOS_SIGNING_CERTIFICATE_PASSWORD'),certificate_types(platform))
    certificate_id = cert['id']; profile_type = platforms()[platform]['profile_type']
    profiles = api.all(query('profiles',**{'filter[profileType]':profile_type,'filter[profileState]':'ACTIVE','include':'bundleId,certificates','limit':'200'}))
    def compatible(profile):
        attrs = profile['attributes']; rel = profile.get('relationships',{})
        expiration = attrs.get('expirationDate')
        return (attrs.get('profileType')==profile_type and attrs.get('profileState')=='ACTIVE' and
                (not expiration or datetime.fromisoformat(expiration.replace('Z','+00:00'))>datetime.now(timezone.utc)) and
                rel.get('bundleId',{}).get('data',{}).get('id')==bundle['id'] and
                [item['id'] for item in rel.get('certificates',{}).get('data',[])]==[certificate_id])
    matches = [item for item in profiles if compatible(item)]
    if matches: profile = api.call(f"profiles/{matches[0]['id']}?include=bundleId,certificates")['data']
    else:
        profile = api.call('profiles','POST',{'data':{'type':'profiles','attributes':{'name':'YouTubeNewsLive '+platform+' '+datetime.now(timezone.utc).strftime('%Y%m%d-%H%M%S'),'profileType':profile_type},
                  'relationships':{'bundleId':{'data':{'type':'bundleIds','id':bundle['id']}},'certificates':{'data':[{'type':'certificates','id':certificate_id}]}}}})['data']
    if not matches: profile = api.call(f"profiles/{profile['id']}?include=bundleId,certificates")['data']
    if not compatible(profile): raise ValueError('返回的描述文件与本应用、平台或签名证书不匹配')
    Path(destination).write_bytes(base64.b64decode(profile['attributes']['profileContent']))
    output('certificate_type',cert['attributes']['certificateType'])
    print('已准备仅属于 YouTubeNewsLive 的 '+platform+' App Store 描述文件。')

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('operation',choices=['prepare','inspect','metadata','provision'])
    parser.add_argument('--platform',choices=['all','ios','macos','visionos'],default=None)
    parser.add_argument('--profile-output',default='')
    args = parser.parse_args(); api = AppleAPI()
    if args.operation in {'prepare','inspect'}: prepare(api)
    elif args.operation=='metadata': metadata(api,[args.platform] if args.platform else None)
    elif args.operation=='provision':
        if not args.profile_output or args.platform=='all': parser.error('provision 需要 --profile-output 和具体 --platform')
        provision(api,args.profile_output,args.platform or 'ios')

if __name__=='__main__':
    try: main()
    except Exception as error:
        print('error: '+str(error),file=sys.stderr); sys.exit(1)

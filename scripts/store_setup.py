"""自动化配置 App Store Connect 提交资料（分类、隐私与支持链接、非中国大陆上架范围、年龄分级、审核备注与有效构建绑定）。"""
import argparse
import importlib.util
import json
import os
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[1]
_SPEC = importlib.util.spec_from_file_location('apple_appstore', ROOT / 'scripts/appstore.py')
store = importlib.util.module_from_spec(_SPEC)
_SPEC.loader.exec_module(store)

DEFAULT_PRIVACY_URL = 'https://youtube-news-live-feed.luolihao1234.workers.dev/privacy'
DEFAULT_SUPPORT_URL = 'https://youtube-news-live-feed.luolihao1234.workers.dev/support'
DEFAULT_CONTACT_EMAIL = 'luolihao1234@gmail.com'
DEFAULT_COPYRIGHT = '© 2026 YouTubeNewsLive'
EXCLUDED_TERRITORIES = {'CHN'}

REVIEW_NOTES = (
    'YouTubeNewsLive is an independent live news TV dashboard for iOS, iPadOS, macOS, and visionOS.\n\n'
    'Review Notes:\n'
    '1. No account or login required: The app launches directly into the live news dashboard with no sign-in gate. '
    'No demo account or password is required to test any feature (live playback, channel guide, favorites, custom channels, sleep timer, and settings are all immediately accessible).\n'
    '2. Optional Google Sign-In for network verification: Live broadcasts play inside the official YouTube embedded player (WKWebView). '
    'An optional "Sign In" button is provided in the header and Settings solely for users whose region or proxy triggers YouTube\'s embedded player anti-bot verification.\n'
    '3. No paid features or in-app purchases: All features are completely free.\n'
    '4. Cloudflare Worker feed relay: Curated channel live status and channel identity resolution are fetched from our stateless Cloudflare Worker '
    'cache backed by the official YouTube Data API v3.\n'
    '5. Landscape & fullscreen: Rotating iPhone to landscape or tapping fullscreen keeps active playback running smoothly.'
)

AGE_RATING_NONE_FIELDS = (
    'alcoholTobaccoOrDrugUseOrReferences',
    'contests',
    'gamblingSimulated',
    'horrorOrFearThemes',
    'matureOrSuggestiveThemes',
    'medicalOrTreatmentInformation',
    'profanityOrCrudeHumor',
    'sexualContentGraphicAndNudity',
    'sexualContentOrNudity',
    'violenceCartoonOrFantasy',
    'violenceRealistic',
    'violenceRealisticProlongedGraphicOrSadistic',
)

AGE_RATING_BOOL_FIELDS = (
    'gambling',
    'lootBox',
    'seventeenPlus',
    'unrestrictedWebAccess',
)


def _is_http_status(error, code):
    text = str(error)
    return f'HTTP {code}' in text or getattr(error, 'code', None) == code


def select_app_info(api, app_id):
    app_infos = api.all(f'apps/{app_id}/appInfos?limit=20')
    if not app_infos:
        raise ValueError(f'App {app_id} 没有 appInfos 记录')
    for info in app_infos:
        state = store.state(info)
        if state in store.EDITABLE or state in {'PREPARE_FOR_SUBMISSION', 'READY_FOR_REVIEW'}:
            return info
    return app_infos[0]


def set_categories(api, app_info_id, primary='NEWS', secondary='REFERENCE'):
    api.call(
        f'appInfos/{app_info_id}',
        'PATCH',
        {
            'data': {
                'type': 'appInfos',
                'id': app_info_id,
                'relationships': {
                    'primaryCategory': {'data': {'type': 'appCategories', 'id': primary}},
                    'secondaryCategory': {'data': {'type': 'appCategories', 'id': secondary}},
                },
            }
        },
    )
    return {'primaryCategory': primary, 'secondaryCategory': secondary}


def set_privacy_urls(api, app_info_id, privacy_url):
    if not privacy_url:
        return {'updated': [], 'skipped': 'missing_privacy_url'}
    existing = api.all(f'appInfos/{app_info_id}/appInfoLocalizations?limit=50')
    by_locale = {item['attributes']['locale']: item for item in existing}
    updated = []
    for locale, labels in store.LABELS.items():
        if locale in by_locale:
            loc_id = by_locale[locale]['id']
            current = by_locale[locale]['attributes'].get('privacyPolicyUrl')
            if current != privacy_url:
                api.call(
                    f'appInfoLocalizations/{loc_id}',
                    'PATCH',
                    {
                        'data': {
                            'type': 'appInfoLocalizations',
                            'id': loc_id,
                            'attributes': {'privacyPolicyUrl': privacy_url},
                        }
                    },
                )
            updated.append(locale)
        else:
            api.call(
                'appInfoLocalizations',
                'POST',
                {
                    'data': {
                        'type': 'appInfoLocalizations',
                        'attributes': {
                            'locale': locale,
                            'name': labels['name'],
                            'subtitle': labels['subtitle'],
                            'privacyPolicyUrl': privacy_url,
                        },
                        'relationships': {
                            'appInfo': {'data': {'type': 'appInfos', 'id': app_info_id}},
                        },
                    }
                },
            )
            updated.append(locale)
    return {'updated': updated, 'privacyPolicyUrl': privacy_url}


def set_age_rating(api, app_info_id):
    resp = api.call(f'appInfos/{app_info_id}/ageRatingDeclaration')
    data = resp.get('data') or {}
    age_id = data.get('id')
    attrs = data.get('attributes') or {}
    if not age_id:
        return {'updated': False, 'reason': 'missing_age_rating_declaration'}

    patch_attrs = {}
    for key in AGE_RATING_NONE_FIELDS:
        if key in attrs and attrs.get(key) != 'NONE':
            patch_attrs[key] = 'NONE'
    for key in AGE_RATING_BOOL_FIELDS:
        if key in attrs and attrs.get(key) is not False:
            patch_attrs[key] = False

    if patch_attrs:
        api.call(
            f'ageRatingDeclarations/{age_id}',
            'PATCH',
            {'data': {'type': 'ageRatingDeclarations', 'id': age_id, 'attributes': patch_attrs}},
        )
    return {'age_rating_id': age_id, 'patched_fields': sorted(patch_attrs), 'already_configured': not patch_attrs}


def exclude_china_mainland(api, app_id, excluded=EXCLUDED_TERRITORIES):
    base_url = f'https://api.appstoreconnect.apple.com/v2/appAvailabilities/{app_id}/territoryAvailabilities?include=territory&limit=200'
    try:
        items = api.all(base_url)
    except RuntimeError as error:
        if _is_http_status(error, 404):
            return {'configured': False, 'reason': 'app_availability_v2_not_initialized'}
        raise

    changed = []
    warnings = []
    chn_available = None
    enabled_count = 0
    disabled_count = 0

    for item in items:
        territory_id = (
            item.get('relationships', {})
            .get('territory', {})
            .get('data', {})
            .get('id')
        )
        if not territory_id:
            try:
                t_resp = api.call(
                    f"https://api.appstoreconnect.apple.com/v1/territoryAvailabilities/{item['id']}/territory"
                )
                territory_id = (t_resp.get('data') or {}).get('id')
            except Exception:
                territory_id = None
        if not territory_id:
            continue

        desired = territory_id not in excluded
        current = item.get('attributes', {}).get('available')
        if current != desired:
            try:
                api.call(
                    f"https://api.appstoreconnect.apple.com/v1/territoryAvailabilities/{item['id']}",
                    'PATCH',
                    {
                        'data': {
                            'type': 'territoryAvailabilities',
                            'id': item['id'],
                            'attributes': {'available': desired},
                        }
                    },
                )
                changed.append({'territory': territory_id, 'available': desired})
                current = desired
            except Exception as error:
                if territory_id in excluded:
                    raise
                warnings.append({'territory': territory_id, 'error': str(error)})

        if territory_id == 'CHN':
            chn_available = current
        if current:
            enabled_count += 1
        else:
            disabled_count += 1

    if chn_available is not False:
        raise RuntimeError(f'未能确认中国大陆 (CHN) 下架/禁用状态，当前状态为 {chn_available}')

    return {
        'configured': True,
        'total_territories': len(items),
        'enabled_count': enabled_count,
        'disabled_count': disabled_count,
        'china_mainland_available': chn_available,
        'changed_count': len(changed),
        'changed': changed,
        'warnings': warnings,
    }


def set_version_details(api, version_id, copyright_text, support_url, marketing_url=None):
    api.call(
        f'appStoreVersions/{version_id}',
        'PATCH',
        {
            'data': {
                'type': 'appStoreVersions',
                'id': version_id,
                'attributes': {'copyright': copyright_text},
            }
        },
    )

    updated_locales = []
    if support_url or marketing_url:
        localizations = api.all(f'appStoreVersions/{version_id}/appStoreVersionLocalizations?limit=50')
        for loc in localizations:
            locale = loc['attributes']['locale']
            if locale not in store.LABELS:
                continue
            attrs = {}
            if support_url and loc['attributes'].get('supportUrl') != support_url:
                attrs['supportUrl'] = support_url
            if marketing_url and loc['attributes'].get('marketingUrl') != marketing_url:
                attrs['marketingUrl'] = marketing_url
            if attrs:
                api.call(
                    f"appStoreVersionLocalizations/{loc['id']}",
                    'PATCH',
                    {
                        'data': {
                            'type': 'appStoreVersionLocalizations',
                            'id': loc['id'],
                            'attributes': attrs,
                        }
                    },
                )
            updated_locales.append(locale)

    return {'copyright': copyright_text, 'updated_locales': updated_locales}


def set_review_details(
    api,
    version_id,
    notes=REVIEW_NOTES,
    contact_email=DEFAULT_CONTACT_EMAIL,
    contact_first_name=None,
    contact_last_name=None,
    contact_phone=None,
):
    existing = None
    try:
        resp = api.call(f'appStoreVersions/{version_id}/appStoreReviewDetail')
        existing = resp.get('data')
    except RuntimeError as error:
        if not _is_http_status(error, 404):
            raise

    attrs = {
        'notes': notes,
        'demoAccountRequired': False,
    }
    if existing:
        existing_attrs = existing.get('attributes') or {}
        first = existing_attrs.get('contactFirstName') or contact_first_name
        last = existing_attrs.get('contactLastName') or contact_last_name
        phone = existing_attrs.get('contactPhone') or contact_phone
        email = existing_attrs.get('contactEmail') or contact_email
        if first:
            attrs['contactFirstName'] = first
        if last:
            attrs['contactLastName'] = last
        if phone:
            attrs['contactPhone'] = phone
        if email:
            attrs['contactEmail'] = email
        api.call(
            f"appStoreReviewDetails/{existing['id']}",
            'PATCH',
            {'data': {'type': 'appStoreReviewDetails', 'id': existing['id'], 'attributes': attrs}},
        )
        return {'action': 'updated', 'id': existing['id'], 'contactEmail': attrs.get('contactEmail')}

    required = {
        'contactFirstName': (contact_first_name or '').strip(),
        'contactLastName': (contact_last_name or '').strip(),
        'contactPhone': (contact_phone or '').strip(),
        'contactEmail': (contact_email or '').strip(),
    }
    missing = [key for key, value in required.items() if not value]
    if missing:
        return {'action': 'skipped_missing_contact', 'missing': missing}

    attrs.update(required)
    created = api.call(
        'appStoreReviewDetails',
        'POST',
        {
            'data': {
                'type': 'appStoreReviewDetails',
                'attributes': attrs,
                'relationships': {
                    'appStoreVersion': {'data': {'type': 'appStoreVersions', 'id': version_id}},
                },
            }
        },
    )
    return {'action': 'created', 'id': (created.get('data') or {}).get('id'), 'contactEmail': attrs.get('contactEmail')}


def attach_latest_valid_build(api, app_id, version, platform):
    apple_platform = store.platforms()[platform]['apple_platform']
    marketing_version = version['attributes']['versionString']
    build_rel_path = f"appStoreVersions/{version['id']}/relationships/build"

    current_build = api.call(build_rel_path).get('data')
    candidates = api.all(
        store.query(
            'builds',
            **{
                'filter[app]': app_id,
                'filter[processingState]': 'VALID',
                'filter[preReleaseVersion.platform]': apple_platform,
                'filter[preReleaseVersion.version]': marketing_version,
                'sort': '-uploadedDate',
                'limit': '20',
            },
        )
    )
    valid = [b for b in candidates if b.get('attributes', {}).get('expired') is False]
    if not valid:
        if current_build and current_build.get('id'):
            return {'attached': True, 'already_attached': True, 'build_id': current_build['id']}
        return {'attached': False, 'reason': f'no_valid_non_expired_build_for_{apple_platform}_{marketing_version}'}

    latest = valid[0]
    latest_version = latest.get('attributes', {}).get('version')
    if current_build and current_build.get('id') == latest['id']:
        return {'attached': True, 'already_attached': True, 'build_id': latest['id'], 'build_version': latest_version}

    api.call(build_rel_path, 'PATCH', {'data': {'type': 'builds', 'id': latest['id']}})
    after = api.call(build_rel_path).get('data')
    return {
        'attached': bool(after and after.get('id') == latest['id']),
        'already_attached': False,
        'build_id': latest['id'],
        'build_version': latest_version,
    }


def run_setup(
    api,
    *,
    platform='all',
    privacy_url=DEFAULT_PRIVACY_URL,
    support_url=DEFAULT_SUPPORT_URL,
    marketing_url=None,
    contact_email=DEFAULT_CONTACT_EMAIL,
    contact_first_name=None,
    contact_last_name=None,
    contact_phone=None,
    copyright_text=DEFAULT_COPYRIGHT,
):
    targets = store.selected_platforms([platform])
    app = store.find_app(api)
    if not app:
        raise RuntimeError('未找到 YouTubeNewsLive 的 App Store Connect 应用记录')
    app_id = app['id']

    app_info = select_app_info(api, app_id)
    categories = set_categories(api, app_info['id'])
    privacy = set_privacy_urls(api, app_info['id'], privacy_url)
    age_rating = set_age_rating(api, app_info['id'])
    territories = exclude_china_mainland(api, app_id)

    all_versions = api.all(f'apps/{app_id}/appStoreVersions?limit=200')
    platform_results = {}
    for target in targets:
        version = store.select_editable_version(all_versions, target)
        version_details = set_version_details(api, version['id'], copyright_text, support_url, marketing_url)
        review_details = set_review_details(
            api,
            version['id'],
            contact_email=contact_email,
            contact_first_name=contact_first_name,
            contact_last_name=contact_last_name,
            contact_phone=contact_phone,
        )
        build_status = attach_latest_valid_build(api, app_id, version, target)
        platform_results[target] = {
            'version_id': version['id'],
            'version_string': version['attributes'].get('versionString'),
            'version_details': version_details,
            'review_details': review_details,
            'build': build_status,
        }

    result = {
        'app_id': app_id,
        'app_info_id': app_info['id'],
        'categories': categories,
        'privacy': privacy,
        'age_rating': age_rating,
        'territories': territories,
        'platforms': platform_results,
    }
    store.report('store-setup', result)
    store.output('store_setup_app_id', app_id)
    store.output('china_mainland_available', str(territories.get('china_mainland_available')).lower())
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--platform', default='all', choices=['all', 'ios', 'macos', 'visionos'])
    parser.add_argument('--privacy-url', default=(os.environ.get('PRIVACY_POLICY_URL') or '').strip() or DEFAULT_PRIVACY_URL)
    parser.add_argument('--support-url', default=(os.environ.get('SUPPORT_URL') or '').strip() or DEFAULT_SUPPORT_URL)
    parser.add_argument('--marketing-url', default=(os.environ.get('MARKETING_URL') or '').strip() or None)
    parser.add_argument('--contact-email', default=(os.environ.get('REVIEW_CONTACT_EMAIL') or '').strip() or DEFAULT_CONTACT_EMAIL)
    parser.add_argument('--contact-first-name', default=(os.environ.get('REVIEW_CONTACT_FIRST_NAME') or '').strip() or None)
    parser.add_argument('--contact-last-name', default=(os.environ.get('REVIEW_CONTACT_LAST_NAME') or '').strip() or None)
    parser.add_argument('--contact-phone', default=(os.environ.get('REVIEW_CONTACT_PHONE') or '').strip() or None)
    args = parser.parse_args()

    result = run_setup(
        store.AppleAPI(),
        platform=args.platform,
        privacy_url=args.privacy_url,
        support_url=args.support_url,
        marketing_url=args.marketing_url,
        contact_email=args.contact_email,
        contact_first_name=args.contact_first_name,
        contact_last_name=args.contact_last_name,
        contact_phone=args.contact_phone,
    )
    print(json.dumps(result, ensure_ascii=False, indent=2))


if __name__ == '__main__':
    try:
        main()
    except Exception as error:
        print('error: ' + str(error), file=sys.stderr)
        sys.exit(1)

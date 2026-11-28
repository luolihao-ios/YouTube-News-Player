import importlib.util
from pathlib import Path
import unittest
from unittest import mock

ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location('store_setup', ROOT / 'scripts/store_setup.py')
store_setup = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(store_setup)


class FakeAppStoreAPI:
    def __init__(self, *, existing_review_detail=False):
        self.calls = []
        self.existing_review_detail = existing_review_detail
        self.attached_builds = {}
        self.chn_available = True
        self.usa_available = False

    def call(self, path, method='GET', data=None):
        self.calls.append((method, path, data))
        if method == 'GET' and path.startswith('apps?'):
            return {'data': [{'id': '6830361548', 'type': 'apps', 'attributes': {'bundleId': 'com.luolihao.newslive'}}]}
        if method == 'GET' and path.startswith('apps/6830361548/appInfos'):
            return {'data': [{'id': 'info-1', 'attributes': {'appStoreState': 'PREPARE_FOR_SUBMISSION'}}]}
        if method == 'GET' and path.startswith('appInfos/info-1/appInfoLocalizations'):
            return {
                'data': [
                    {'id': 'loc-en', 'attributes': {'locale': 'en-US', 'privacyPolicyUrl': None}},
                    {'id': 'loc-zh-hans', 'attributes': {'locale': 'zh-Hans', 'privacyPolicyUrl': 'https://old.test'}},
                ]
            }
        if method == 'GET' and path == 'appInfos/info-1/ageRatingDeclaration':
            return {
                'data': {
                    'id': 'age-1',
                    'attributes': {
                        'alcoholTobaccoOrDrugUseOrReferences': 'INFREQUENT_OR_MILD',
                        'gambling': False,
                        'lootBox': True,
                        'unrestrictedWebAccess': True,
                        'seventeenPlus': False,
                    },
                }
            }
        if method == 'GET' and 'territoryAvailabilities' in path:
            return {
                'data': [
                    {
                        'id': 'ta-chn',
                        'attributes': {'available': self.chn_available},
                        'relationships': {'territory': {'data': {'id': 'CHN', 'type': 'territories'}}},
                    },
                    {
                        'id': 'ta-usa',
                        'attributes': {'available': self.usa_available},
                        'relationships': {'territory': {'data': {'id': 'USA', 'type': 'territories'}}},
                    },
                    {
                        'id': 'ta-twn',
                        'attributes': {'available': True},
                        'relationships': {'territory': {'data': {'id': 'TWN', 'type': 'territories'}}},
                    },
                ]
            }
        if method == 'PATCH' and path.endswith('/territoryAvailabilities/ta-chn'):
            self.chn_available = data['data']['attributes']['available']
            return {'data': {'id': 'ta-chn'}}
        if method == 'PATCH' and path.endswith('/territoryAvailabilities/ta-usa'):
            self.usa_available = data['data']['attributes']['available']
            return {'data': {'id': 'ta-usa'}}
        if method == 'GET' and path.startswith('apps/6830361548/appStoreVersions'):
            return {
                'data': [
                    {'id': 'ver-ios', 'attributes': {'platform': 'IOS', 'appStoreState': 'PREPARE_FOR_SUBMISSION', 'versionString': '1.0'}},
                    {'id': 'ver-mac', 'attributes': {'platform': 'MAC_OS', 'appStoreState': 'PREPARE_FOR_SUBMISSION', 'versionString': '1.0'}},
                    {'id': 'ver-vis', 'attributes': {'platform': 'VISION_OS', 'appStoreState': 'PREPARE_FOR_SUBMISSION', 'versionString': '1.0'}},
                ]
            }
        if method == 'GET' and path.endswith('/appStoreVersionLocalizations?limit=50'):
            return {
                'data': [
                    {'id': 'vloc-en', 'attributes': {'locale': 'en-US', 'supportUrl': None}},
                    {'id': 'vloc-zh', 'attributes': {'locale': 'zh-Hans', 'supportUrl': 'https://old.test'}},
                    {'id': 'vloc-tw', 'attributes': {'locale': 'zh-Hant', 'supportUrl': 'https://youtube-news-live-feed.luolihao1234.workers.dev/support'}},
                ]
            }
        if method == 'GET' and path.endswith('/appStoreReviewDetail'):
            if not self.existing_review_detail:
                raise RuntimeError('Apple API HTTP 404: [{"status":"404","code":"NOT_FOUND"}]')
            return {
                'data': {
                    'id': 'rev-1',
                    'attributes': {'contactFirstName': 'Lihao', 'contactEmail': 'luolihao1234@gmail.com'},
                }
            }
        if method == 'GET' and path.endswith('/relationships/build'):
            version_id = path.split('/')[1]
            return {'data': self.attached_builds.get(version_id)}
        if method == 'GET' and path.startswith('builds?'):
            if 'IOS' in path:
                return {'data': [{'id': 'build-ios-14', 'attributes': {'version': '14', 'expired': False}}]}
            return {'data': []}
        if method == 'PATCH' and path.endswith('/relationships/build'):
            version_id = path.split('/')[1]
            self.attached_builds[version_id] = data['data']
            return {}
        return {'data': {'id': 'created-1'}}

    def all(self, path):
        return self.call(path, 'GET').get('data', [])


class StoreSetupTests(unittest.TestCase):
    def test_run_setup_configures_categories_privacy_non_china_age_review_and_builds(self):
        api = FakeAppStoreAPI()
        with mock.patch.object(store_setup.store, 'report') as report_mock:
            result = store_setup.run_setup(api, platform='all')
        report_mock.assert_called_once()
        self.assertEqual(report_mock.call_args[0][0], 'store-setup')

        self.assertEqual(result['categories'], {'primaryCategory': 'NEWS', 'secondaryCategory': 'REFERENCE'})
        self.assertEqual(result['territories']['china_mainland_available'], False)
        self.assertEqual(result['territories']['enabled_count'], 2)
        self.assertEqual(result['territories']['disabled_count'], 1)
        self.assertEqual(set(result['age_rating']['patched_fields']), {'alcoholTobaccoOrDrugUseOrReferences', 'lootBox', 'unrestrictedWebAccess'})
        self.assertTrue(result['platforms']['ios']['build']['attached'])
        self.assertEqual(result['platforms']['ios']['build']['build_id'], 'build-ios-14')
        self.assertFalse(result['platforms']['macos']['build']['attached'])

        # Ensure zh-Hant appInfoLocalization was created with privacy URL and existing locales were patched
        post_locs = [c for c in api.calls if c[0] == 'POST' and c[1] == 'appInfoLocalizations']
        self.assertEqual(len(post_locs), 1)
        self.assertEqual(post_locs[0][2]['data']['attributes']['locale'], 'zh-Hant')

        # Ensure territoryAvailabilities GET passed include=territory
        ta_gets = [c for c in api.calls if c[0] == 'GET' and 'territoryAvailabilities' in c[1]]
        self.assertTrue(ta_gets)
        self.assertIn('include=territory', ta_gets[0][1])

        # Ensure review detail skipped cleanly when contact name/phone absent
        self.assertEqual(result['platforms']['ios']['review_details']['action'], 'skipped_missing_contact')
        self.assertIn('contactPhone', result['platforms']['ios']['review_details']['missing'])

        # Ensure CHN was explicitly patched to available=False and USA to available=True
        chn_patch = [c for c in api.calls if c[0] == 'PATCH' and c[1].endswith('/ta-chn')]
        self.assertEqual(len(chn_patch), 1)
        self.assertIs(chn_patch[0][2]['data']['attributes']['available'], False)
        usa_patch = [c for c in api.calls if c[0] == 'PATCH' and c[1].endswith('/ta-usa')]
        self.assertEqual(len(usa_patch), 1)
        self.assertIs(usa_patch[0][2]['data']['attributes']['available'], True)

    def test_existing_review_detail_is_patched_preserving_contact(self):
        api = FakeAppStoreAPI(existing_review_detail=True)
        with mock.patch.object(store_setup.store, 'report'):
            result = store_setup.run_setup(api, platform='ios')
        self.assertEqual(result['platforms']['ios']['review_details']['action'], 'updated')
        patches = [c for c in api.calls if c[0] == 'PATCH' and c[1] == 'appStoreReviewDetails/rev-1']
        self.assertEqual(len(patches), 1)
        self.assertEqual(patches[0][2]['data']['attributes']['contactFirstName'], 'Lihao')


if __name__ == '__main__':
    unittest.main()

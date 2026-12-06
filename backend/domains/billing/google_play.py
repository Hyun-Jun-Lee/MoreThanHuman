"""Google API만 신뢰하는 일회성 구매 검증·소비 경계예요."""
from dataclasses import dataclass
from urllib.parse import quote

import httpx
from google.auth.transport.requests import Request
from google.oauth2 import service_account, id_token

from config import Settings
from domains.billing.products import PRODUCTS


class PlayConfigurationError(RuntimeError):
    pass


class PlayUnavailable(RuntimeError):
    pass


class PlayVerificationError(ValueError):
    pass


@dataclass(frozen=True)
class PlayPurchase:
    product: str
    account: str
    state: str
    consumed: bool
    refunded: bool
    test: bool = False


def decode_purchase(data: dict) -> PlayPurchase:
    try:
        items = data['productLineItem']
        if len(items) != 1:
            raise ValueError('one item required')
        item = items[0]
        offer = item['productOfferDetails']
        state = data['purchaseStateContext']['purchaseState']
        account = data['obfuscatedExternalAccountId']
        if (item['productId'] not in PRODUCTS or offer.get('quantity') != 1
                or not isinstance(account, str) or not account
                or state not in {'PURCHASED', 'PENDING', 'CANCELLED'}
                or 'rentOfferDetails' in offer or 'preorderOfferDetails' in offer):
            raise ValueError('unsupported purchase')
        return PlayPurchase(item['productId'], account, state,
            offer.get('consumptionState') == 'CONSUMPTION_STATE_CONSUMED',
            offer.get('refundableQuantity') == 0,
            'testPurchaseContext' in data)
    except (KeyError, TypeError, ValueError, IndexError, AttributeError) as exc:
        raise PlayVerificationError('지원하지 않는 Google Play 구매예요') from exc


class GooglePlayGateway:
    def __init__(self, settings: Settings):
        if not settings.google_play_credentials_file or not settings.google_play_package_name:
            raise PlayConfigurationError('Google Play credentials are missing')
        try:
            self.credentials = service_account.Credentials.from_service_account_file(
                settings.google_play_credentials_file,
                scopes=['https://www.googleapis.com/auth/androidpublisher'])
        except (OSError, ValueError) as exc:
            raise PlayConfigurationError('Google Play credentials are invalid') from exc
        self.package = settings.google_play_package_name
        self.base = 'https://androidpublisher.googleapis.com/androidpublisher/v3/applications/' + quote(self.package, safe='')

    def _request(self, method: str, path: str, params=None):
        try:
            if not self.credentials.valid:
                self.credentials.refresh(Request())
            with httpx.Client(timeout=20) as client:
                response = client.request(method, self.base + path, params=params,
                    headers={'Authorization': f'Bearer {self.credentials.token}'})
            if response.status_code in {400, 404, 410}:
                raise PlayVerificationError('Google Play 구매를 확인할 수 없어요')
            if not response.is_success:
                raise PlayUnavailable('Google Play is unavailable')
            return response.json() if response.content else {}
        except (httpx.HTTPError, ValueError) as exc:
            if isinstance(exc, PlayVerificationError):
                raise
            raise PlayUnavailable('Google Play is unavailable') from exc
        except Exception as exc:
            if isinstance(exc, PlayUnavailable):
                raise
            raise PlayUnavailable('Google Play authorization is unavailable') from exc

    def lookup(self, token: str) -> PlayPurchase:
        return decode_purchase(self._request('GET', '/purchases/productsv2/tokens/' + quote(token, safe='')))

    def consume(self, token: str, product: str) -> None:
        self._request('POST', '/purchases/products/' + quote(product, safe='') + '/tokens/' + quote(token, safe='') + ':consume')

    def voided(self, start_ms: int, end_ms: int):
        params = {'startTime': start_ms, 'endTime': end_ms, 'type': 0, 'maxResults': 1000}
        while True:
            data = self._request('GET', '/purchases/voidedpurchases', params)
            yield from data.get('voidedPurchases', [])
            token = data.get('tokenPagination', {}).get('nextPageToken')
            if not token:
                break
            params['token'] = token


def verify_push_authorization(authorization: str, settings: Settings) -> None:
    if not settings.google_play_pubsub_audience or not settings.google_play_pubsub_service_account:
        raise PlayConfigurationError('Pub/Sub identity is not configured')
    if not authorization.startswith('Bearer '):
        raise PlayVerificationError('Missing Pub/Sub identity')
    try:
        claims = id_token.verify_oauth2_token(authorization[7:], Request(), settings.google_play_pubsub_audience)
    except Exception as exc:
        raise PlayVerificationError('Invalid Pub/Sub identity') from exc
    if claims.get('email') != settings.google_play_pubsub_service_account or claims.get('email_verified') is not True:
        raise PlayVerificationError('Unexpected Pub/Sub identity')

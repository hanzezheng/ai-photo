import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yipai/data/api_client.dart';
import 'package:yipai/state/app_state.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('失效 token 在 401 后被清除', () async {
    SharedPreferences.setMockInitialValues({'token': 'stale-token', 'display_name': '旧访客'});
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        apiProvider.overrideWith((ref) => _StatusApi(ref.watch(sharedPreferencesProvider), 401, '登录已失效')),
      ],
    );
    addTearDown(container.dispose);

    expect(container.read(accountProvider).token, 'stale-token');
    await container.read(accountProvider.notifier).refresh();

    expect(prefs.getString('token'), isNull);
    expect(prefs.getString('display_name'), isNull);
    expect(container.read(accountProvider).token, isNull);
  });

  test('非 401 错误保留已有 token', () async {
    SharedPreferences.setMockInitialValues({'token': 'keep-me', 'display_name': '访客'});
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        apiProvider.overrideWith((ref) => _StatusApi(ref.watch(sharedPreferencesProvider), 503, '服务繁忙')),
      ],
    );
    addTearDown(container.dispose);

    await container.read(accountProvider.notifier).refresh();

    expect(prefs.getString('token'), 'keep-me');
    expect(container.read(accountProvider).token, 'keep-me');
  });

  test('过期响应不会清掉之后写入的新 token', () async {
    SharedPreferences.setMockInitialValues({'token': 'stale-token', 'display_name': '旧访客'});
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        apiProvider.overrideWith((ref) => _StatusApi(ref.watch(sharedPreferencesProvider), 401, '登录已失效')),
      ],
    );
    addTearDown(container.dispose);

    container.read(accountProvider);
    await prefs.setString('token', 'fresh-token');
    await container.read(accountProvider.notifier).clearExpiredToken('stale-token');

    expect(prefs.getString('token'), 'fresh-token');
  });
}

class _StatusApi extends ApiClient {
  _StatusApi(super.prefs, this.status, this.message);

  final int status;
  final String message;

  @override
  Future<Map<String, dynamic>> me() async => throw ApiException(message, status);
}

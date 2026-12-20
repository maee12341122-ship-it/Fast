import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lughz/src/services/in_app_notification_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    InAppNotificationService.unreadCountNotifier.value = 0;
  });

  test('local inbox counts unread items and marks them as read', () async {
    await InAppNotificationService.add(
      id: 'test:one',
      title: 'أحسنت',
      body: 'أكملت مرحلة جديدة',
    );

    expect(await InAppNotificationService.unreadCount(), 1);
    expect(InAppNotificationService.unreadCountNotifier.value, 1);
    await InAppNotificationService.markRead('test:one');
    expect(await InAppNotificationService.unreadCount(), 0);
    expect(InAppNotificationService.unreadCountNotifier.value, 0);
  });

  test('adding the same event twice does not duplicate it', () async {
    for (var i = 0; i < 2; i++) {
      await InAppNotificationService.add(
        id: 'level:L001',
        title: 'أحسنت',
        body: 'مرحلة مكتملة',
      );
    }

    expect((await InAppNotificationService.all()).length, 1);
  });

  test('mark all read clears the unread count', () async {
    await InAppNotificationService.add(
      id: 'test:one',
      title: 'الإنجاز الأول',
      body: 'تقدم جيد',
    );
    await InAppNotificationService.add(
      id: 'test:two',
      title: 'الإنجاز الثاني',
      body: 'واصل التقدم',
    );

    await InAppNotificationService.markAllRead();
    expect(await InAppNotificationService.unreadCount(), 0);
    expect(InAppNotificationService.unreadCountNotifier.value, 0);
  });
}

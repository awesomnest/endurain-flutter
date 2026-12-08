import 'package:endurain/features/notifications/models/notification_models.dart';
import 'package:endurain/features/notifications/services/notifications_service.dart';
import 'package:endurain/shared/state/safe_notifier.dart';

/// Controller for paginated notifications, unread badge count, and optimistic
/// mark-read / delete actions.
class NotificationsController extends SafeNotifier {
  NotificationsController({required NotificationsService service})
    : _service = service;

  final NotificationsService _service;

  List<AppNotification> _items = const <AppNotification>[];
  String? _nextCursor;
  bool _unreadOnly = false;
  int _unreadCount = 0;
  bool _isLoading = false;
  bool _isLoadingMore = false;
  Object? _error;

  List<AppNotification> get items => _items;
  bool get hasMore => _nextCursor != null && _nextCursor!.isNotEmpty;
  bool get unreadOnly => _unreadOnly;
  int get unreadCount => _unreadCount;
  bool get isLoading => _isLoading;
  bool get isLoadingMore => _isLoadingMore;
  Object? get error => _error;

  Future<void> refresh() async {
    _isLoading = true;
    _error = null;
    notify();
    try {
      final results = await Future.wait<Object>([
        _service.listNotifications(unreadOnly: _unreadOnly),
        _service.getUnreadCount(),
      ]);
      final page = results[0] as NotificationPage;
      _items = page.items;
      _nextCursor = page.nextCursor;
      _unreadCount = results[1] as int;
    } catch (error) {
      _error = error;
    } finally {
      _isLoading = false;
      notify();
    }
  }

  Future<void> loadMore() async {
    if (_isLoadingMore || _isLoading || !hasMore) return;
    _isLoadingMore = true;
    notify();
    try {
      final page = await _service.listNotifications(
        cursor: _nextCursor,
        unreadOnly: _unreadOnly,
      );
      final existingIds = {for (final n in _items) n.id};
      _items = [
        ..._items,
        for (final item in page.items)
          if (!existingIds.contains(item.id)) item,
      ];
      _nextCursor = page.nextCursor;
    } catch (error) {
      _error = error;
    } finally {
      _isLoadingMore = false;
      notify();
    }
  }

  Future<void> setUnreadOnly(bool value) async {
    if (_unreadOnly == value) return;
    _unreadOnly = value;
    _nextCursor = null;
    notify();
    await refresh();
  }

  Future<void> markRead(AppNotification notification) async {
    if (notification.read) return;
    final previousItems = _items;
    final previousCount = _unreadCount;

    _items = _unreadOnly
        ? _items.where((item) => item.id != notification.id).toList()
        : [
            for (final item in _items)
              if (item.id == notification.id)
                item.copyWith(read: true)
              else
                item,
          ];
    _unreadCount = (_unreadCount - 1).clamp(0, 1 << 30);
    notify();

    try {
      await _service.markRead(notification.id);
    } catch (error) {
      _items = previousItems;
      _unreadCount = previousCount;
      _error = error;
      notify();
    }
  }

  Future<void> markAllRead() async {
    if (_unreadCount == 0 && _items.every((n) => n.read)) return;
    final previousItems = _items;
    final previousCount = _unreadCount;

    _items = _unreadOnly
        ? const <AppNotification>[]
        : [for (final item in _items) item.copyWith(read: true)];
    _unreadCount = 0;
    notify();

    try {
      await _service.markAllRead();
    } catch (error) {
      _items = previousItems;
      _unreadCount = previousCount;
      _error = error;
      notify();
    }
  }

  Future<void> deleteNotification(AppNotification notification) async {
    final previousItems = _items;
    final previousCount = _unreadCount;

    _items = _items.where((item) => item.id != notification.id).toList();
    if (!notification.read) {
      _unreadCount = (_unreadCount - 1).clamp(0, 1 << 30);
    }
    notify();

    try {
      await _service.deleteNotification(notification.id);
    } catch (error) {
      _items = previousItems;
      _unreadCount = previousCount;
      _error = error;
      notify();
    }
  }
}

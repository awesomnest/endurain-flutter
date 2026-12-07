import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/core/theme/app_theme_tokens.dart';
import 'package:endurain/core/utils/platform_utils.dart';
import 'package:material_ui/material_ui.dart';

class AdaptiveTab {
  const AdaptiveTab({
    required this.routeName,
    required this.label,
    required this.materialIcon,
    required this.cupertinoIcon,
    required this.builder,
  });

  final String routeName;
  final String label;
  final IconData materialIcon;
  final IconData cupertinoIcon;
  final WidgetBuilder builder;
}

/// Center action button hosted by [AdaptiveBottomNavigation] (for example,
/// launching the live ride recording map from the bottom center).
class AdaptiveCenterAction {
  const AdaptiveCenterAction({
    required this.tooltip,
    required this.materialIcon,
    required this.cupertinoIcon,
    required this.onPressed,
    this.isActive = false,
  });

  final String tooltip;
  final IconData materialIcon;
  final IconData cupertinoIcon;
  final VoidCallback onPressed;
  final bool isActive;
}

class AdaptiveBottomNavigation extends StatefulWidget {
  const AdaptiveBottomNavigation({
    super.key,
    required this.tabs,
    this.centerAction,
    this.onTabChanged,
  });

  final List<AdaptiveTab> tabs;

  /// Optional prominent center action (center-docked FAB on Material; centered
  /// floating action pill above the tab bar on Apple platforms).
  final AdaptiveCenterAction? centerAction;

  /// Called with the [AdaptiveTab.routeName] of a newly selected tab.
  final ValueChanged<String>? onTabChanged;

  @override
  State<AdaptiveBottomNavigation> createState() =>
      _AdaptiveBottomNavigationState();
}

class _AdaptiveBottomNavigationState extends State<AdaptiveBottomNavigation> {
  int _currentIndex = 0;

  void _select(int index) {
    if (index == _currentIndex) {
      return;
    }
    setState(() {
      _currentIndex = index;
    });
    widget.onTabChanged?.call(widget.tabs[index].routeName);
  }

  @override
  Widget build(BuildContext context) {
    final centerAction = widget.centerAction;

    if (PlatformUtils.isApplePlatform) {
      final scaffold = CupertinoTabScaffold(
        tabBar: CupertinoTabBar(
          height: UIConstants.tabBarHeight,
          // The scaffold switches tabs itself and then calls this.
          onTap: _select,
          items: [
            for (final tab in widget.tabs)
              BottomNavigationBarItem(
                icon: Padding(
                  padding: const EdgeInsets.only(top: UIConstants.paddingSmall),
                  child: Icon(tab.cupertinoIcon),
                ),
                label: tab.label,
              ),
          ],
        ),
        tabBuilder: (context, index) {
          return CupertinoTabView(
            builder: (context) => widget.tabs[index].builder(context),
          );
        },
      );
      if (centerAction == null) {
        return scaffold;
      }
      return Stack(
        children: [
          scaffold,
          Positioned(
            left: 0,
            right: 0,
            bottom:
                UIConstants.tabBarHeight +
                MediaQuery.paddingOf(context).bottom +
                10,
            child: Center(child: _CenterActionButton(action: centerAction)),
          ),
        ],
      );
    }

    final body = IndexedStack(
      index: _currentIndex,
      children: [
        for (final tab in widget.tabs)
          KeyedSubtree(
            key: PageStorageKey(tab.routeName),
            child: tab.builder(context),
          ),
      ],
    );

    if (centerAction == null) {
      return Scaffold(
        body: body,
        bottomNavigationBar: BottomNavigationBar(
          currentIndex: _currentIndex,
          onTap: _select,
          items: [
            for (final tab in widget.tabs)
              BottomNavigationBarItem(
                icon: Icon(tab.materialIcon),
                label: tab.label,
              ),
          ],
        ),
      );
    }

    final splitIndex = widget.tabs.length ~/ 2;
    return Scaffold(
      body: body,
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
      floatingActionButton: _CenterActionButton(action: centerAction),
      bottomNavigationBar: BottomAppBar(
        shape: const CircularNotchedRectangle(),
        notchMargin: 8,
        padding: EdgeInsets.zero,
        height: 64,
        child: Row(
          children: [
            for (var i = 0; i < splitIndex; i++)
              Expanded(
                child: _NotchedBarItem(
                  tab: widget.tabs[i],
                  selected: _currentIndex == i,
                  onTap: () => _select(i),
                ),
              ),
            const SizedBox(width: 64),
            for (var i = splitIndex; i < widget.tabs.length; i++)
              Expanded(
                child: _NotchedBarItem(
                  tab: widget.tabs[i],
                  selected: _currentIndex == i,
                  onTap: () => _select(i),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _CenterActionButton extends StatelessWidget {
  const _CenterActionButton({required this.action});

  final AdaptiveCenterAction action;

  @override
  Widget build(BuildContext context) {
    final iconData = PlatformUtils.isApplePlatform
        ? action.cupertinoIcon
        : action.materialIcon;

    return Semantics(
      button: true,
      label: action.tooltip,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          FloatingActionButton(
            heroTag: 'center_record_fab',
            onPressed: action.onPressed,
            tooltip: action.tooltip,
            shape: const CircleBorder(),
            backgroundColor: AppThemeTokens.brandYellow,
            foregroundColor: AppThemeTokens.brandMid,
            elevation: 4,
            child: Icon(iconData, size: 28),
          ),
          if (action.isActive)
            Positioned(
              top: 2,
              right: 2,
              child: Container(
                width: 14,
                height: 14,
                decoration: BoxDecoration(
                  color: AppThemeTokens.brandPink,
                  shape: BoxShape.circle,
                  border: Border.all(color: AppThemeTokens.brandMid, width: 2),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _NotchedBarItem extends StatelessWidget {
  const _NotchedBarItem({
    required this.tab,
    required this.selected,
    required this.onTap,
  });

  final AdaptiveTab tab;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final activeColor = isDark
        ? AppThemeTokens.brandYellow
        : theme.colorScheme.primary;
    final inactiveColor = theme.colorScheme.onSurfaceVariant;
    final color = selected ? activeColor : inactiveColor;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(tab.materialIcon, color: color, size: 22),
            const SizedBox(height: 2),
            Text(
              tab.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: color,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

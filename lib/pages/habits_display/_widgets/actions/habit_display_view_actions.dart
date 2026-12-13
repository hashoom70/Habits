// Copyright 2026 Fries_I23
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0

import 'package:adaptive_actions/cupertino.dart';
import 'package:adaptive_actions/material.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mhabit_adaptive_ui/mhabit_adaptive_ui.dart';

import '../../../../extensions/adaptive_navigation_context_extensions.dart';
import '../../../../l10n/localizations.dart';
import '../../../../widgets/app_bar_action_budget.dart';
import '../../../common/widgets.dart';
import 'habit_display_options_actions.dart';

sealed class HabitDisplayViewAction {
  const HabitDisplayViewAction();
}

final class HabitDisplayViewSelectAction extends HabitDisplayViewAction {
  const HabitDisplayViewSelectAction();
}

final class HabitDisplayViewOpenSettingsAction extends HabitDisplayViewAction {
  const HabitDisplayViewOpenSettingsAction();
}

final class HabitDisplayViewStatisticsAction extends HabitDisplayViewAction {
  const HabitDisplayViewStatisticsAction();
}

final class HabitDisplayViewTableAction extends HabitDisplayViewAction {
  const HabitDisplayViewTableAction();
}

final class HabitDisplayViewFontSizeAction extends HabitDisplayViewAction {
  const HabitDisplayViewFontSizeAction();
}

final class HabitDisplayViewGroupingAction extends HabitDisplayViewAction {
  const HabitDisplayViewGroupingAction();
}

final class HabitDisplayViewOptionAction extends HabitDisplayViewAction
    implements HabitDisplayOptionPayload {
  const HabitDisplayViewOptionAction(this.intent);

  @override
  final HabitDisplayPayloadOptionIntent intent;
}

final _selectId = ActionId('habits.view.select');
final _openSettingsId = ActionId('habits.view.open-settings');
final _statisticsId = ActionId('habits.view.statistics');
final _tableId = ActionId('habits.view.table');
final _fontSizeId = ActionId('habits.view.fontSize');
final _groupingId = ActionId('habits.view.grouping');

final class HabitDisplayViewAppBarConfig {
  const HabitDisplayViewAppBarConfig({
    this.onInfo,
    this.onOpenSettings,
    this.onSelect,
    this.onOpenTable,
    this.onOpenFontSize,
    this.onToggleGrouping,
    this.groupingEnabled = false,
    this.config = const HabitDisplayConfig(),
    this.callbacks = const HabitDisplayOptionsCallbacks(),
  });

  final VoidCallback? onInfo;
  final VoidCallback? onOpenSettings;
  final VoidCallback? onSelect;
  final VoidCallback? onOpenTable;
  final VoidCallback? onOpenFontSize;
  final VoidCallback? onToggleGrouping;
  final bool groupingEnabled;
  final HabitDisplayConfig config;
  final HabitDisplayOptionsCallbacks callbacks;
}

final class HabitDisplayViewActionsData {
  const HabitDisplayViewActionsData({
    required this.collection,
    required this.onInvoke,
    required this.primaryCapacity,
    required this.maxPrimaryActions,
    required this.material,
    required this.apple,
  });

  final ActionCollection<HabitDisplayViewAction> collection;
  final AdaptiveAppBarActionCallback<HabitDisplayViewAction> onInvoke;
  final double primaryCapacity;
  final int maxPrimaryActions;
  final MaterialAppBarActionsConfig<HabitDisplayViewAction> material;
  final CupertinoAppBarActionsConfig<HabitDisplayViewAction> apple;
}

typedef HabitDisplayViewActionsBuilder = Widget Function(
  BuildContext context,
  HabitDisplayViewActionsData data,
);

class HabitDisplayViewActions extends StatelessWidget {
  const HabitDisplayViewActions({
    super.key,
    required this.config,
    required this.builder,
    this.showSelectAction,
  });

  final HabitDisplayViewAppBarConfig config;
  final HabitDisplayViewActionsBuilder builder;
  final bool? showSelectAction;

  @override
  Widget build(BuildContext context) {
    final style = AdaptiveStyle.of(context);
    final filterPlacementPolicy = switch (style) {
      AdaptiveStyle.material => null,
      AdaptiveStyle.apple => ActionPlacementPolicy(
        placement: ActionPlacement.pinned,
      ),
    };
    return HabitDisplayOptionsActions<HabitDisplayViewAction>(
      config: config.config,
      callbacks: config.callbacks,
      payloadFor: HabitDisplayViewOptionAction.new,
      filterPlacementPolicy: filterPlacementPolicy,
      groupPlacementPolicy: ActionPlacementPolicy(
        placement: ActionPlacement.overflowOnly,
      ),
      builder: (context, displayOptionActions) {
        final collection = switch (style) {
          AdaptiveStyle.material => _buildMaterialCollection(
            context,
            displayOptionActions,
          ),
          AdaptiveStyle.apple => _buildAppleCollection(
            context,
            displayOptionActions,
          ),
        };
        return _buildActions(context, displayOptionActions, collection);
      },
    );
  }

  ActionCollection<HabitDisplayViewAction> _buildMaterialCollection(
    BuildContext context,
    HabitDisplayOptionsActionsData<HabitDisplayViewAction> displayOptionActions,
  ) {
    final l10n = L10n.of(context)!;
    final selectAction = _buildSelectAction(
      context,
      l10n,
      retentionPriority: PrimaryRetentionPriority.high,
    );
    final settingsAction = _buildSettingsAction(context, l10n);
    return ActionCollection<HabitDisplayViewAction>(
      roots: [
        ?selectAction,
        ?displayOptionActions.sortAction,
        ?displayOptionActions.filterAction,
        ?displayOptionActions.groupAction,
        _buildTableAction(l10n),
        _buildGroupingAction(l10n),
        _buildFontSizeAction(l10n),
        _buildStatisticsAction(l10n),
        ?displayOptionActions.themeAction,
        ?settingsAction,
      ],
    );
  }

  ActionCollection<HabitDisplayViewAction> _buildAppleCollection(
    BuildContext context,
    HabitDisplayOptionsActionsData<HabitDisplayViewAction> displayOptionActions,
  ) {
    final l10n = L10n.of(context)!;
    final selectAction = _buildSelectAction(
      context,
      l10n,
      retentionPriority: PrimaryRetentionPriority.normal,
    );
    final settingsAction = _buildSettingsAction(context, l10n);
    return ActionCollection<HabitDisplayViewAction>(
      roots: [
        ?selectAction,
        ?displayOptionActions.sortAction,
        ?displayOptionActions.groupAction,
        _buildTableAction(l10n),
        _buildGroupingAction(l10n),
        _buildFontSizeAction(l10n),
        _buildStatisticsAction(l10n),
        if (context.showsAppleAuxiliaryActionsInAppBar)
          ?displayOptionActions.themeAction,
        ?settingsAction,
        ?displayOptionActions.filterAction,
      ],
    );
  }

  AdaptiveAction<HabitDisplayViewAction>? _buildSelectAction(
    BuildContext context,
    L10n l10n, {
    required PrimaryRetentionPriority retentionPriority,
  }) {
    final effectiveShowSelectAction =
        showSelectAction ??
        DeviceContext.of(context).platform != TargetPlatform.android;
    if (!effectiveShowSelectAction) return null;
    return AdaptiveAction.action(
      id: _selectId,
      metadata: ActionMetadata(
        label: l10n.habitDisplay_selectButton_label,
        tooltip: l10n.habitDisplay_selectButton_label,
        iconKey: _selectId.value,
      ),
      payload: const HabitDisplayViewSelectAction(),
      isEnabled: config.onSelect != null,
      placementPolicy: ActionPlacementPolicy(
        automaticPreference: AutomaticPlacementPreference(
          retentionPriority: retentionPriority,
        ),
      ),
    );
  }

  AdaptiveAction<HabitDisplayViewAction>? _buildSettingsAction(
    BuildContext context,
    L10n l10n,
  ) {
    if (!context.showsAppleAuxiliaryActionsInAppBar) {
      return null;
    }
    return AdaptiveAction.action(
      id: _openSettingsId,
      metadata: ActionMetadata(
        label: l10n.appSetting_appbar_titleText,
        tooltip: l10n.appSetting_appbar_titleText,
        iconKey: _openSettingsId.value,
      ),
      payload: const HabitDisplayViewOpenSettingsAction(),
      isEnabled: config.onOpenSettings != null,
    );
  }

  AdaptiveAction<HabitDisplayViewAction> _buildGroupingAction(L10n l10n) {
    final fa = l10n.localeName.startsWith('fa');
    final label = config.groupingEnabled
        ? (fa ? 'نمایش تکی عادت‌ها' : 'Show habits individually')
        : (fa ? 'نمایش گروهی عادت‌ها' : 'Show habits grouped');
    return AdaptiveAction.action(
      id: _groupingId,
      metadata: ActionMetadata(
        label: label,
        tooltip: label,
        iconKey: _groupingId.value,
      ),
      payload: const HabitDisplayViewGroupingAction(),
      isEnabled: config.onToggleGrouping != null,
      placementPolicy: ActionPlacementPolicy(
        placement: ActionPlacement.overflowOnly,
      ),
    );
  }

  AdaptiveAction<HabitDisplayViewAction> _buildFontSizeAction(L10n l10n) {
    final label = l10n.localeName.startsWith('fa') ? 'اندازه‌ی فونت' : 'Font size';
    return AdaptiveAction.action(
      id: _fontSizeId,
      metadata: ActionMetadata(
        label: label,
        tooltip: label,
        iconKey: _fontSizeId.value,
      ),
      payload: const HabitDisplayViewFontSizeAction(),
      isEnabled: config.onOpenFontSize != null,
      placementPolicy: ActionPlacementPolicy(
        placement: ActionPlacement.overflowOnly,
      ),
    );
  }

  AdaptiveAction<HabitDisplayViewAction> _buildTableAction(L10n l10n) {
    final label = l10n.localeName.startsWith('fa')
        ? 'جدول عادت‌ها'
        : 'Habit table';
    return AdaptiveAction.action(
      id: _tableId,
      metadata: ActionMetadata(
        label: label,
        tooltip: label,
        iconKey: _tableId.value,
      ),
      payload: const HabitDisplayViewTableAction(),
      isEnabled: config.onOpenTable != null,
      placementPolicy: ActionPlacementPolicy(
        placement: ActionPlacement.overflowOnly,
      ),
    );
  }

  AdaptiveAction<HabitDisplayViewAction> _buildStatisticsAction(L10n l10n) =>
      AdaptiveAction.action(
        id: _statisticsId,
        metadata: ActionMetadata(
          label: l10n.habitDisplay_statisticsAction_label,
          iconKey: _statisticsId.value,
        ),
        payload: const HabitDisplayViewStatisticsAction(),
        isEnabled: config.onInfo != null,
        placementPolicy: ActionPlacementPolicy(
          automaticPreference: AutomaticPlacementPreference(
            retentionPriority: PrimaryRetentionPriority.high,
          ),
        ),
      );

  Widget _buildActions(
    BuildContext context,
    HabitDisplayOptionsActionsData<HabitDisplayViewAction> displayOptionActions,
    ActionCollection<HabitDisplayViewAction> collection,
  ) {
    final primaryCount = collection.roots
        .where(
          (action) =>
              action.placementPolicy.placement == ActionPlacement.pinned ||
              action.placementPolicy.placement == ActionPlacement.automatic,
        )
        .length;
    final needsOverflow = collection.roots.any(
      (action) =>
          action.placementPolicy.placement == ActionPlacement.overflowOnly,
    );
    final budget = AppBarActionBudget.candidates(
      primaryCount: primaryCount,
      maxPrimaryActions: context.hasExpandedAppleSidebar ? 3 : 2,
      hasOverflow: needsOverflow,
    );
    return builder(
      context,
      HabitDisplayViewActionsData(
        collection: collection,
        onInvoke: (context, action) =>
            _onActionInvoked(action, displayOptionActions),
        primaryCapacity: budget.primaryCapacity,
        maxPrimaryActions: budget.maxPrimaryActions!,
        material: MaterialAppBarActionsConfig(
          iconBuilder: (context, action) =>
              _materialIcon(action, displayOptionActions),
          actionButtonBuilder: _materialButton,
          menuBuilderForAction: displayOptionActions.materialMenuForAction,
        ),
        apple: CupertinoAppBarActionsConfig(
          iconBuilder: (context, action) =>
              _appleIcon(action, displayOptionActions),
          actionButtonBuilder: _appleButton,
          menuBuilderForAction: displayOptionActions.appleMenuForAction,
          presentationForAction: _applePresentation,
        ),
      ),
    );
  }

  void _onActionInvoked(
    HabitDisplayViewAction action,
    HabitDisplayOptionsActionsData<HabitDisplayViewAction> displayOptionActions,
  ) {
    switch (action) {
      case HabitDisplayViewSelectAction():
        config.onSelect?.call();
      case HabitDisplayViewOpenSettingsAction():
        config.onOpenSettings?.call();
      case HabitDisplayViewStatisticsAction():
        config.onInfo?.call();
      case HabitDisplayViewTableAction():
        config.onOpenTable?.call();
      case HabitDisplayViewFontSizeAction():
        config.onOpenFontSize?.call();
      case HabitDisplayViewGroupingAction():
        config.onToggleGrouping?.call();
      case HabitDisplayViewOptionAction(:final intent):
        displayOptionActions.onInvoke(intent);
    }
  }

  Widget _materialIcon(
    AdaptiveAction<HabitDisplayViewAction> action,
    HabitDisplayOptionsActionsData<HabitDisplayViewAction> displayOptionActions,
  ) {
    final optionIcon = displayOptionActions.materialIconForAction(action);
    if (optionIcon != null) return optionIcon;
    return switch (action.payload) {
      HabitDisplayViewOptionAction() => const Icon(Icons.more_vert),
      HabitDisplayViewSelectAction() => const Icon(Icons.select_all),
      HabitDisplayViewOpenSettingsAction() => const AppSettingsIcon.material(),
      HabitDisplayViewStatisticsAction() => const Icon(Icons.bar_chart_rounded),
      HabitDisplayViewTableAction() => const Icon(Icons.grid_on_rounded),
      HabitDisplayViewFontSizeAction() => const Icon(Icons.text_fields_rounded),
      HabitDisplayViewGroupingAction() => const Icon(Icons.folder_copy_outlined),
      null => const Icon(Icons.more_vert),
    };
  }

  Widget? _appleIcon(
    AdaptiveAction<HabitDisplayViewAction> action,
    HabitDisplayOptionsActionsData<HabitDisplayViewAction> displayOptionActions,
  ) {
    final optionIcon = displayOptionActions.appleIconForAction(action);
    if (optionIcon != null) return optionIcon;
    return switch (action.payload) {
      HabitDisplayViewOptionAction() => const Icon(CupertinoIcons.ellipsis),
      HabitDisplayViewSelectAction() => null,
      HabitDisplayViewOpenSettingsAction() => const AppSettingsIcon.apple(),
      HabitDisplayViewStatisticsAction() => const Icon(
        CupertinoIcons.chart_bar,
      ),
      HabitDisplayViewTableAction() => const Icon(CupertinoIcons.table),
      HabitDisplayViewFontSizeAction() => const Icon(CupertinoIcons.textformat_size),
      HabitDisplayViewGroupingAction() => const Icon(CupertinoIcons.folder),
      null => const Icon(CupertinoIcons.ellipsis),
    };
  }

  Widget _materialButton(
    BuildContext context,
    AdaptiveAction<HabitDisplayViewAction> action,
    VoidCallback? onPressed,
    MaterialActionButtonDefaultBuilder<HabitDisplayViewAction> defaultBuilder,
  ) {
    final child = defaultBuilder(context, action, onPressed);
    return switch (action.payload) {
      HabitDisplayViewOpenSettingsAction() => AppSettingsButton(
        key: const ValueKey('open-settings-action'),
        tooltip: action.metadata.tooltip,
        onPressed: onPressed,
      ),
      HabitDisplayViewSelectAction() ||
      HabitDisplayViewStatisticsAction() ||
      HabitDisplayViewTableAction() ||
      HabitDisplayViewFontSizeAction() ||
      HabitDisplayViewGroupingAction() ||
      HabitDisplayViewOptionAction() ||
      null => child,
    };
  }

  Widget _appleButton(
    BuildContext context,
    AdaptiveAction<HabitDisplayViewAction> action,
    VoidCallback? onPressed,
    CupertinoActionButtonDefaultBuilder<HabitDisplayViewAction> defaultBuilder,
  ) => switch (action.payload) {
    HabitDisplayViewOpenSettingsAction() => AppSettingsButton(
      key: const ValueKey('open-settings-action'),
      tooltip: action.metadata.tooltip,
      onPressed: onPressed,
    ),
    HabitDisplayViewSelectAction() ||
    HabitDisplayViewStatisticsAction() ||
    HabitDisplayViewTableAction() ||
    HabitDisplayViewFontSizeAction() ||
    HabitDisplayViewGroupingAction() ||
    HabitDisplayViewOptionAction() ||
    null => defaultBuilder(context, action, onPressed),
  };

  CupertinoActionPresentation _applePresentation(
    BuildContext context,
    AdaptiveAction<HabitDisplayViewAction> action,
  ) => switch (action.payload) {
    HabitDisplayViewSelectAction() => CupertinoActionPresentation.extended,
    HabitDisplayViewOpenSettingsAction() ||
    HabitDisplayViewStatisticsAction() ||
    HabitDisplayViewTableAction() ||
    HabitDisplayViewFontSizeAction() ||
    HabitDisplayViewGroupingAction() ||
    HabitDisplayViewOptionAction() ||
    null => CupertinoActionPresentation.iconOnly,
  };
}

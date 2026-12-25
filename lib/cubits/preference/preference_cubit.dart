import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_material_color_picker/flutter_material_color_picker.dart';
import 'package:hacki/config/locator.dart';
import 'package:hacki/extensions/extensions.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/repositories/repositories.dart';
import 'package:hacki/utils/haptic_feedback_utils.dart';
import 'package:material_ui/material_ui.dart';

part 'preference_state.dart';

class PreferenceCubit extends Cubit<PreferenceState> with Loggable {
  /// Creates the initial state and starts loading the remaining preferences.
  ///
  /// Pass [initialTabOrder] at app startup so the saved tabs are available
  /// synchronously. Callers that omit it see the default tabs until [init]
  /// restores the saved order.
  PreferenceCubit({
    PreferenceRepository? preferenceRepository,
    String initialLanguageCode = '',
    TabOrderPreference? initialTabOrder,
  }) : _preferenceRepository =
           preferenceRepository ?? locator.get<PreferenceRepository>(),
       super(
         PreferenceState.init()
             .copyWithPreference(LanguagePreference(val: initialLanguageCode))
             .copyWithPreference(initialTabOrder ?? const TabOrderPreference()),
       ) {
    unawaited(init(loadTabOrder: initialTabOrder == null));
  }

  final PreferenceRepository _preferenceRepository;

  /// Loads saved preferences and emits [Status.success] when loading finishes.
  ///
  /// Set [loadTabOrder] to false to keep the order supplied at construction.
  /// This also preserves any tab edits made while other settings load.
  Future<void> init({bool loadTabOrder = true}) async {
    logInfo('initializing preferences.');
    emit(state.copyWith(status: Status.inProgress));

    const LanguagePreference language = LanguagePreference();
    final String languageCode = await _preferenceRepository
        .initializeLanguagePreference(preferenceKey: language.key);
    emit(state.copyWithPreference(language.copyWith(val: languageCode)));

    if (loadTabOrder) {
      final TabOrderPreference order = await _preferenceRepository
          .initializeTabOrderPreference();
      emit(state.copyWithPreference(order));
    }

    for (final BooleanPreference p
        in Preference.allPreferences.whereType<BooleanPreference>()) {
      await initPreference<bool>(p).then<bool?>((bool? value) {
        final Preference<dynamic> updatedPreference = p.copyWith(val: value);
        emit(state.copyWithPreference(updatedPreference));
        return null;
      });
    }

    for (final IntPreference p
        in Preference.allPreferences.whereType<IntPreference>()) {
      await initPreference<int>(p).then<int?>((int? value) {
        final Preference<dynamic> updatedPreference = p.copyWith(val: value);
        emit(state.copyWithPreference(updatedPreference));
        return null;
      });
    }

    for (final DoublePreference p
        in Preference.allPreferences.whereType<DoublePreference>()) {
      await initPreference<double>(p).then<double?>((double? value) {
        final Preference<dynamic> updatedPreference = p.copyWith(val: value);
        emit(state.copyWithPreference(updatedPreference));
        return null;
      });
    }

    for (final StringPreference p
        in Preference.allPreferences.whereType<StringPreference>()) {
      // Language and tabs have their own migration steps. Reading them
      // again here could overwrite the values chosen at startup.
      if (p is LanguagePreference || p is TabOrderPreference) continue;
      final String? value = await initPreference<String>(p);
      emit(state.copyWithPreference(p.copyWith(val: value)));
    }

    logInfo('preferences initialization completed.');
    emit(state.copyWith(status: Status.success));
  }

  Future<T?> initPreference<T>(Preference<T> preference) async {
    switch (T) {
      case int:
        final int? value = await _preferenceRepository.getInt(preference.key);
        return value as T?;
      case double:
        final double? value = await _preferenceRepository.getDouble(
          preference.key,
        );
        return value as T?;
      case String:
        final String? value = await _preferenceRepository.getString(
          preference.key,
        );
        return value as T?;
      case bool:
        final bool? value = await _preferenceRepository.getBool(preference.key);
        return value as T?;
      default:
        throw UnimplementedError();
    }
  }

  void update<T>(Preference<T> preference) {
    logInfo('updating $preference to ${preference.val}');

    emit(state.copyWithPreference(preference));

    if (preference is EyeCandyPreference && preference.val as bool) {
      unawaited(HapticFeedbackUtils.loadAndPlay());
    }

    switch (preference.val) {
      case int():
        _preferenceRepository.setInt(preference.key, preference.val as int);
      case double():
        _preferenceRepository.setDouble(
          preference.key,
          preference.val as double,
        );
      case String():
        _preferenceRepository.setString(
          preference.key,
          preference.val as String,
        );
      case bool():
        _preferenceRepository.setBool(preference.key, preference.val as bool);
      default:
        throw UnimplementedError();
    }
  }

  void updateItemMenuActions(List<ItemMenuAction> actions) {
    update(
      ItemMenuActionsPreference(
        val: state.itemMenuConfiguration.withOrder(actions).encode(),
      ),
    );
  }

  void setItemMenuActionEnabled(
    ItemMenuAction action, {
    required bool enabled,
  }) {
    update(
      ItemMenuActionsPreference(
        val: state.itemMenuConfiguration
            .withEnabled(action, enabled: enabled)
            .encode(),
      ),
    );
  }

  void resetItemMenuActions() => update(const ItemMenuActionsPreference());

  void restoreDefaultSettings() {
    for (final Preference<dynamic> p in Preference.allPreferences) {
      if (p is DividerPlaceholder) continue;
      update(p);
      emit(state.copyWithPreference(p));
    }
  }

  @override
  String get logIdentifier => 'PreferenceCubit';
}

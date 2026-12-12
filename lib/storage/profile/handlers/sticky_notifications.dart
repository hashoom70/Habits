\
    // Copyright 2026 mhabit fork contributors
    //
    // Licensed under the Apache License, Version 2.0 (the "License");
    // you may not use this file except in compliance with the License.
    // You may obtain a copy of the License at
    //
    //     https://www.apache.org/licenses/LICENSE-2.0
    //
    // Unless required by applicable law or agreed to in writing, software
    // distributed under the License is distributed on an "AS IS" BASIS,
    // WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
    // See the License for the specific language governing permissions and
    // limitations under the License.

    import 'package:shared_preferences/shared_preferences.dart';

    import '../profile_helper.dart';

    /// Stores whether habit reminder notifications should be sticky.
    ///
    /// The key intentionally matches [kStickyNotificationsPrefKey] in
    /// lib/reminders/notification_data.dart so the settings UI and the
    /// background notification isolate read the same preference.
    class StickyNotificationsProfileHandler
        extends ProfileHelperCovertToBoolHandler<bool> {
      const StickyNotificationsProfileHandler(super.pref)
          : super(codec: const _StickyBoolCodec());

      @override
      String get key => 'pref_sticky_notifications';
    }

    /// Identity codec for a boolean SharedPreferences value.
    final class _StickyBoolCodec extends Codec<bool, bool> {
      const _StickyBoolCodec();

      @override
      Converter<bool, bool> get encoder => const _StickyBoolConverter();

      @override
      Converter<bool, bool> get decoder => const _StickyBoolConverter();
    }

    final class _StickyBoolConverter extends Converter<bool, bool> {
      const _StickyBoolConverter();

      @override
      bool convert(bool input) => input;
    }

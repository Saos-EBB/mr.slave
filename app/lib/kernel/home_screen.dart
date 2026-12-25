import 'dart:convert';

import 'package:home_widget/home_widget.dart';

import 'actions.dart';
import 'day.dart';
import 'ui/labels.dart';

const _provider = 'at.saos.miniclaw.TodayWidget';

/// So weit im Voraus, dass das Widget auch stimmt, wenn die App zu bleibt.
const _daysAhead = 14;

/// Offene Einträge pro Tag, fertig beschriftet. Das Widget zeigt nur an.
Future<Map<String, Object?>> homeScreenData(
  EntryActions actions,
  Day today,
) async => {
  for (var i = 0; i < _daysAhead; i++)
    today.addDays(i).iso: [
      for (final o in await actions.occurrencesOn(today.addDays(i)))
        if (!o.done)
          {
            'title': o.entry.title,
            'details': occurrenceDetails(o),
            'done': Uri(
              scheme: 'miniclaw',
              host: 'done',
              queryParameters: {'entry': o.entry.id, 'day': o.day.iso},
            ).toString(),
          },
    ],
};

Future<void> updateHomeScreen(EntryActions actions) async {
  final data = await homeScreenData(actions, Day.today());
  await HomeWidget.saveWidgetData('days', jsonEncode(data));
  await HomeWidget.updateWidget(qualifiedAndroidName: _provider);
}

/// Fragt den Launcher, ob er das Widget auf den Startbildschirm legt.
Future<void> addToHomeScreen() =>
    HomeWidget.requestPinWidget(qualifiedAndroidName: _provider);

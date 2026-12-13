// Sensors: rename a sensor for the map, or hide it from the public
// (researchers still see it).

import 'package:flutter/material.dart';
import 'package:mobile/core/admin/admin_api.dart';
import 'package:mobile/core/utils/format.dart';
import 'package:mobile/l10n/app_localizations.dart';
import 'package:mobile/screens/admin/admin_common.dart';

class SensorsAdminScreen extends StatefulWidget {
  const SensorsAdminScreen({super.key, required this.api});
  final AdminApi api;

  @override
  State<SensorsAdminScreen> createState() => _SensorsAdminScreenState();
}

class _SensorsAdminScreenState extends State<SensorsAdminScreen> {
  final _loader = GlobalKey<AdminLoaderState<List<AdminSensor>>>();
  String _filter = '';

  Future<void> _edit(AdminSensor s) async {
    final t = AppLocalizations.of(context);
    final name = TextEditingController(text: s.displayName ?? '');
    var hidden = s.hidden;
    final save = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: Text('${s.purpleAirName} ${ltr('#${s.index}')}'),
          content: SizedBox(
            width: 420,
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              TextField(
                controller: name,
                decoration: InputDecoration(
                  labelText: t.admDisplayName,
                  helperText: t.admDisplayNameHint,
                  helperMaxLines: 3,
                ),
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: hidden,
                onChanged: (v) => setLocal(() => hidden = v),
                title: Text(t.admHideSensor),
                subtitle: Text(t.admHideSensorHint),
              ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: Text(t.cancel)),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(t.admSave)),
          ],
        ),
      ),
    );
    final newName = name.text.trim();
    name.dispose();
    if (save != true || !mounted) return;
    final ok = await adminAction(
      context,
      (tok) => widget.api.changeSensor(tok, s.index,
          displayName: newName == (s.displayName ?? '') ? null : newName,
          hidden: hidden == s.hidden ? null : hidden),
      done: t.admSaved,
    );
    if (ok) _loader.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return AdminPage(
      title: t.admSensors,
      body: AdminLoader<List<AdminSensor>>(
        key: _loader,
        load: widget.api.sensors,
        builder: (context, sensors, _) {
          final f = _filter.trim().toLowerCase();
          final shown = sensors
              .where((s) => f.isEmpty || s.name.toLowerCase().contains(f) ||
                  s.purpleAirName.toLowerCase().contains(f) || '${s.index}'.contains(f))
              .toList();
          return ListView.builder(
            padding: const EdgeInsets.only(bottom: 24),
            itemCount: shown.length + 1,
            itemBuilder: (context, i) {
              if (i == 0) {
                return Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                  child: TextField(
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.search),
                      hintText: t.resSearchSensors,
                      isDense: true,
                    ),
                    onChanged: (v) => setState(() => _filter = v),
                  ),
                );
              }
              final s = shown[i - 1];
              final renamed = s.displayName != null && s.displayName!.isNotEmpty;
              final last = s.lastReading == null ? t.resNoReadings : t.admLastReading(formatDateTime(context, s.lastReading!));
              return ListTile(
                title: Text('${s.name} ${ltr('#${s.index}')}'),
                subtitle: Text(renamed ? '${t.admPurpleAirName(s.purpleAirName)} · $last' : last),
                trailing: s.hidden ? StatusChip(t.admHidden) : null,
                onTap: () => _edit(s),
              );
            },
          );
        },
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../data/models.dart';
import '../data/repo.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'customer.dart' show AssetRow;
import 'office.dart';

Widget _page(BuildContext context, String title, String sub, List<Widget> children, {Widget? action}) => SafeArea(
      child: ListView(
        padding: EdgeInsets.fromLTRB(isWide(context) ? 32 : 16, isWide(context) ? 28 : 20, isWide(context) ? 32 : 16, 32),
        children: [
          Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.end, spacing: 12, runSpacing: 12, children: [
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: FD.serif(isWide(context) ? 34 : 28)),
              Text(sub, style: FD.ui(14, color: FD.muted)),
            ]),
            ?action,
          ]),
          const SizedBox(height: 20),
          ...children,
        ],
      ),
    );

// Customers & assets
class CustomersScreen extends StatelessWidget {
  const CustomersScreen({super.key});

  @override
  Widget build(BuildContext context) => OfficeShell(
        section: 2,
        child: Live<List<Company>>(
          Repo.i.companies(),
          builder: (context, companies) => _page(context, 'Customers & assets', '${companies.length} accounts', [
            for (final c in companies)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Container(
                  decoration: BoxDecoration(color: FD.card, borderRadius: BorderRadius.circular(18)),
                  child: Theme(
                    data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                    child: ExpansionTile(
                      title: Text(c.name, style: FD.ui(15, weight: FontWeight.w800)),
                      subtitle: Text('${c.kind == 'company' ? 'Company' : 'Individual'}${c.cr == null ? '' : ' · ${c.cr}'}',
                          style: FD.ui(12, color: FD.muted)),
                      childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                      children: [
                        Live<List<Asset>>(
                          Repo.i.assets(c.id),
                          builder: (context, assets) => Column(children: [
                            if (assets.isEmpty) Text('No assets yet', style: FD.ui(13, color: FD.muted)),
                            for (final a in assets)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: Container(
                                  decoration: BoxDecoration(border: Border.all(color: FD.sand), borderRadius: BorderRadius.circular(18)),
                                  child: AssetRow(a),
                                ),
                              ),
                          ]),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ]),
        ),
      );
}

// Drivers & tankers. Staff accounts are created by an admin on the admin web page.
class TeamScreen extends StatelessWidget {
  const TeamScreen({super.key});

  @override
  Widget build(BuildContext context) => OfficeShell(
        section: 3,
        child: Live<List<Tanker>>(
          Repo.i.tankers(),
          builder: (context, tankers) => Live<List<AppUser>>(
            Repo.i.staff(),
            builder: (context, staff) => _page(
              context,
              'Drivers & tankers',
              'Staff accounts are created by an admin on the admin page',
              [
                Text('STAFF', style: FD.label()),
                const SizedBox(height: 8),
                for (final s in staff)
                  Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(color: FD.card, borderRadius: BorderRadius.circular(16)),
                    child: Row(children: [
                      ActorTag(s.role == Role.office ? 'Office' : 'Driver'),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(s.name, style: FD.ui(14, weight: FontWeight.w800)),
                          Text(s.disabled ? '${s.phone} · disabled' : s.phone, style: FD.mono(12, color: FD.muted)),
                        ]),
                      ),
                      if (s.tankerId != null)
                        Text(tankers.where((t) => t.id == s.tankerId).firstOrNull?.code ?? '—',
                            style: FD.mono(13, weight: FontWeight.w700)),
                    ]),
                  ),
                const SizedBox(height: 18),
                Text('TANKERS', style: FD.label()),
                const SizedBox(height: 8),
                LayoutBuilder(builder: (context, box) {
                  final cols = (box.maxWidth / 280).floor().clamp(1, 5);
                  final w = (box.maxWidth - (cols - 1) * 10) / cols;
                  return Wrap(spacing: 10, runSpacing: 10, children: [
                    for (final t in tankers) SizedBox(width: w, child: TankerTile(t, orders: const [])),
                  ]);
                }),
              ],
              action: SizedBox(
                width: 140,
                child: FdButton('+ Tanker', kind: BtnKind.outline, height: 44, radius: 12, fontSize: 14,
                    onTap: () => showDialog(context: context, builder: (_) => const _TankerDialog())),
              ),
            ),
          ),
        ),
      );
}

class _TankerDialog extends StatefulWidget {
  const _TankerDialog();

  @override
  State<_TankerDialog> createState() => _TankerDialogState();
}

class _TankerDialogState extends State<_TankerDialog> {
  final code = TextEditingController(text: 'TK-');
  final plate = TextEditingController();
  final comps = <(String, TextEditingController)>[('diesel', TextEditingController(text: '9000'))];

  Future<void> save() async {
    if (code.text.trim().length < 4) return;
    final ref = Repo.i.db.child('tankers').push();
    await ref.set({
      'code': code.text.trim().toUpperCase(),
      'plate': plate.text.trim(),
      'driverName': '',
      'driverPhone': '',
      'onDuty': false,
      'state': 'idle',
      'compartments': [
        for (final (f, c) in comps) {'fuelType': f, 'capacityL': double.tryParse(c.text) ?? 0, 'currentL': 0, 'loadedL': 0}
      ],
    });
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        backgroundColor: FD.paper,
        title: Text('Add tanker', style: FD.serif(22)),
        content: SizedBox(
          width: 380,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(child: FdField(controller: code, label: 'Code', mono: true)),
              const SizedBox(width: 10),
              Expanded(child: FdField(controller: plate, label: 'Plate', mono: true)),
            ]),
            const SizedBox(height: 12),
            for (final (i, (f, c)) in comps.indexed)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(children: [
                  Text('C${i + 1}', style: FD.mono(13, weight: FontWeight.w700)),
                  const SizedBox(width: 10),
                  DropdownButton<String>(
                    value: f,
                    items: [for (final x in fuelTypes) DropdownMenuItem(value: x, child: Text(fuelName(x)))],
                    onChanged: (v) => setState(() => comps[i] = (v!, c)),
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: FdField(controller: c, mono: true, suffix: 'L', keyboard: TextInputType.number)),
                ]),
              ),
            TextButton(
              onPressed: () => setState(() => comps.add(('mumtaz95', TextEditingController(text: '4000')))),
              child: const Text('+ Compartment'),
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          TextButton(onPressed: save, child: const Text('Save')),
        ],
      );
}

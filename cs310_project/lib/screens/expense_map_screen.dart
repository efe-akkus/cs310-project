import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../models/ledger.dart';
import '../state/app_state.dart';
import '../widgets/common.dart';
import 'expense_screens.dart';

/// All expenses of a group that have a place, as pins on one map.
/// The list is live: a new or deleted expense appears or disappears at once.
class ExpenseMapScreen extends StatelessWidget {
  final ExpenseGroup group;
  const ExpenseMapScreen({super.key, required this.group});

  @override
  Widget build(BuildContext context) {
    AppScope.of(context); // rebuild when the expenses change
    final g = group;
    final placed = expensesWithPlace(g);
    return Scaffold(
      appBar: AppBar(title: const Text('Places')),
      body: placed.isEmpty
          ? const PageBody(
              children: [
                EmptyState(
                  'No places yet',
                  'Add a place to an expense to see it on the map.',
                ),
              ],
            )
          : Column(
              children: [
                Expanded(
                  child: FlutterMap(
                    options: MapOptions(
                      // Show every pin at once. One pin gets a street view.
                      initialCameraFit: placed.length == 1
                          ? null
                          : CameraFit.coordinates(
                              coordinates: [for (final e in placed) _point(e)],
                              padding: const EdgeInsets.all(56),
                              maxZoom: 16,
                            ),
                      initialCenter: _point(placed.first),
                      initialZoom: 15,
                    ),
                    children: [
                      TileLayer(
                        urlTemplate:
                            'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                        userAgentPackageName: 'edu.sabanci.group31.splitmate',
                      ),
                      MarkerLayer(
                        markers: [
                          for (final e in placed)
                            Marker(
                              point: _point(e),
                              width: 46,
                              height: 46,
                              alignment: Alignment.topCenter,
                              child: Semantics(
                                button: true,
                                label: '${e.description}, ${e.location!.label}',
                                child: GestureDetector(
                                  key: ValueKey('pin-${e.id}'),
                                  onTap: () => _open(context, e),
                                  child: const Icon(
                                    Icons.location_pin,
                                    size: 46,
                                    color: Color(0xff216451),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const IgnorePointer(
                        child: Align(
                          alignment: Alignment.bottomRight,
                          child: ColoredBox(
                            color: Colors.white,
                            child: Padding(
                              padding: EdgeInsets.all(4),
                              child: Text(
                                '© OpenStreetMap contributors',
                                style: TextStyle(
                                  fontSize: 10,
                                  color: Colors.black,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                // The same places as a list, for small screens and screen readers.
                SizedBox(
                  height: 168,
                  child: ListView(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    children: [
                      for (final e in placed)
                        ListTile(
                          leading: const Icon(Icons.place_outlined),
                          title: Text(
                            e.description,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            '${e.location!.label} · ${dateLabel(e.date)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: Text(money(e.cents, g.currency)),
                          onTap: () => _open(context, e),
                        ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  void _open(BuildContext context, Expense e) =>
      openSheet(context, ExpenseDetails(group: group, expense: e));

  static LatLng _point(Expense e) =>
      LatLng(e.location!.latitude, e.location!.longitude);
}

/// Expenses that have a map location, newest first.
List<Expense> expensesWithPlace(ExpenseGroup group) =>
    group.expenses.where((e) => e.location != null).toList()
      ..sort((a, b) => b.date.compareTo(a.date));

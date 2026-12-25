import 'package:flutter/material.dart';

import '../core/economy/keepers.dart';
import '../core/economy/rules.dart';
import '../core/island.dart' show BuildingDef;
import '../data.dart';
import 'res_ui.dart';

/// What the picker pops with when the keeper is sent to stroll.
const kKeeperRest = '';

/// Chooses who looks after one building. Pops with a friend id, [kKeeperRest],
/// or null when closed.
Future<String?> showKeeperPicker(
  BuildContext context, {
  required BuildingDef def,
  required int placementId,
  required Map<String, Keeper> keepers,
  required String Function(String defId) buildingName,
}) =>
    showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Lumi.cream,
      builder: (_) => KeeperPicker(def: def, placementId: placementId, keepers: keepers, buildingName: buildingName),
    );

/// Any friend may keep any building; there is no best choice.
class KeeperPicker extends StatelessWidget {
  final BuildingDef def;
  final int placementId;
  final Map<String, Keeper> keepers;
  final String Function(String defId) buildingName;
  const KeeperPicker({super.key, required this.def, required this.placementId, required this.keepers, required this.buildingName});

  String _where(String friend) {
    final k = keepers[friend];
    if (k != null) return k.placementId == placementId ? '正在這裡顧店' : '現在顧著${buildingName(k.defId)}';
    return isOwnKind(friend, def) ? '散步中・擅長這類建築，來顧店會多幫一點' : '散步中';
  }

  @override
  Widget build(BuildContext context) {
    final here = keepers.values.where((k) => k.placementId == placementId).firstOrNull;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.7),
        child: SingleChildScrollView(
          key: const Key('keeper-picker'),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('請誰來顧${def.nameZh}？',
                textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: Lumi.ink)),
            const SizedBox(height: 10),
            for (final f in friendSpecs.values) _tile(context, f, on: here?.friend == f.id),
            if (here != null)
              OutlinedButton(
                key: const Key('keeper-rest'),
                style: OutlinedButton.styleFrom(foregroundColor: Lumi.ink, minimumSize: const Size(0, 48)),
                onPressed: () => Navigator.pop(context, kKeeperRest),
                child: Text('讓${friendSpecs[here.friend]?.nameZh ?? '夥伴'}去散步', style: const TextStyle(fontWeight: FontWeight.w800)),
              ),
          ]),
        ),
      ),
    );
  }

  Widget _tile(BuildContext context, FriendSpec f, {required bool on}) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Material(
          color: Color.lerp(friendColors[f.id], Colors.white, on ? 0.7 : 0.88),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: on ? friendColors[f.id]! : Colors.white, width: 1.5),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: Key('keeper-${f.id}'),
            onTap: () => Navigator.pop(context, f.id),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
              child: Row(children: [
                FriendFace(f.id, size: 42),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(f.nameZh, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: Lumi.ink)),
                    Text(_where(f.id), style: const TextStyle(fontSize: 12, color: Lumi.inkSoft, height: 1.3)),
                  ]),
                ),
                if (on) const Icon(Icons.check_circle_rounded, color: Lumi.deepLavender),
              ]),
            ),
          ),
        ),
      );
}

import 'dart:async';

import 'package:flutter/material.dart';

import '../core/cues.dart';
import '../core/db.dart' show categoryCompanion;
import '../core/models.dart';
import '../core/services.dart';
import '../core/templates.dart';
import '../data.dart';
import '../widgets/med_notice.dart';
import '../widgets/notice_ui.dart';
import '../widgets/notif_permission.dart';
import '../widgets/ui.dart';
import 'codex.dart' show RoundBack;
import 'notes.dart' show LinkedNotes;
import 'notice.dart' show confirmDelete;
import '../widgets/study.dart';

/// Write / edit one Starry Notice letter. Only a name and a time are needed;
/// everything else has a sensible default and lives under "更多設定".
class ReminderEditor extends StatefulWidget {
  final Reminder? reminder;
  final String categoryKey;
  const ReminderEditor({super.key, this.reminder, this.categoryKey = 'custom'});

  @override
  State<ReminderEditor> createState() => _ReminderEditorState();
}

class _ReminderEditorState extends State<ReminderEditor> {
  final store = Services.store;
  late Reminder r = widget.reminder ?? store.draft(categoryKey: widget.categoryKey);
  late final _title = TextEditingController(text: r.title);
  late final _desc = TextEditingController(text: r.description);
  late final _notes = TextEditingController(text: r.notes);
  late final _medName = TextEditingController(text: r.med?.name ?? '');
  late final _medDose = TextEditingController(text: r.med?.dosage ?? '');
  late final _medUnit = TextEditingController(text: r.med?.unit ?? '顆');
  late final _medHow = TextEditingController(text: r.med?.instructions ?? '');
  late final _medStock = TextEditingController(text: r.med?.stock?.toString() ?? '');
  late bool _more = widget.reminder != null;
  bool _saving = false;
  String? _error;

  /// A draft handed in (e.g. from a note) is still new until it is saved.
  bool get _isNew => r.id == null;
  bool get _isMed => store.categoryOf(r.categoryId).isMed;

  @override
  void dispose() {
    for (final c in [_title, _desc, _notes, _medName, _medDose, _medUnit, _medHow, _medStock]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    if (_isMed) WidgetsBinding.instance.addPostFrameCallback((_) => _medNotice());
  }

  void _medNotice() {
    if (mounted) unawaited(showMedNotice(context));
  }

  void _pickCategory(Category c) {
    if (c.isMed) _medNotice();
    setState(() {
      final wasDefaultIcon = store.categoryOf(r.categoryId).icon == r.icon;
      final wasDefaultCompanion = categoryCompanion[store.categoryOf(r.categoryId).key] == r.companion;
      r = r.copyWith(
        categoryId: c.id,
        icon: wasDefaultIcon ? c.icon : null,
        companion: wasDefaultCompanion ? (categoryCompanion[c.key] ?? r.companion) : null,
      );
    });
  }

  void _useTemplate(ReminderTemplate t) {
    final c = store.categoryByKey(t.category);
    if (c.isMed) _medNotice();
    final today = dateOnly(store.clock());
    setState(() {
      _error = null;
      _title.text = t.title;
      r = r.copyWith(
        categoryId: c.id,
        icon: t.icon,
        companion: categoryCompanion[t.category] ?? r.companion,
        repeat: t.repeat,
        weekdays: t.weekdays,
        times: t.times,
        startDate: today,
        clearEndDate: true,
      );
    });
  }

  Widget _overlapHint() {
    final clash = sameMinute(r, store.reminders, store.clock());
    if (clash.isEmpty) return const SizedBox.shrink();
    return Padding(
      key: const Key('overlap-hint'),
      padding: const EdgeInsets.only(top: 10),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Icon(Icons.info_outline_rounded, size: 18, color: Lumi.inkSoft),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            '${[for (final e in clash.entries) '${hm(e.key)} 也有「${e.value.join('」「')}」'].join('；')}。'
            '會在同一分鐘響起，想分開可以改一下時間，維持這樣也沒問題。',
            style: const TextStyle(fontSize: 12.5, height: 1.5, color: Lumi.inkSoft),
          ),
        ),
      ]),
    );
  }

  Future<void> _addCategory() async {
    final name = TextEditingController();
    var icon = 'heart';
    var color = categoryColorChoices.first;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Lumi.cream,
      shape: const StudyBorder(cut: 14),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => Padding(
          padding: EdgeInsets.fromLTRB(20, 18, 20, 20 + MediaQuery.of(ctx).viewInsets.bottom),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('新增自己的分類', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 10),
            TextField(
                controller: name,
                autofocus: true,
                maxLength: 10,
                decoration: const InputDecoration(hintText: '例如：繳費、澆花、陪貓咪')),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final k in iconChoices.keys)
                GestureDetector(
                  onTap: () => set(() => icon = k),
                  child: Opacity(
                      opacity: icon == k ? 1 : 0.45, child: IconBubble(icon: k, color: color, size: 36)),
                ),
            ]),
            const SizedBox(height: 10),
            Wrap(spacing: 8, children: [
              for (final c in categoryColorChoices)
                GestureDetector(
                  onTap: () => set(() => color = c),
                  child: Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: Color(c),
                      shape: BoxShape.circle,
                      border: Border.all(color: c == color ? Lumi.deepLavender : Colors.white, width: 3),
                    ),
                  ),
                ),
            ]),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(backgroundColor: Lumi.deepLavender),
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('建立分類'),
              ),
            ),
          ]),
        ),
      ),
    );
    if (ok == true && name.text.trim().isNotEmpty) {
      final c = await store.addCategory(name.text, icon, color);
      _pickCategory(c);
    }
  }

  Future<void> _editTime(int? index) async {
    final init = index == null ? (r.times.isEmpty ? 9 * 60 : (r.times.last + 60) % (24 * 60)) : r.times[index];
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: init ~/ 60, minute: init % 60),
      helpText: '選擇提醒時間',
      builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true), child: child!),
    );
    if (t == null) return;
    final m = t.hour * 60 + t.minute;
    final times = [...r.times];
    if (index == null) {
      times.add(m);
    } else {
      times[index] = m;
    }
    setState(() => r = r.copyWith(times: times));
  }

  Future<DateTime?> _pickDate(DateTime init, {DateTime? first}) => showDatePicker(
        context: context,
        initialDate: init,
        firstDate: first ?? DateTime(2020),
        lastDate: DateTime(2100),
        helpText: '選擇日期',
      );

  Future<void> _save() async {
    final title = _title.text.trim();
    if (title.isEmpty) return setState(() => _error = '幫這封委託取個名字吧');
    if (r.times.isEmpty) return setState(() => _error = '至少要有一個提醒時間');
    if (r.repeat == Repeat.weekdays && r.weekdays == 0) return setState(() => _error = '請選擇星期幾');
    if (r.endDate != null && r.endDate!.isBefore(r.startDate)) return setState(() => _error = '結束日期不能早於開始日期');
    MedInfo? med;
    if (_isMed) {
      final name = _medName.text.trim().isEmpty ? title : _medName.text.trim();
      med = MedInfo(
        name: name,
        dosage: _medDose.text.trim(),
        unit: _medUnit.text.trim(),
        instructions: _medHow.text.trim(),
        stock: int.tryParse(_medStock.text.trim()),
      );
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final out = r.copyWith(
      title: title,
      description: _desc.text.trim(),
      notes: _notes.text.trim(),
      med: med,
      clearMed: med == null,
    );
    final id = await store.saveReminder(out);
    cue(Cue.notePin);
    // saved first: opening a system page must never cost what was typed
    if (mounted) await ensureReminderCanRing(context, out, isMed: med != null);
    if (mounted) Navigator.of(context).pop(id);
  }

  @override
  Widget build(BuildContext context) {
    final cat = store.categoryOf(r.categoryId);
    return Scaffold(
      body: SkyBackdrop(
        tint: Color(cat.color),
        child: SafeArea(
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
              child: Row(children: [
                RoundBack(onTap: () => Navigator.of(context).pop()),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(_isNew ? '寫一封新委託' : '修改委託',
                      style: Wood.pageTitle),
                ),
                if (!_isNew)
                  IconButton(
                    tooltip: '刪除',
                    icon: const Icon(Icons.delete_outline_rounded, color: Lumi.inkSoft),
                    onPressed: () async {
                      if (await confirmDelete(context, r)) {
                        await store.deleteReminder(r);
                        if (context.mounted) Navigator.of(context).pop();
                      }
                    },
                  ),
              ]),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                children: [
                  if (!_isNew) LinkedNotes(reminderId: r.id!),
                  if (widget.reminder == null)
                    _card([
                      const _Label('一鍵常用模板'),
                      Wrap(spacing: 8, runSpacing: 8, children: [
                        for (final t in reminderTemplates)
                          ActionChip(
                            key: Key('template-${t.id}'),
                            avatar: Icon(iconFor(t.icon), size: 16, color: Lumi.inkSoft),
                            label: Text(t.label),
                            onPressed: () => _useTemplate(t),
                          ),
                      ]),
                      const SizedBox(height: 4),
                      const Text('點一下先幫你填好，時間都可以改，寄出才會生效。',
                          style: TextStyle(fontSize: 12, color: Lumi.inkSoft)),
                    ]),
                  _card([
                    TextField(
                      controller: _title,
                      autofocus: _isNew,
                      maxLength: 30,
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                      decoration: const InputDecoration(
                        labelText: '提醒名稱',
                        hintText: '例如：喝一杯水、吃維他命、繳電話費',
                        counterText: '',
                      ),
                    ),
                    const SizedBox(height: 12),
                    const _Label('分類'),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      for (final c in store.categories)
                        GestureDetector(
                          onLongPress: c.builtin ? null : () => _confirmDeleteCategory(c),
                          child: SoftChoice(
                            label: c.name,
                            color: Color(c.color),
                            leading: Icon(iconFor(c.icon), size: 16, color: deepen(Color(c.color), 0.5)),
                            selected: c.id == r.categoryId,
                            onTap: () => _pickCategory(c),
                          ),
                        ),
                      SoftChoice(
                        label: '新增分類',
                        leading: const Icon(Icons.add_rounded, size: 16, color: Lumi.inkSoft),
                        selected: false,
                        onTap: _addCategory,
                      ),
                    ]),
                  ]),
                  _card([
                    const _Label('提醒時間'),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      for (var i = 0; i < r.times.length; i++)
                        InputChip(
                          label: Text(hm(r.times[i]),
                              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                          backgroundColor: Colors.white,
                          onPressed: () => _editTime(i),
                          onDeleted: r.times.length > 1
                              ? () => setState(() => r = r.copyWith(times: [...r.times]..removeAt(i)))
                              : null,
                        ),
                      ActionChip(
                        avatar: const Icon(Icons.add_rounded, size: 18),
                        label: const Text('再加一個時間'),
                        onPressed: () => _editTime(null),
                      ),
                    ]),
                    _overlapHint(),
                    const SizedBox(height: 14),
                    const _Label('重複'),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      for (final e in repeatLabels.entries)
                        SoftChoice(
                          label: e.value,
                          selected: r.repeat == e.key,
                          onTap: () => setState(() {
                            var next = r.copyWith(repeat: e.key);
                            if (e.key == Repeat.weekdays && r.weekdays == 0) {
                              next = next.copyWith(weekdays: 1 << (r.startDate.weekday - 1));
                            }
                            if (e.key == Repeat.monthly && widget.reminder?.repeat != Repeat.monthly) {
                              next = next.copyWith(monthDay: r.startDate.day);
                            }
                            r = next;
                          }),
                        ),
                    ]),
                    const SizedBox(height: 10),
                    ..._repeatDetail(),
                    const SizedBox(height: 6),
                    _dateRow(r.repeat == Repeat.once ? '提醒日期' : '開始日期', r.startDate, () async {
                      final d = await _pickDate(r.startDate);
                      if (d != null) setState(() => r = r.copyWith(startDate: d));
                    }),
                    if (r.repeat != Repeat.once) ...[
                      const SizedBox(height: 6),
                      Wrap(spacing: 10, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                        const Text('結束', style: TextStyle(color: Lumi.inkSoft)),
                        SoftChoice(
                            label: '永久重複',
                            selected: r.endDate == null,
                            onTap: () => setState(() => r = r.copyWith(clearEndDate: true))),
                        SoftChoice(
                          label: r.endDate == null ? '指定結束日' : '${r.endDate!.year}/${r.endDate!.month}/${r.endDate!.day}',
                          selected: r.endDate != null,
                          onTap: () async {
                            final d = await _pickDate(r.endDate ?? r.startDate.add(const Duration(days: 30)),
                                first: r.startDate);
                            if (d != null) setState(() => r = r.copyWith(endDate: d));
                          },
                        ),
                      ]),
                    ],
                  ]),
                  if (_isMed)
                    _card([
                      const _Label('藥物資訊'),
                      const Text(kMedNotice, key: Key('med-hint'), style: TextStyle(fontSize: 12, color: Lumi.inkSoft)),
                      TextField(controller: _medName, decoration: const InputDecoration(labelText: '藥名')),
                      Row(children: [
                        Expanded(
                          child: TextField(
                              controller: _medDose,
                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                              decoration: const InputDecoration(labelText: '劑量')),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                            child: TextField(controller: _medUnit, decoration: const InputDecoration(labelText: '單位'))),
                      ]),
                      TextField(
                          controller: _medHow,
                          decoration: const InputDecoration(labelText: '服用方式（選填）', hintText: '例如：飯後、睡前')),
                      TextField(
                          controller: _medStock,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: '剩餘數量（選填）', hintText: '完成時會自動扣除')),
                    ]),
                  GestureDetector(
                    onTap: () => setState(() => _more = !_more),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
                      child: Row(children: [
                        Icon(_more ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: Lumi.inkSoft),
                        const SizedBox(width: 4),
                        const Flexible(
                          child: Text('更多設定：圖示、陪伴角色、通知方式、音效、描述',
                              style: TextStyle(color: Lumi.inkSoft, fontWeight: FontWeight.w600)),
                        ),
                      ]),
                    ),
                  ),
                  if (_more) ..._moreSettings(cat),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(_error!, style: const TextStyle(color: Wood.danger, fontWeight: FontWeight.w700)),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 4, 24, 14),
              child: PuffyButton(
                label: _saving ? '寄出中…' : (_isNew ? '寄出這封委託' : '儲存修改'),
                icon: Icons.send_rounded,
                // a saved letter has its own sound
                sound: null,
                onTap: _saving ? () {} : _save,
              ),
            ),
          ]),
        ),
      ),
    );
  }

  Future<void> _confirmDeleteCategory(Category c) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('刪除分類「${c.name}」？'),
        content: const Text('這個分類裡的委託會移到「自訂分類」，不會被刪掉。'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('先不要')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('刪除分類')),
        ],
      ),
    );
    if (ok == true) {
      final wasSelected = c.id == r.categoryId;
      await store.deleteCategory(c);
      if (wasSelected) setState(() => r = r.copyWith(categoryId: store.categoryByKey('custom').id));
    }
  }

  List<Widget> _repeatDetail() {
    switch (r.repeat) {
      case Repeat.weekdays:
        return [
          Wrap(spacing: 6, children: [
            for (var i = 0; i < 7; i++)
              SoftChoice(
                label: weekdayNames[i],
                selected: r.weekdays & (1 << i) != 0,
                onTap: () => setState(() => r = r.copyWith(weekdays: r.weekdays ^ (1 << i))),
              ),
          ]),
        ];
      case Repeat.weekly:
        return [
          Text('每週${weekdayNames[r.startDate.weekday - 1]}（依開始日期）',
              style: const TextStyle(color: Lumi.inkSoft)),
        ];
      case Repeat.monthly:
        return [
          Wrap(spacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
            const Text('每月', style: TextStyle(color: Lumi.inkSoft)),
            DropdownButton<int>(
              value: r.monthDay,
              items: [for (var d = 1; d <= 31; d++) DropdownMenuItem(value: d, child: Text('$d 日'))],
              onChanged: (v) => setState(() => r = r.copyWith(monthDay: v)),
            ),
            if (r.monthDay > 28)
              const Text('沒有這天的月份會在月底提醒', style: TextStyle(fontSize: 12, color: Lumi.inkSoft)),
          ]),
        ];
      case Repeat.interval:
        return [
          Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
            const Text('每隔', style: TextStyle(color: Lumi.inkSoft)),
            IconButton(
              onPressed: r.intervalDays > 1 ? () => setState(() => r = r.copyWith(intervalDays: r.intervalDays - 1)) : null,
              icon: const Icon(Icons.remove_circle_outline_rounded),
            ),
            Text('${r.intervalDays}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            IconButton(
              onPressed: r.intervalDays < 365 ? () => setState(() => r = r.copyWith(intervalDays: r.intervalDays + 1)) : null,
              icon: const Icon(Icons.add_circle_outline_rounded),
            ),
            const Text('天提醒一次', style: TextStyle(color: Lumi.inkSoft)),
          ]),
        ];
      default:
        return const [];
    }
  }

  Widget _dateRow(String label, DateTime d, VoidCallback onTap) =>
      Wrap(spacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Text(label, style: const TextStyle(color: Lumi.inkSoft)),
        ActionChip(
          avatar: const Icon(Icons.event_rounded, size: 18),
          label: Text('${d.year}/${d.month}/${d.day}（${weekdayNames[d.weekday - 1]}）'),
          onPressed: onTap,
        ),
      ]);

  List<Widget> _moreSettings(Category cat) => [
        _card([
          const _Label('小圖示'),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final k in iconChoices.keys)
              GestureDetector(
                onTap: () => setState(() => r = r.copyWith(icon: k)),
                child: Container(
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: r.icon == k ? Lumi.deepLavender : Colors.transparent, width: 2.5),
                  ),
                  child: IconBubble(icon: k, color: cat.color, size: 34),
                ),
              ),
          ]),
          const SizedBox(height: 14),
          const _Label('陪伴角色'),
          SizedBox(
            height: 64 + textRoom(context, 12),
            child: ListView(scrollDirection: Axis.horizontal, children: [
              for (final c in creatures)
                GestureDetector(
                  onTap: () => setState(() => r = r.copyWith(companion: c.id)),
                  child: Padding(
                    padding: const EdgeInsets.only(right: 10),
                    child: Column(children: [
                      Container(
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: r.companion == c.id ? c.deep : Colors.transparent, width: 3),
                        ),
                        child: CompanionFace(creature: c.id, size: 52, expression: r.companion == c.id ? 'happy' : 'default'),
                      ),
                      Text(c.zh, style: const TextStyle(fontSize: 12)),
                    ]),
                  ),
                ),
            ]),
          ),
        ]),
        _card([
          const _Label('通知方式'),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final e in notifyStyles.entries)
              SoftChoice(
                  label: e.value,
                  selected: r.notifyStyle == e.key,
                  onTap: () => setState(() => r = r.copyWith(notifyStyle: e.key))),
          ]),
          if (r.notifyStyle == 'sound_vibrate' || r.notifyStyle == 'sound') ...[
            const SizedBox(height: 12),
            const _Label('提醒音效'),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final e in notifySounds.entries)
                SoftChoice(
                    label: e.value,
                    selected: r.sound == e.key,
                    onTap: () => setState(() => r = r.copyWith(sound: e.key))),
            ]),
          ],
          const SizedBox(height: 12),
          const _Label('稍後提醒'),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final m in snoozeChoices)
              SoftChoice(
                  label: '$m 分鐘',
                  selected: r.snoozeMinutes == m,
                  onTap: () => setState(() => r = r.copyWith(snoozeMinutes: m))),
          ]),
          const SizedBox(height: 6),
          Material(
            type: MaterialType.transparency,
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('啟用這個提醒'),
              subtitle: const Text('關閉就是暫停，之後可以隨時打開'),
              value: r.enabled,
              activeTrackColor: Lumi.deepLavender,
              onChanged: (v) => setState(() => r = r.copyWith(enabled: v)),
            ),
          ),
        ]),
        _card([
          TextField(
            controller: _desc,
            maxLines: 2,
            decoration: const InputDecoration(
                labelText: '提醒描述（選填）', hintText: '會顯示在通知內容裡，不填的話角色會幫你寫'),
          ),
          TextField(controller: _notes, maxLines: 3, decoration: const InputDecoration(labelText: '備註（選填）')),
        ]),
      ];

  Widget _card(List<Widget> children) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: SoftCard(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
        ),
      );
}

class _Label extends StatelessWidget {
  final String text;
  const _Label(this.text);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(text, style: const TextStyle(fontWeight: FontWeight.w800, color: Lumi.ink)),
      );
}

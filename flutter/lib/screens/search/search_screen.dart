import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../vault/models/entry.dart';
import '../../vault/providers/vault_provider.dart';
import '../../shared/widgets/entry_card.dart';
import '../../shared/widgets/mithrad_card.dart';


class SearchFilters {
  String query;
  Set<EntryKind> kinds;
  bool onlyFavs;
  bool onlyTotp;
  bool onlyBreach;
  bool onlyExpired;
  bool onlyExpiringSoon;

  SearchFilters({
    this.query = '',
    Set<EntryKind>? kinds,
    this.onlyFavs = false,
    this.onlyTotp = false,
    this.onlyBreach = false,
    this.onlyExpired = false,
    this.onlyExpiringSoon = false,
  }) : kinds = kinds ?? {};

  bool get hasActiveFilter =>
      query.isNotEmpty || kinds.isNotEmpty || onlyFavs || onlyTotp || onlyBreach || onlyExpired || onlyExpiringSoon;
}

final _kindAliases = <String, EntryKind>{
  'login': EntryKind.login, 'password': EntryKind.login, 'pass': EntryKind.login,
  'card': EntryKind.creditCard, 'credit': EntryKind.creditCard, 'creditcard': EntryKind.creditCard,
  'identity': EntryKind.identity, 'id': EntryKind.identity, 'person': EntryKind.identity,
  'ssh': EntryKind.sshKey, 'key': EntryKind.sshKey, 'sshkey': EntryKind.sshKey,
  'note': EntryKind.secureNote, 'securenote': EntryKind.secureNote,
  'folder': EntryKind.folder,
};

SearchFilters _parseQuery(String raw) {
  final f = SearchFilters();
  final tokens = <String>[];

  for (final token in raw.trim().split(RegExp(r'\s+'))) {
    final parts = token.split(':');
    if (parts.length < 2 || parts.last.isEmpty) {
      tokens.add(token);
      continue;
    }
    final prefix = parts.first.toLowerCase();
    final val = parts.sublist(1).join(':').toLowerCase();

    switch (prefix) {
      case 'type':
      case 'kind':
        final k = _kindAliases[val.replaceAll('_', '')];
        if (k != null) f.kinds.add(k);
        break;
      case 'tag':
        tokens.add(val);
        break;
      case 'breached':
      case 'breach':
        if (val == 'yes' || val == 'true' || val == '1') f.onlyBreach = true;
        break;
      case 'expired':
        if (val == 'yes' || val == 'true' || val == '1') f.onlyExpired = true;
        break;
      case 'expiring':
        if (val == 'yes' || val == 'true' || val == '1') f.onlyExpiringSoon = true;
        break;
      case 'totp':
      case '2fa':
        if (val == 'yes' || val == 'true' || val == '1') f.onlyTotp = true;
        break;
      case 'fav':
      case 'favorite':
      case 'starred':
        if (val == 'yes' || val == 'true' || val == '1') f.onlyFavs = true;
        break;
      default:
        tokens.add(token);
    }
  }

  f.query = tokens.join(' ').trim().toLowerCase();
  return f;
}

List<Entry> _applyFilters(List<Entry> entries, SearchFilters f) {
  return entries.where((e) {
    if (f.kinds.isNotEmpty && !f.kinds.contains(e.entryKind)) return false;
    if (f.onlyFavs && !e.favorite) return false;
    if (f.onlyTotp && !e.hasTotp) return false;
    if (f.onlyBreach && e.breachStatus != true) return false;
    if (f.onlyExpired && !(e.expiryDays != null && e.expiryDays! < 0)) return false;
    if (f.onlyExpiringSoon) {
      final soon = e.expiryDays != null && e.expiryDays! >= 0 && e.expiryDays! <= 7;
      if (!soon) return false;
    }
    if (f.query.isNotEmpty) {
      final q = f.query;
      if (!e.title.toLowerCase().contains(q) &&
          !e.username.toLowerCase().contains(q) &&
          !e.url.toLowerCase().contains(q) &&
          !e.tags.any((t) => t.toLowerCase().contains(q))) {
        return false;
      }
    }
    return true;
  }).toList();
}

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _queryCtrl = TextEditingController();
  SearchFilters _filters = SearchFilters();
  List<Entry> _results = [];
  List<Entry> _allEntries = [];
  bool _showPanel = false;

  @override
  void dispose() {
    _queryCtrl.dispose();
    super.dispose();
  }

  void _onQueryChanged(String raw) {
    _filters = _parseQuery(raw);
    _results = _applyFilters(_allEntries, _filters);
    setState(() {});
  }

  void _setFlag(String flag, bool on) {
    final base = _queryCtrl.text.replaceAll(RegExp('\\b$flag:(?:yes|no|true|false|\\d)', caseSensitive: false, multiLine: false), '').trim();
    _queryCtrl.text = on ? '$base $flag:yes'.trim() : base;
    _queryCtrl.selection = TextSelection.collapsed(offset: _queryCtrl.text.length);
    _onQueryChanged(_queryCtrl.text);
  }

  void _toggleKind(EntryKind kind) {
    final q = _queryCtrl.text;
    final base = q.replaceAll(RegExp(r'\btype:\S+', caseSensitive: false), '').replaceAll(RegExp(r'\bkind:\S+', caseSensitive: false), '').trim();
    final tags = Set<EntryKind>.from(_filters.kinds);
    if (tags.contains(kind)) {
      tags.remove(kind);
    } else {
      tags.add(kind);
    }
    final newQ = [if (base.isNotEmpty) base, ...tags.map((k) => 'type:${k.name}')].join(' ');
    _queryCtrl.text = newQ;
    _queryCtrl.selection = TextSelection.collapsed(offset: _queryCtrl.text.length);
    _onQueryChanged(newQ);
  }

  void _clearAll() {
    _queryCtrl.clear();
    _filters = SearchFilters();
    _results = _applyFilters(_allEntries, _filters);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final vault = context.watch<VaultProvider>();
    _allEntries = vault.allEntries;
    _results = _applyFilters(_allEntries, _filters);

    return Scaffold(
      appBar: AppBar(
        title: Text('Search', style: AppTypography.textTheme.displaySmall),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
            child: MithradCard(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: TextField(
                  controller: _queryCtrl,
                  onChanged: _onQueryChanged,
                  decoration: InputDecoration(
                    hintText: 'Search or type:ssh  tag:work  breached:yes\u2026',
                    border: InputBorder.none,
                    prefixIcon: Icon(Icons.search, color: AppColors.outline),
                    suffixIcon: _filters.hasActiveFilter
                        ? Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                icon: Icon(Icons.clear, color: AppColors.outline, size: 18),
                                onPressed: _clearAll,
                              ),
                              IconButton(
                                icon: Icon(Icons.filter_list, color: _filters.hasActiveFilter ? AppColors.copperSecurity : AppColors.outline, size: 18),
                                onPressed: () => setState(() => _showPanel = !_showPanel),
                              ),
                            ],
                          )
                        : IconButton(
                            icon: Icon(Icons.filter_list, color: AppColors.outline, size: 18),
                            onPressed: () => setState(() => _showPanel = !_showPanel),
                          ),
                  ),
                ),
              ),
            ),
          ),
          if (_filters.hasActiveFilter)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Row(
                children: [
                  Text(
                    '${_results.length} / ${_allEntries.length} match',
                    style: AppTypography.textTheme.labelSmall?.copyWith(color: AppColors.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 4),
          // Filter chips row
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Row(
              children: [
                _buildChip('Favorites', _filters.onlyFavs, AppColors.strengthExcellent,
                    onTap: () => _setFlag('fav', !_filters.onlyFavs)),
                const SizedBox(width: 6),
                _buildChip('Has 2FA', _filters.onlyTotp, AppColors.copperSecurity,
                    onTap: () => _setFlag('totp', !_filters.onlyTotp)),
                const SizedBox(width: 6),
                _buildChip('Breached', _filters.onlyBreach, AppColors.strengthVeryWeak,
                    onTap: () => _setFlag('breached', !_filters.onlyBreach)),
                const SizedBox(width: 6),
                _buildChip('Expired', _filters.onlyExpired, AppColors.strengthWeak,
                    onTap: () => _setFlag('expired', !_filters.onlyExpired)),
                const SizedBox(width: 6),
                _buildChip('Expiring', _filters.onlyExpiringSoon, AppColors.strengthFair,
                    onTap: () => _setFlag('expiring', !_filters.onlyExpiringSoon)),
                const SizedBox(width: 6),
                ...EntryKind.values.map((k) => Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: _buildChip(k.label, _filters.kinds.contains(k), AppColors.copperSecurity,
                      onTap: () => _toggleKind(k)),
                )),
              ],
            ),
          ),
          // Filter panel
          if (_showPanel) _buildFilterPanel(),
          const SizedBox(height: 8),
          Expanded(
            child: _results.isEmpty
                ? Center(
                    child: Text(
                      _queryCtrl.text.isEmpty ? 'Start typing to search' : 'No results found',
                      style: AppTypography.textTheme.bodyMedium?.copyWith(color: AppColors.onSurfaceVariant),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    itemCount: _results.length,
                    itemBuilder: (_, i) => Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: EntryCard(
                        entry: _results[i].toSummary(),
                        onTap: () => Navigator.pushNamed(context, '/vault/detail', arguments: _results[i].id),
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildChip(String label, bool selected, Color color, {required VoidCallback onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? color.withValues(alpha: 0.2) : AppColors.charcoalSoft,
          borderRadius: BorderRadius.circular(100),
          border: Border.all(color: selected ? color : AppColors.outlineVariant),
        ),
        child: Text(
          label.toUpperCase(),
          style: AppTypography.textTheme.labelSmall?.copyWith(
            color: selected ? color : AppColors.onSurfaceVariant,
            fontWeight: selected ? FontWeight.bold : FontWeight.normal,
            fontSize: 10,
          ),
        ),
      ),
    );
  }

  Widget _buildFilterPanel() {
    return Container(
      margin: const EdgeInsets.fromLTRB(24, 8, 24, 0),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainer,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Entry types
          Text('Entry Type', style: AppTypography.textTheme.labelSmall?.copyWith(
            color: AppColors.onSurfaceVariant, letterSpacing: 0.1,
          )),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: EntryKind.values.map((k) => _buildChip(k.label, _filters.kinds.contains(k), AppColors.copperSecurity,
                onTap: () => _toggleKind(k))).toList(),
          ),
          const SizedBox(height: 12),
          // Quick flags
          Text('Filter by', style: AppTypography.textTheme.labelSmall?.copyWith(
            color: AppColors.onSurfaceVariant, letterSpacing: 0.1,
          )),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _buildChip('Favorites', _filters.onlyFavs, AppColors.strengthExcellent,
                  onTap: () => _setFlag('fav', !_filters.onlyFavs)),
              _buildChip('Has 2FA', _filters.onlyTotp, AppColors.copperSecurity,
                  onTap: () => _setFlag('totp', !_filters.onlyTotp)),
              _buildChip('Breached', _filters.onlyBreach, AppColors.strengthVeryWeak,
                  onTap: () => _setFlag('breached', !_filters.onlyBreach)),
              _buildChip('Expired', _filters.onlyExpired, AppColors.strengthWeak,
                  onTap: () => _setFlag('expired', !_filters.onlyExpired)),
              _buildChip('Expiring', _filters.onlyExpiringSoon, AppColors.strengthFair,
                  onTap: () => _setFlag('expiring', !_filters.onlyExpiringSoon)),
            ],
          ),
          const SizedBox(height: 12),
          // Smart prefix help
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.charcoalSoft,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Smart prefix search',
                    style: AppTypography.textTheme.labelSmall?.copyWith(
                        color: AppColors.onSurfaceVariant, letterSpacing: 0.1)),
                const SizedBox(height: 6),
                ...[
                  ('type:ssh', 'SSH keys'),
                  ('tag:work', "Tag 'work'"),
                  ('breached:yes', 'Breached entries'),
                  ('expired:yes', 'Expired passwords'),
                  ('totp:yes', 'Entries with 2FA'),
                  ('fav:yes', 'Starred entries'),
                ].map((e) => GestureDetector(
                  onTap: () {
                    final txt = _queryCtrl.text;
                    final newQ = txt.isEmpty ? e.$1 : '$txt ${e.$1}';
                    _queryCtrl.text = newQ;
                    _queryCtrl.selection = TextSelection.collapsed(offset: newQ.length);
                    _onQueryChanged(newQ);
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: RichText(
                      text: TextSpan(
                        children: [
                          TextSpan(text: e.$1, style: AppTypography.textTheme.labelSmall?.copyWith(
                            color: AppColors.copperSecurity, fontFamily: 'JetBrainsMono',
                          )),
                          TextSpan(text: '  - ${e.$2}', style: AppTypography.textTheme.labelSmall?.copyWith(
                            color: AppColors.onSurfaceVariant,
                          )),
                        ],
                      ),
                    ),
                  ),
                )),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

extension _EntryToSummary on Entry {
  EntrySummary toSummary() => EntrySummary(
    id: id, tier: tier, entryKind: entryKind,
    title: title, username: username,
    url: url, emoji: emoji, iconUrl: iconUrl, notes: notes,
    hasTotp: hasTotp, tags: tags, favorite: favorite,
    updatedAt: updatedAt,
    passwordAgeDays: updatedAt > 0
        ? (DateTime.now().millisecondsSinceEpoch ~/ 1000 - updatedAt) ~/ 86400 : 0,
    breachStatus: breachStatus,
    customFieldCount: customFields.length,
    attachmentCount: attachments.length,
  );
}

import 'package:flutter/material.dart';

import 'admin_delivery_center_api.dart';
import 'nigeria_states_lgas.dart';

const Color _officeGreen = Color(0xFF0B6E4F);

Future<String?> _showSearchablePicker(
  BuildContext context, {
  required String title,
  required List<String> items,
  String? selected,
}) async {
  String query = '';
  return showDialog<String>(
    context: context,
    builder: (BuildContext ctx) => StatefulBuilder(
      builder: (BuildContext ctx, StateSetter setDlg) {
        final List<String> filtered = query.isEmpty
            ? items
            : items.where((s) => s.toLowerCase().contains(query.toLowerCase())).toList();
        return AlertDialog(
          title: Text(title),
          content: SizedBox(
            width: 380,
            height: 400,
            child: Column(
              children: <Widget>[
                TextField(
                  autofocus: true,
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search, size: 18),
                    hintText: 'Search $title...',
                    isDense: true,
                    border: const OutlineInputBorder(),
                  ),
                  onChanged: (String v) => setDlg(() => query = v.trim()),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: filtered.isEmpty
                      ? const Center(child: Text('No matching location found.'))
                      : ListView.builder(
                          itemCount: filtered.length,
                          itemBuilder: (_, int i) {
                            final String item = filtered[i];
                            final bool isSel = item.toLowerCase() == (selected ?? '').toLowerCase();
                            return ListTile(
                              dense: true,
                              title: Text(
                                item,
                                style: TextStyle(fontWeight: isSel ? FontWeight.bold : FontWeight.normal),
                              ),
                              trailing: isSel ? const Icon(Icons.check, color: _officeGreen, size: 18) : null,
                              onTap: () => Navigator.pop(ctx, item),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
          actions: <Widget>[
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ],
        );
      },
    ),
  );
}

String? _matchCanonicalState(String raw) {
  final String norm = raw.trim().toLowerCase();
  if (norm.isEmpty) return null;
  for (final String st in nigeriaStatesList) {
    if (st.toLowerCase() == norm) return st;
  }
  if (norm == 'abuja' || norm == 'fct' || norm == 'fct abuja' || norm == 'federal capital territory') {
    for (final String st in nigeriaStatesList) {
      if (st.toLowerCase().contains('fct') || st.toLowerCase().contains('abuja')) return st;
    }
  }
  return null;
}

class AdminDeliveryOfficeDialog extends StatefulWidget {
  const AdminDeliveryOfficeDialog({
    super.key,
    required this.api,
    this.existing,
    this.onSuccessMessage,
  });

  final AdminDeliveryCenterApi api;
  final Map<String, dynamic>? existing;
  final ValueChanged<String>? onSuccessMessage;

  @override
  State<AdminDeliveryOfficeDialog> createState() => _AdminDeliveryOfficeDialogState();
}

class _AdminDeliveryOfficeDialogState extends State<AdminDeliveryOfficeDialog> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _addressCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _latCtrl;
  late final TextEditingController _lngCtrl;
  late final TextEditingController _landmarkCtrl;

  String? _selectedState;
  String? _selectedLga;
  bool _submitting = false;
  String _error = '';

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final Map<String, dynamic>? ex = widget.existing;
    final Map<String, dynamic> geo = ex != null && ex['geoLocation'] is Map
        ? Map<String, dynamic>.from(ex['geoLocation'] as Map)
        : <String, dynamic>{};

    _nameCtrl = TextEditingController(text: ex?['name']?.toString() ?? '');
    _addressCtrl = TextEditingController(text: ex?['address']?.toString() ?? '');
    _phoneCtrl = TextEditingController(text: ex?['contactPhone']?.toString() ?? '');
    _latCtrl = TextEditingController(text: geo['latitude'] != null ? '${geo['latitude']}' : '');
    _lngCtrl = TextEditingController(text: geo['longitude'] != null ? '${geo['longitude']}' : '');
    _landmarkCtrl = TextEditingController(text: geo['landmark']?.toString() ?? '');

    final String rawState = ex?['state']?.toString() ?? '';
    _selectedState = _matchCanonicalState(rawState);
    final String rawLga = ex?['lga']?.toString() ?? '';
    if (_selectedState != null && rawLga.isNotEmpty) {
      final List<String> lgas = nigeriaStatesAndLgas[_selectedState!] ?? const <String>[];
      _selectedLga = lgas.firstWhere(
        (l) => l.toLowerCase() == rawLga.toLowerCase(),
        orElse: () => rawLga,
      );
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _addressCtrl.dispose();
    _phoneCtrl.dispose();
    _latCtrl.dispose();
    _lngCtrl.dispose();
    _landmarkCtrl.dispose();
    super.dispose();
  }

  String? _validateForm() {
    if (_nameCtrl.text.trim().isEmpty) return 'Office name is required.';
    if (_addressCtrl.text.trim().isEmpty) return 'Office address is required.';
    if (_selectedState == null || _selectedState!.trim().isEmpty) return 'Please select a Nigerian State.';
    if (_selectedLga == null || _selectedLga!.trim().isEmpty) return 'Please select an LGA.';
    if (_phoneCtrl.text.trim().length < 7) return 'A valid office contact phone number is required.';

    final String latText = _latCtrl.text.trim();
    final String lngText = _lngCtrl.text.trim();
    if (latText.isNotEmpty || lngText.isNotEmpty) {
      if (latText.isEmpty || lngText.isEmpty) {
        return 'Enter both Latitude and Longitude, or leave both empty (GPS is optional).';
      }
      final double? lat = double.tryParse(latText);
      final double? lng = double.tryParse(lngText);
      if (lat == null || lat < -90 || lat > 90) {
        return 'Latitude must be a valid number between -90 and 90.';
      }
      if (lng == null || lng < -180 || lng > 180) {
        return 'Longitude must be a valid number between -180 and 180.';
      }
    }
    return null;
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final String? validationError = _validateForm();
    if (validationError != null) {
      setState(() => _error = validationError);
      return;
    }

    setState(() {
      _submitting = true;
      _error = '';
    });

    final String latText = _latCtrl.text.trim();
    final String lngText = _lngCtrl.text.trim();
    final Map<String, dynamic> payload = <String, dynamic>{
      'name': _nameCtrl.text.trim(),
      'address': _addressCtrl.text.trim(),
      'state': _selectedState!.trim(),
      'lga': _selectedLga!.trim(),
      'contactPhone': _phoneCtrl.text.trim(),
      'landmark': _landmarkCtrl.text.trim(),
      if (latText.isNotEmpty && lngText.isNotEmpty) 'latitude': double.parse(latText),
      if (latText.isNotEmpty && lngText.isNotEmpty) 'longitude': double.parse(lngText),
      if (_isEdit && latText.isEmpty && lngText.isEmpty) 'latitude': null,
      if (_isEdit && latText.isEmpty && lngText.isEmpty) 'longitude': null,
    };

    try {
      final Map<String, dynamic> saved = _isEdit
          ? await widget.api.updateOffice(widget.existing!['_id'].toString(), payload)
          : await widget.api.createOffice(payload);
      final String code = '${saved['officeId'] ?? saved['officeCode'] ?? ''}';
      widget.onSuccessMessage?.call(
        _isEdit
            ? 'Delivery office "${saved['name']}" updated.'
            : 'Delivery office "${saved['name']}" created (ID: $code).',
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final List<String> availableLgas = _selectedState != null
        ? (nigeriaStatesAndLgas[_selectedState!] ?? const <String>[])
        : const <String>[];

    return AlertDialog(
      title: Row(
        children: <Widget>[
          const Icon(Icons.add_business, color: _officeGreen),
          const SizedBox(width: 8),
          Expanded(child: Text(_isEdit ? 'Edit Delivery Office' : 'Create Delivery Office')),
        ],
      ),
      content: SizedBox(
        width: 500,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              if (_error.isNotEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  margin: const EdgeInsets.only(bottom: 10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFEBEE),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.red.shade300),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Icon(Icons.error_outline, color: Colors.red.shade700, size: 18),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _error,
                          style: TextStyle(color: Colors.red.shade900, fontSize: 12.5, fontWeight: FontWeight.w500),
                        ),
                      ),
                    ],
                  ),
                ),
              TextField(
                controller: _nameCtrl,
                enabled: !_submitting,
                decoration: const InputDecoration(labelText: 'Office Name *', hintText: 'e.g. Kano Central Delivery Office'),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _addressCtrl,
                enabled: !_submitting,
                decoration: const InputDecoration(labelText: 'Office Address *', hintText: 'Street, building, area'),
              ),
              const SizedBox(height: 12),
              Row(
                children: <Widget>[
                  Expanded(
                    child: InkWell(
                      onTap: _submitting
                          ? null
                          : () async {
                              final String? picked = await _showSearchablePicker(
                                context,
                                title: 'Select State (36 States + FCT)',
                                items: nigeriaStatesList,
                                selected: _selectedState,
                              );
                              if (picked != null && mounted) {
                                setState(() {
                                  _selectedState = picked;
                                  _selectedLga = null;
                                  _error = '';
                                });
                              }
                            },
                      child: InputDecorator(
                        decoration: const InputDecoration(
                          labelText: 'State *',
                          border: OutlineInputBorder(),
                          suffixIcon: Icon(Icons.arrow_drop_down),
                          isDense: true,
                        ),
                        child: Text(
                          _selectedState ?? 'Tap to search State...',
                          style: TextStyle(color: _selectedState == null ? Colors.black45 : Colors.black87),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: InkWell(
                      onTap: (_submitting || _selectedState == null)
                          ? null
                          : () async {
                              final String? picked = await _showSearchablePicker(
                                context,
                                title: 'Select LGA ($_selectedState)',
                                items: availableLgas,
                                selected: _selectedLga,
                              );
                              if (picked != null && mounted) {
                                setState(() {
                                  _selectedLga = picked;
                                  _error = '';
                                });
                              }
                            },
                      child: InputDecorator(
                        decoration: InputDecoration(
                          labelText: 'LGA *',
                          border: const OutlineInputBorder(),
                          suffixIcon: const Icon(Icons.arrow_drop_down),
                          isDense: true,
                          enabled: _selectedState != null,
                        ),
                        child: Text(
                          _selectedLga ?? (_selectedState == null ? 'Select State first' : 'Tap to search LGA...'),
                          style: TextStyle(color: _selectedLga == null ? Colors.black45 : Colors.black87),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _phoneCtrl,
                enabled: !_submitting,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(labelText: 'Office Contact Phone *', hintText: 'e.g. 08030001234'),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _landmarkCtrl,
                enabled: !_submitting,
                decoration: const InputDecoration(labelText: 'Geographical Landmark (optional)', hintText: 'e.g. Opposite Central Mosque'),
              ),
              const SizedBox(height: 10),
              const Text(
                'GPS Coordinates (optional — leave empty if unavailable)',
                style: TextStyle(fontSize: 12, color: Colors.black54, fontWeight: FontWeight.w500),
              ),
              const SizedBox(height: 4),
              Row(
                children: <Widget>[
                  Expanded(
                    child: TextField(
                      controller: _latCtrl,
                      enabled: !_submitting,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                      decoration: const InputDecoration(labelText: 'Latitude (optional)', hintText: 'e.g. 12.0022'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _lngCtrl,
                      enabled: !_submitting,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                      decoration: const InputDecoration(labelText: 'Longitude (optional)', hintText: 'e.g. 8.5919'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: _submitting ? null : () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(backgroundColor: _officeGreen, foregroundColor: Colors.white),
          onPressed: _submitting ? null : _submit,
          icon: _submitting
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                )
              : const Icon(Icons.check, size: 18),
          label: Text(_submitting ? (_isEdit ? 'Saving...' : 'Creating...') : (_isEdit ? 'Save Office' : 'Create Office')),
        ),
      ],
    );
  }
}

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'admin_delivery_document_actions.dart' as doc_actions;

class AdminRiderWithdrawalsScreen extends StatefulWidget {
  const AdminRiderWithdrawalsScreen({
    super.key,
  });

  @override
  State<AdminRiderWithdrawalsScreen> createState() =>
      _AdminRiderWithdrawalsScreenState();
}

class _AdminRiderWithdrawalsScreenState
    extends State<AdminRiderWithdrawalsScreen> {
  static const String baseUrl = 'https://api.servicepay.ng/api';

  static const Color primaryColor = Color(0xFF0F766E);

  final TextEditingController searchController = TextEditingController();

  List<Map<String, dynamic>> withdrawals = <Map<String, dynamic>>[];

  Map<String, dynamic> summary = <String, dynamic>{};

  bool isLoading = true;
  bool isRefreshing = false;
  bool isProcessingAction = false;

  String selectedStatus = 'ALL';
  String errorMessage = '';
  DateTime? filterStartDate;
  DateTime? filterEndDate;

  bool withdrawalControlEnabled = true;
  bool isSavingControl = false;
  bool isExportingCsv = false;
  final TextEditingController minWithdrawalController = TextEditingController(text: '1000');
  final TextEditingController maxWithdrawalController = TextEditingController(text: '500000');
  final TextEditingController feeController = TextEditingController(text: '0');

  final List<String> statuses = const [
    'ALL',
    'PENDING',
    'APPROVED',
    'PROCESSING',
    'PAID',
    'REJECTED',
    'FAILED',
    'CANCELLED',
  ];

  @override
  void initState() {
    super.initState();
    loadWithdrawals();
    _loadWithdrawalControl();
  }

  @override
  void dispose() {
    searchController.dispose();
    minWithdrawalController.dispose();
    maxWithdrawalController.dispose();
    feeController.dispose();
    super.dispose();
  }

  Future<void> _loadWithdrawalControl() async {
    try {
      final String token = await getToken();
      if (token.isEmpty) return;
      final http.Response res = await http.get(
        Uri.parse('$baseUrl/admin/rider-withdrawal-control'),
        headers: {'Accept': 'application/json', 'Authorization': 'Bearer $token'},
      ).timeout(const Duration(seconds: 20));
      if (res.statusCode < 200 || res.statusCode >= 300) return;
      final Map<String, dynamic> body = decodeResponse(res);
      final Map<String, dynamic> data = mapFromDynamic(body['data']);
      if (!mounted) return;
      setState(() {
        withdrawalControlEnabled = data['enabled'] != false;
        if (data['minimumWithdrawal'] != null) {
          minWithdrawalController.text = number(data['minimumWithdrawal']).toStringAsFixed(0);
        }
        if (data['maximumWithdrawal'] != null) {
          maxWithdrawalController.text = number(data['maximumWithdrawal']).toStringAsFixed(0);
        }
        if (data['withdrawalFee'] != null) {
          feeController.text = number(data['withdrawalFee']).toStringAsFixed(0);
        }
      });
    } catch (_) {}
  }

  Future<void> _saveWithdrawalControl({bool? overrideEnabled}) async {
    if (isSavingControl) return;
    final double? minW = double.tryParse(minWithdrawalController.text.trim());
    final double? maxW = double.tryParse(maxWithdrawalController.text.trim());
    final double? fee = double.tryParse(feeController.text.trim());
    if (minW == null || minW < 0 || maxW == null || maxW < minW || fee == null || fee < 0) {
      showMessage('Enter valid non-negative minimum, maximum (>= min), and fee amounts.');
      return;
    }
    setState(() => isSavingControl = true);
    try {
      final String token = await getToken();
      final bool nextEnabled = overrideEnabled ?? withdrawalControlEnabled;
      final http.Response res = await http.patch(
        Uri.parse('$baseUrl/admin/rider-withdrawal-control'),
        headers: {
          'Accept': 'application/json',
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode({
          'enabled': nextEnabled,
          'minimumWithdrawal': minW,
          'maximumWithdrawal': maxW,
          'withdrawalFee': fee,
          'reason': 'Updated from Head Office Rider Withdrawals screen',
        }),
      ).timeout(const Duration(seconds: 20));
      final Map<String, dynamic> body = decodeResponse(res);
      if (res.statusCode < 200 || res.statusCode >= 300) {
        showMessage(text(body['message'], fallback: 'Unable to save Rider withdrawal settings.'));
        return;
      }
      if (mounted) {
        setState(() => withdrawalControlEnabled = nextEnabled);
        showMessage(text(body['message'], fallback: 'Rider withdrawal settings saved.'), isError: false);
      }
    } catch (e) {
      showMessage('Unable to save settings: $e');
    } finally {
      if (mounted) setState(() => isSavingControl = false);
    }
  }

  Future<void> _pickDateRange() async {
    final now = DateTime.now();
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 2),
      lastDate: now,
    );
    if (range == null) return;
    setState(() {
      filterStartDate = range.start;
      filterEndDate = range.end;
    });
    loadWithdrawals();
  }

  Future<void> _exportCsv() async {
    if (isExportingCsv) return;
    setState(() => isExportingCsv = true);
    try {
      final String token = await getToken();
      final Map<String, String> qp = <String, String>{};
      if (selectedStatus != 'ALL') qp['status'] = selectedStatus;
      if (filterStartDate != null) qp['startDate'] = filterStartDate!.toIso8601String().split('T').first;
      if (filterEndDate != null) qp['endDate'] = filterEndDate!.toIso8601String().split('T').first;
      final Uri uri = Uri.parse('$baseUrl/rider/admin/withdrawals/export.csv').replace(queryParameters: qp);
      final http.Response res = await http.get(
        uri,
        headers: {'Authorization': 'Bearer $token', 'Accept': 'text/csv'},
      ).timeout(const Duration(seconds: 25));
      if (res.statusCode < 200 || res.statusCode >= 300) {
        showMessage('Unable to export CSV report right now.');
        return;
      }
      final String msg = await doc_actions.downloadDeliveryPdfBytes(
        Uint8List.fromList(res.bodyBytes),
        'servicepay-rider-withdrawals-${DateTime.now().toIso8601String().split('T').first}.csv',
      );
      showMessage(msg, isError: false);
    } catch (e) {
      showMessage('Export failed: $e');
    } finally {
      if (mounted) setState(() => isExportingCsv = false);
    }
  }

  Map<String, dynamic> mapFromDynamic(
    dynamic value,
  ) {
    if (value is Map) {
      return Map<String, dynamic>.from(
        value,
      );
    }

    return <String, dynamic>{};
  }

  List<Map<String, dynamic>> listFromDynamic(
    dynamic value,
  ) {
    if (value is! List) {
      return <Map<String, dynamic>>[];
    }

    return value
        .whereType<Map>()
        .map(
          (Map item) => Map<String, dynamic>.from(
            item,
          ),
        )
        .toList();
  }

  String text(
    dynamic value, {
    String fallback = '',
  }) {
    final String result = value?.toString().trim() ?? '';

    return result.isEmpty ? fallback : result;
  }

  double number(
    dynamic value,
  ) {
    return double.tryParse(
          value?.toString() ?? '0',
        ) ??
        0;
  }

  Map<String, dynamic> decodeResponse(
    http.Response response,
  ) {
    final String body = response.body.trim();

    if (body.isEmpty) {
      return <String, dynamic>{};
    }

    final dynamic decoded = jsonDecode(body);

    return mapFromDynamic(decoded);
  }

  Future<String> getToken() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();

    const List<String> tokenKeys = [
      'auth_token',
      'token',
      'access_token',
      'accessToken',
      'jwt_token',
      'jwt',
    ];

    for (final String key in tokenKeys) {
      String token = prefs.getString(key)?.trim() ?? '';

      if (token.toLowerCase().startsWith(
            'bearer ',
          )) {
        token = token.substring(7).trim();
      }

      if (token.isNotEmpty) {
        return token;
      }
    }

    return '';
  }

  void showMessage(
    String message, {
    bool isError = true,
  }) {
    if (!mounted) {
      return;
    }

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
          backgroundColor: isError ? Colors.red.shade700 : primaryColor,
        ),
      );
  }

  Future<void> loadWithdrawals({
    bool refresh = false,
  }) async {
    if (mounted) {
      setState(() {
        if (refresh) {
          isRefreshing = true;
        } else {
          isLoading = true;
        }

        errorMessage = '';
      });
    }

    try {
      final String token = await getToken();

      if (token.isEmpty) {
        throw Exception(
          'Admin login token was not found.',
        );
      }

      final Map<String, String> queryParameters = <String, String>{
        'limit': '100',
      };

      if (selectedStatus != 'ALL') {
        queryParameters['status'] = selectedStatus;
      }

      final String search = searchController.text.trim();

      if (search.isNotEmpty) {
        queryParameters['search'] = search;
      }
      if (filterStartDate != null) {
        queryParameters['startDate'] = filterStartDate!.toIso8601String().split('T').first;
      }
      if (filterEndDate != null) {
        queryParameters['endDate'] = filterEndDate!.toIso8601String().split('T').first;
      }

      final Uri endpoint = Uri.parse(
        '$baseUrl/rider/admin/withdrawals',
      ).replace(
        queryParameters: queryParameters,
      );

      final http.Response response = await http.get(
        endpoint,
        headers: {
          'Accept': 'application/json',
          'Authorization': 'Bearer $token',
        },
      ).timeout(
        const Duration(
          seconds: 40,
        ),
      );

      final Map<String, dynamic> root = decodeResponse(response);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception(
          text(
            root['message'],
            fallback: 'Unable to load Rider withdrawals.',
          ),
        );
      }

      final Map<String, dynamic> data = mapFromDynamic(
        root['data'],
      );

      final List<Map<String, dynamic>> loadedWithdrawals = listFromDynamic(
        data['withdrawals'] ?? root['withdrawals'],
      );

      final Map<String, dynamic> loadedSummary = mapFromDynamic(
        data['summary'],
      );

      if (!mounted) {
        return;
      }

      setState(() {
        withdrawals = loadedWithdrawals;

        summary = loadedSummary;

        isLoading = false;
        isRefreshing = false;
      });
    } on TimeoutException {
      if (!mounted) {
        return;
      }

      setState(() {
        isLoading = false;
        isRefreshing = false;
        errorMessage = 'The server took too long to respond.';
      });
    } on FormatException {
      if (!mounted) {
        return;
      }

      setState(() {
        isLoading = false;
        isRefreshing = false;
        errorMessage = 'The server returned an invalid response.';
      });
    } catch (error) {
      if (!mounted) {
        return;
      }

      setState(() {
        isLoading = false;
        isRefreshing = false;
        errorMessage = error.toString().replaceFirst(
              'Exception: ',
              '',
            );
      });
    }
  }

  String formatMoney(
    dynamic value,
  ) {
    return '₦${number(value).toStringAsFixed(2)}';
  }

  String formatStatus(
    String status,
  ) {
    return status
        .replaceAll('_', ' ')
        .split(' ')
        .map(
          (String word) => word.isEmpty
              ? word
              : '${word[0].toUpperCase()}'
                  '${word.substring(1).toLowerCase()}',
        )
        .join(' ');
  }

  String formatDate(
    dynamic value,
  ) {
    final DateTime? parsed = DateTime.tryParse(
      value?.toString() ?? '',
    );

    if (parsed == null) {
      return 'Not available';
    }

    final DateTime local = parsed.toLocal();

    return '${local.day.toString().padLeft(2, '0')}/'
        '${local.month.toString().padLeft(2, '0')}/'
        '${local.year} '
        '${local.hour.toString().padLeft(2, '0')}:'
        '${local.minute.toString().padLeft(2, '0')}';
  }

  Color statusColor(
    String status,
  ) {
    switch (status.toUpperCase()) {
      case 'PAID':
        return Colors.green;

      case 'APPROVED':
        return Colors.blue;

      case 'PROCESSING':
        return Colors.deepPurple;

      case 'REJECTED':
      case 'FAILED':
      case 'CANCELLED':
        return Colors.red;

      default:
        return Colors.orange;
    }
  }

  Map<String, dynamic> riderData(
    Map<String, dynamic> withdrawal,
  ) {
    return mapFromDynamic(
      withdrawal['riderId'],
    );
  }

  String riderName(
    Map<String, dynamic> withdrawal,
  ) {
    final Map<String, dynamic> rider = riderData(withdrawal);

    return text(
      rider['fullName'],
      fallback: 'Delivery Rider',
    );
  }

  String riderCode(
    Map<String, dynamic> withdrawal,
  ) {
    final Map<String, dynamic> rider = riderData(withdrawal);

    return text(
      rider['riderId'],
      fallback: 'No Rider ID',
    );
  }

  String riderPhone(
    Map<String, dynamic> withdrawal,
  ) {
    final Map<String, dynamic> rider = riderData(withdrawal);

    return text(
      rider['phone'],
      fallback: 'Not available',
    );
  }

  Map<String, dynamic> statusSummary(
    String status,
  ) {
    return mapFromDynamic(
      summary[status],
    );
  }

  Widget buildSummaryCard({
    required String title,
    required String status,
    required IconData icon,
  }) {
    final Map<String, dynamic> data = statusSummary(status);

    return Container(
      width: 165,
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(
          color: const Color(0xFFE2E8F0),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            icon,
            color: statusColor(status),
          ),
          const SizedBox(height: 10),
          Text(
            title,
            style: const TextStyle(
              color: Colors.black54,
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            '${data['count'] ?? 0}',
            style: const TextStyle(
              fontSize: 21,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              formatMoney(
                data['amount'],
              ),
              style: TextStyle(
                color: statusColor(status),
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<String?> requestReason({
    required String title,
    required String hint,
  }) async {
    final TextEditingController controller = TextEditingController();

    final String? result = await showDialog<String>(
      context: context,
      builder: (
        BuildContext dialogContext,
      ) {
        return AlertDialog(
          title: Text(title),
          content: TextField(
            controller: controller,
            maxLines: 4,
            decoration: InputDecoration(
              labelText: 'Reason',
              hintText: hint,
              border: const OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(
                  dialogContext,
                );
              },
              child: const Text(
                'Cancel',
              ),
            ),
            FilledButton(
              onPressed: () {
                Navigator.pop(
                  dialogContext,
                  controller.text.trim(),
                );
              },
              style: FilledButton.styleFrom(
                backgroundColor: primaryColor,
              ),
              child: const Text(
                'Continue',
              ),
            ),
          ],
        );
      },
    );

    controller.dispose();

    return result;
  }

  Future<Map<String, String>?> requestPaymentDetails() async {
    final TextEditingController referenceController = TextEditingController();

    final TextEditingController noteController = TextEditingController();

    final Map<String, String>? result = await showDialog<Map<String, String>>(
      context: context,
      builder: (
        BuildContext dialogContext,
      ) {
        return AlertDialog(
          title: const Text(
            'Payment Details',
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: referenceController,
                  decoration: const InputDecoration(
                    labelText: 'Payment reference',
                    hintText: 'Bank or provider reference',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(
                  height: 14,
                ),
                TextField(
                  controller: noteController,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Admin note',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(
                  dialogContext,
                );
              },
              child: const Text(
                'Cancel',
              ),
            ),
            FilledButton(
              onPressed: () {
                Navigator.pop(
                  dialogContext,
                  <String, String>{
                    'reference': referenceController.text.trim(),
                    'note': noteController.text.trim(),
                  },
                );
              },
              style: FilledButton.styleFrom(
                backgroundColor: primaryColor,
              ),
              child: const Text(
                'Continue',
              ),
            ),
          ],
        );
      },
    );

    referenceController.dispose();
    noteController.dispose();

    return result;
  }

  Future<bool> confirmAction({
    required String title,
    required String message,
    Color color = primaryColor,
  }) async {
    return await showDialog<bool>(
          context: context,
          builder: (
            BuildContext dialogContext,
          ) {
            return AlertDialog(
              title: Text(title),
              content: Text(message),
              actions: [
                TextButton(
                  onPressed: () {
                    Navigator.pop(
                      dialogContext,
                      false,
                    );
                  },
                  child: const Text(
                    'Cancel',
                  ),
                ),
                FilledButton(
                  onPressed: () {
                    Navigator.pop(
                      dialogContext,
                      true,
                    );
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: color,
                  ),
                  child: const Text(
                    'Confirm',
                  ),
                ),
              ],
            );
          },
        ) ??
        false;
  }

  Future<void> performAction({
    required Map<String, dynamic> withdrawal,
    required String action,
    Map<String, dynamic>? payload,
  }) async {
    if (isProcessingAction) {
      return;
    }

    final String withdrawalId = text(
      withdrawal['_id'] ?? withdrawal['id'],
    );

    if (withdrawalId.isEmpty) {
      showMessage(
        'Invalid withdrawal ID.',
      );
      return;
    }

    setState(() {
      isProcessingAction = true;
    });

    try {
      final String token = await getToken();

      if (token.isEmpty) {
        throw Exception(
          'Admin login token was not found.',
        );
      }

      final http.Response response = await http
          .patch(
            Uri.parse(
              '$baseUrl/rider/admin/withdrawals/'
              '$withdrawalId/$action',
            ),
            headers: {
              'Accept': 'application/json',
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: jsonEncode(
              payload ?? <String, dynamic>{},
            ),
          )
          .timeout(
            const Duration(
              seconds: 45,
            ),
          );

      final Map<String, dynamic> root = decodeResponse(response);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception(
          text(
            root['message'],
            fallback: 'Unable to update withdrawal.',
          ),
        );
      }

      showMessage(
        text(
          root['message'],
          fallback: 'Withdrawal updated successfully.',
        ),
        isError: false,
      );

      await loadWithdrawals(
        refresh: true,
      );
    } on TimeoutException {
      showMessage(
        'The server took too long to respond.',
      );
    } on FormatException {
      showMessage(
        'The server returned an invalid response.',
      );
    } catch (error) {
      showMessage(
        error.toString().replaceFirst(
              'Exception: ',
              '',
            ),
      );
    } finally {
      if (mounted) {
        setState(() {
          isProcessingAction = false;
        });
      }
    }
  }

  Future<void> approve(
    Map<String, dynamic> withdrawal,
  ) async {
    final bool confirmed = await confirmAction(
      title: 'Approve Withdrawal',
      message:
          'Approve ${formatMoney(withdrawal['amount'])} for ${riderName(withdrawal)}?',
    );

    if (!confirmed) {
      return;
    }

    await performAction(
      withdrawal: withdrawal,
      action: 'approve',
    );
  }

  Future<void> reject(
    Map<String, dynamic> withdrawal,
  ) async {
    final String? reason = await requestReason(
      title: 'Reject Withdrawal',
      hint: 'Explain why this withdrawal is rejected.',
    );

    if (reason == null || reason.length < 3) {
      return;
    }

    await performAction(
      withdrawal: withdrawal,
      action: 'reject',
      payload: {
        'reason': reason,
      },
    );
  }

  Future<void> markProcessing(
    Map<String, dynamic> withdrawal,
  ) async {
    final Map<String, String>? details = await requestPaymentDetails();

    if (details == null) {
      return;
    }

    await performAction(
      withdrawal: withdrawal,
      action: 'processing',
      payload: {
        'provider': 'MANUAL',
        'providerReference': details['reference'],
        'adminNote': details['note'],
      },
    );
  }

  Future<void> markPaid(
    Map<String, dynamic> withdrawal,
  ) async {
    final Map<String, String>? details = await requestPaymentDetails();

    if (details == null) {
      return;
    }

    final bool confirmed = await confirmAction(
      title: 'Confirm Rider Payment',
      message:
          'Confirm that ${formatMoney(withdrawal['amount'])} has been paid to ${riderName(withdrawal)}.',
      color: Colors.green,
    );

    if (!confirmed) {
      return;
    }

    await performAction(
      withdrawal: withdrawal,
      action: 'paid',
      payload: {
        'provider': 'MANUAL',
        'providerReference': details['reference'],
        'adminNote': details['note'],
      },
    );
  }

  Future<void> markFailed(
    Map<String, dynamic> withdrawal,
  ) async {
    final String? reason = await requestReason(
      title: 'Payment Failed',
      hint: 'Enter the payment failure reason.',
    );

    if (reason == null || reason.length < 3) {
      return;
    }

    await performAction(
      withdrawal: withdrawal,
      action: 'failed',
      payload: {
        'reason': reason,
      },
    );
  }

  Widget buildActionButtons(
    Map<String, dynamic> withdrawal,
  ) {
    final String status = text(
      withdrawal['status'],
      fallback: 'PENDING',
    ).toUpperCase();

    if (status == 'PENDING') {
      return Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: isProcessingAction
                  ? null
                  : () {
                      reject(
                        withdrawal,
                      );
                    },
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.red,
                side: const BorderSide(
                  color: Colors.red,
                ),
              ),
              icon: const Icon(
                Icons.close_rounded,
              ),
              label: const Text(
                'Reject',
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: FilledButton.icon(
              onPressed: isProcessingAction
                  ? null
                  : () {
                      approve(
                        withdrawal,
                      );
                    },
              style: FilledButton.styleFrom(
                backgroundColor: primaryColor,
              ),
              icon: const Icon(
                Icons.check_rounded,
              ),
              label: const Text(
                'Approve',
              ),
            ),
          ),
        ],
      );
    }

    if (status == 'APPROVED') {
      return Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: isProcessingAction
                  ? null
                  : () {
                      reject(
                        withdrawal,
                      );
                    },
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.red,
              ),
              icon: const Icon(
                Icons.close_rounded,
              ),
              label: const Text(
                'Reject',
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: FilledButton.icon(
              onPressed: isProcessingAction
                  ? null
                  : () {
                      markProcessing(
                        withdrawal,
                      );
                    },
              style: FilledButton.styleFrom(
                backgroundColor: Colors.deepPurple,
              ),
              icon: const Icon(
                Icons.sync_rounded,
              ),
              label: const Text(
                'Processing',
              ),
            ),
          ),
        ],
      );
    }

    if (status == 'PROCESSING') {
      return Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: isProcessingAction
                  ? null
                  : () {
                      markFailed(
                        withdrawal,
                      );
                    },
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.red,
              ),
              icon: const Icon(
                Icons.error_outline,
              ),
              label: const Text(
                'Failed',
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: FilledButton.icon(
              onPressed: isProcessingAction
                  ? null
                  : () {
                      markPaid(
                        withdrawal,
                      );
                    },
              style: FilledButton.styleFrom(
                backgroundColor: Colors.green,
              ),
              icon: const Icon(
                Icons.check_circle_outline,
              ),
              label: const Text(
                'Mark Paid',
              ),
            ),
          ),
        ],
      );
    }

    return const SizedBox.shrink();
  }

  Widget buildWithdrawalCard(
    Map<String, dynamic> withdrawal,
  ) {
    final String status = text(
      withdrawal['status'],
      fallback: 'PENDING',
    ).toUpperCase();

    final String bankName = text(
      withdrawal['bankName'],
      fallback: 'Bank',
    );

    final String accountNumber = text(
      withdrawal['accountNumber'],
    );

    final String accountName = text(
      withdrawal['accountName'],
    );

    final String reference = text(
      withdrawal['reference'],
    );

    final String reason = text(
      withdrawal['rejectionReason'] ?? withdrawal['failureReason'],
    );

    return Card(
      margin: const EdgeInsets.only(
        bottom: 14,
      ),
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(
          color: Color(0xFFE2E8F0),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: statusColor(status).withValues(
                    alpha: 0.12,
                  ),
                  child: Icon(
                    Icons.payments_outlined,
                    color: statusColor(status),
                  ),
                ),
                const SizedBox(
                  width: 11,
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        formatMoney(
                          withdrawal['amount'],
                        ),
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        riderName(
                          withdrawal,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: statusColor(status).withValues(
                      alpha: 0.12,
                    ),
                    borderRadius: BorderRadius.circular(
                      20,
                    ),
                  ),
                  child: Text(
                    formatStatus(status),
                    style: TextStyle(
                      color: statusColor(status),
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(
              height: 14,
            ),
            _WithdrawalDetailRow(
              label: 'Rider ID',
              value: riderCode(withdrawal),
            ),
            _WithdrawalDetailRow(
              label: 'Phone',
              value: riderPhone(withdrawal),
            ),
            _WithdrawalDetailRow(
              label: 'Bank',
              value: bankName,
            ),
            _WithdrawalDetailRow(
              label: 'Account Number',
              value: accountNumber,
            ),
            _WithdrawalDetailRow(
              label: 'Account Name',
              value: accountName,
            ),
            _WithdrawalDetailRow(
              label: 'Requested',
              value: formatDate(
                withdrawal['requestedAt'] ?? withdrawal['createdAt'],
              ),
            ),
            if (reference.isNotEmpty)
              _WithdrawalDetailRow(
                label: 'Reference',
                value: reference,
              ),
            if (reason.isNotEmpty) ...[
              const SizedBox(
                height: 8,
              ),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(
                  11,
                ),
                decoration: BoxDecoration(
                  color: Colors.red.withValues(
                    alpha: 0.07,
                  ),
                  borderRadius: BorderRadius.circular(
                    11,
                  ),
                ),
                child: Text(
                  reason,
                  style: const TextStyle(
                    color: Colors.red,
                  ),
                ),
              ),
            ],
            if ([
              'PENDING',
              'APPROVED',
              'PROCESSING',
            ].contains(status)) ...[
              const SizedBox(
                height: 15,
              ),
              buildActionButtons(
                withdrawal,
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(
    BuildContext context,
  ) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FA),
      body: SafeArea(
        child: isLoading
            ? const Center(
                child: CircularProgressIndicator(),
              )
            : RefreshIndicator(
                onRefresh: () {
                  return loadWithdrawals(
                    refresh: true,
                  );
                },
                child: ListView(
                  padding: const EdgeInsets.all(
                    16,
                  ),
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Rider Withdrawals',
                            style: TextStyle(
                              fontSize: 23,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Refresh',
                          onPressed: isRefreshing
                              ? null
                              : () {
                                  loadWithdrawals(
                                    refresh: true,
                                  );
                                },
                          icon: isRefreshing
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(
                                  Icons.refresh_rounded,
                                ),
                        ),
                      ],
                    ),
                    const SizedBox(
                      height: 15,
                    ),
                    SizedBox(
                      height: 142,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          buildSummaryCard(
                            title: 'Pending',
                            status: 'PENDING',
                            icon: Icons.hourglass_top_rounded,
                          ),
                          const SizedBox(
                            width: 10,
                          ),
                          buildSummaryCard(
                            title: 'Processing',
                            status: 'PROCESSING',
                            icon: Icons.sync_rounded,
                          ),
                          const SizedBox(
                            width: 10,
                          ),
                          buildSummaryCard(
                            title: 'Paid',
                            status: 'PAID',
                            icon: Icons.check_circle_outline,
                          ),
                          const SizedBox(
                            width: 10,
                          ),
                          buildSummaryCard(
                            title: 'Rejected',
                            status: 'REJECTED',
                            icon: Icons.cancel_outlined,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(
                      height: 18,
                    ),
                    TextField(
                      controller: searchController,
                      textInputAction: TextInputAction.search,
                      onSubmitted: (_) {
                        loadWithdrawals();
                      },
                      decoration: InputDecoration(
                        hintText: 'Search reference, account or bank',
                        prefixIcon: const Icon(
                          Icons.search_rounded,
                        ),
                        suffixIcon: IconButton(
                          onPressed: () {
                            searchController.clear();

                            loadWithdrawals();
                          },
                          icon: const Icon(
                            Icons.close_rounded,
                          ),
                        ),
                        filled: true,
                        fillColor: Colors.white,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(
                            15,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(
                      height: 13,
                    ),
                    // Head Office Rider Withdrawal Policy Controls & Report Actions
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(15),
                        border: Border.all(color: const Color(0xFFDCEEE4)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Expanded(
                                child: Text(
                                  'Rider Withdrawal Controls',
                                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                                ),
                              ),
                              Switch(
                                value: withdrawalControlEnabled,
                                activeColor: primaryColor,
                                onChanged: isSavingControl
                                    ? null
                                    : (v) => _saveWithdrawalControl(overrideEnabled: v),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: minWithdrawalController,
                                  keyboardType: TextInputType.number,
                                  decoration: const InputDecoration(
                                    labelText: 'Min (₦)',
                                    isDense: true,
                                    border: OutlineInputBorder(),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: TextField(
                                  controller: maxWithdrawalController,
                                  keyboardType: TextInputType.number,
                                  decoration: const InputDecoration(
                                    labelText: 'Max (₦)',
                                    isDense: true,
                                    border: OutlineInputBorder(),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: TextField(
                                  controller: feeController,
                                  keyboardType: TextInputType.number,
                                  decoration: const InputDecoration(
                                    labelText: 'Fee (₦)',
                                    isDense: true,
                                    border: OutlineInputBorder(),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              FilledButton.icon(
                                style: FilledButton.styleFrom(backgroundColor: primaryColor),
                                onPressed: isSavingControl ? null : _saveWithdrawalControl,
                                icon: const Icon(Icons.save_outlined, size: 16),
                                label: Text(isSavingControl ? 'Saving...' : 'Save Limits & Fee'),
                              ),
                              OutlinedButton.icon(
                                onPressed: _pickDateRange,
                                icon: const Icon(Icons.date_range_rounded, size: 16),
                                label: Text(filterStartDate == null ? 'Filter Date' : 'Date Filtered ✓'),
                              ),
                              if (filterStartDate != null)
                                TextButton(
                                  onPressed: () {
                                    setState(() {
                                      filterStartDate = null;
                                      filterEndDate = null;
                                    });
                                    loadWithdrawals();
                                  },
                                  child: const Text('Clear Date'),
                                ),
                              OutlinedButton.icon(
                                onPressed: isExportingCsv ? null : _exportCsv,
                                icon: const Icon(Icons.download_rounded, size: 16),
                                label: Text(isExportingCsv ? 'Exporting...' : 'Export CSV'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(
                      height: 13,
                    ),
                    SizedBox(
                      height: 42,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: statuses.map(
                          (
                            String status,
                          ) {
                            final bool selected = selectedStatus == status;

                            return Padding(
                              padding: const EdgeInsets.only(
                                right: 8,
                              ),
                              child: ChoiceChip(
                                selected: selected,
                                label: Text(
                                  formatStatus(
                                    status,
                                  ),
                                ),
                                selectedColor: primaryColor,
                                labelStyle: TextStyle(
                                  color:
                                      selected ? Colors.white : Colors.black54,
                                  fontWeight: FontWeight.w700,
                                ),
                                onSelected: (_) {
                                  setState(() {
                                    selectedStatus = status;
                                  });

                                  loadWithdrawals();
                                },
                              ),
                            );
                          },
                        ).toList(),
                      ),
                    ),
                    const SizedBox(
                      height: 16,
                    ),
                    if (errorMessage.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.all(
                          16,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.red.withValues(
                            alpha: 0.08,
                          ),
                          borderRadius: BorderRadius.circular(
                            14,
                          ),
                        ),
                        child: Column(
                          children: [
                            Text(
                              errorMessage,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Colors.red,
                              ),
                            ),
                            const SizedBox(
                              height: 10,
                            ),
                            FilledButton(
                              onPressed: loadWithdrawals,
                              child: const Text(
                                'Try Again',
                              ),
                            ),
                          ],
                        ),
                      )
                    else if (withdrawals.isEmpty)
                      Container(
                        padding: const EdgeInsets.all(
                          30,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(
                            18,
                          ),
                        ),
                        child: const Column(
                          children: [
                            Icon(
                              Icons.payments_outlined,
                              size: 50,
                              color: Colors.grey,
                            ),
                            SizedBox(
                              height: 10,
                            ),
                            Text(
                              'No Rider withdrawal request found.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      ...withdrawals.map(
                        buildWithdrawalCard,
                      ),
                    const SizedBox(
                      height: 40,
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}

class _WithdrawalDetailRow extends StatelessWidget {
  const _WithdrawalDetailRow({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(
    BuildContext context,
  ) {
    return Padding(
      padding: const EdgeInsets.only(
        bottom: 7,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 125,
            child: Text(
              label,
              style: const TextStyle(
                color: Colors.black54,
                fontSize: 12,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: SelectableText(
              value.trim().isEmpty ? 'Not available' : value,
              textAlign: TextAlign.right,
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 12,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

import 'dart:convert';
import 'dart:io';

import 'package:csv/csv.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../features/invoices/domain/invoice.dart';
import '../utils/formatters.dart';

class CsvExportService {
  const CsvExportService();

  String buildCsvContent(List<Invoice> paidInvoices) {
    final rows = <List<dynamic>>[
      [
        'No Kuitansi',
        'No Tagihan',
        'Periode',
        'Tower',
        'Lantai',
        'No Unit',
        'Nama Penyewa',
        'No HP',
        'Email',
        'Sewa Pokok (IDR)',
        'Denda Keterlambatan (IDR)',
        'Total Dibayar (IDR)',
        'Kanal Pembayaran',
        'ID Transaksi Midtrans',
        'Order ID Midtrans',
        'Waktu Lunas',
      ],
      ...paidInvoices.map(
        (inv) => [
          inv.receiptNumber ?? '-',
          inv.invoiceNumber,
          inv.period,
          inv.tower,
          inv.floor,
          inv.unitNumber,
          inv.tenantName,
          inv.tenantPhone,
          inv.tenantEmail,
          inv.baseRent,
          inv.lateFee,
          inv.totalAmount,
          inv.paymentChannel ?? '-',
          inv.midtransTransactionId ?? '-',
          inv.midtransOrderId ?? '-',
          inv.paidAt != null ? AppFormatters.dateTime(inv.paidAt!) : '-',
        ],
      ),
    ];

    final csvBody = const ListToCsvConverter().convert(rows);
    // Include UTF-8 BOM so Microsoft Excel reads Indonesian characters cleanly.
    return '\uFEFF$csvBody';
  }

  Future<String> exportAndShare(
    List<Invoice> paidInvoices, {
    String? periodLabel,
  }) async {
    final csvData = buildCsvContent(paidInvoices);
    final dir = await getApplicationDocumentsDirectory();
    final timestamp = DateTime.now()
        .toIso8601String()
        .replaceAll(RegExp(r'[:.]'), '-')
        .substring(0, 19);
    final suffix = periodLabel != null && periodLabel.isNotEmpty
        ? periodLabel.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_')
        : 'semua';
    final fileName = 'ApartRent_Rekonsiliasi_${suffix}_$timestamp.csv';
    final filePath = p.join(dir.path, fileName);

    final file = File(filePath);
    await file.writeAsBytes(utf8.encode(csvData), flush: true);

    await Share.shareXFiles(
      [XFile(filePath, mimeType: 'text/csv')],
      subject: 'Laporan Rekonsiliasi ApartRent Management ($suffix)',
      text:
          'Terlampir laporan rekonsiliasi pembayaran sewa ApartRent Management (${paidInvoices.length} transaksi lunas).',
    );

    return filePath;
  }
}

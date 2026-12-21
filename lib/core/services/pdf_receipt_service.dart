import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../features/invoices/domain/invoice.dart';
import '../constants/app_constants.dart';
import '../utils/formatters.dart';

/// Generates, prints, and shares official PDF receipts for settled rent invoices.
class PdfReceiptService {
  const PdfReceiptService();

  Future<Uint8List> buildReceiptBytes(Invoice invoice) async {
    final doc = pw.Document(
      title: 'Kuitansi ${invoice.receiptNumber ?? invoice.invoiceNumber}',
      author: AppConstants.appName,
    );

    final navyHeader = PdfColor.fromHex('#0B1B32');
    final navyPrimary = PdfColor.fromHex('#142F55');
    final softBg = PdfColor.fromHex('#F0F4F9');
    final paidGreen = PdfColor.fromHex('#10B981');
    final borderGrey = PdfColor.fromHex('#CBD5E1');
    final textSecondary = PdfColor.fromHex('#475569');

    final receiptNo = invoice.receiptNumber ?? 'KWT-${invoice.invoiceNumber}';
    final paidDateLabel = invoice.paidAt != null
        ? AppFormatters.dateTime(invoice.paidAt!)
        : '-';

    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              // Header Banner
              pw.Container(
                width: double.infinity,
                padding: const pw.EdgeInsets.all(20),
                decoration: pw.BoxDecoration(
                  color: navyHeader,
                  borderRadius: pw.BorderRadius.circular(10),
                ),
                child: pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: pw.CrossAxisAlignment.center,
                  children: [
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          AppConstants.appName.toUpperCase(),
                          style: pw.TextStyle(
                            color: PdfColors.white,
                            fontSize: 18,
                            fontWeight: pw.FontWeight.bold,
                            letterSpacing: 0.6,
                          ),
                        ),
                        pw.SizedBox(height: 4),
                        pw.Text(
                          'KUITANSI PEMBAYARAN SEWA BULANAN',
                          style: pw.TextStyle(
                            color: PdfColor.fromHex('#CBD5E1'),
                            fontSize: 10,
                          ),
                        ),
                      ],
                    ),
                    pw.Container(
                      padding: const pw.EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ),
                      decoration: pw.BoxDecoration(
                        color: paidGreen,
                        borderRadius: pw.BorderRadius.circular(6),
                      ),
                      child: pw.Text(
                        'LUNAS',
                        style: pw.TextStyle(
                          color: PdfColors.white,
                          fontSize: 12,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              pw.SizedBox(height: 20),

              // Receipt & Transaction Meta
              pw.Container(
                padding: const pw.EdgeInsets.all(16),
                decoration: pw.BoxDecoration(
                  color: softBg,
                  borderRadius: pw.BorderRadius.circular(8),
                  border: pw.Border.all(color: borderGrey),
                ),
                child: pw.Column(
                  children: [
                    _metaRow('No. Kuitansi', receiptNo, textSecondary),
                    pw.SizedBox(height: 6),
                    _metaRow(
                      'No. Tagihan',
                      invoice.invoiceNumber,
                      textSecondary,
                    ),
                    pw.SizedBox(height: 6),
                    _metaRow(
                      'ID Transaksi Midtrans',
                      invoice.midtransTransactionId ?? '-',
                      textSecondary,
                    ),
                    pw.SizedBox(height: 6),
                    _metaRow(
                      'Order ID Midtrans',
                      invoice.midtransOrderId ?? '-',
                      textSecondary,
                    ),
                    pw.SizedBox(height: 6),
                    _metaRow(
                      'Kanal Pembayaran',
                      invoice.paymentChannel ?? '-',
                      textSecondary,
                    ),
                    pw.SizedBox(height: 6),
                    _metaRow('Waktu Lunas', paidDateLabel, textSecondary),
                  ],
                ),
              ),
              pw.SizedBox(height: 20),

              // Tenant & Unit Info
              pw.Text(
                'INFORMASI UNIT & PENYEWA',
                style: pw.TextStyle(
                  color: navyPrimary,
                  fontSize: 11,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.SizedBox(height: 8),
              pw.Container(
                width: double.infinity,
                padding: const pw.EdgeInsets.all(14),
                decoration: pw.BoxDecoration(
                  borderRadius: pw.BorderRadius.circular(8),
                  border: pw.Border.all(color: borderGrey),
                ),
                child: pw.Column(
                  children: [
                    _metaRow(
                      'Nomor Unit',
                      '${invoice.unitNumber} (${invoice.tower}, Lantai ${invoice.floor})',
                      textSecondary,
                    ),
                    pw.SizedBox(height: 6),
                    _metaRow('Nama Penyewa', invoice.tenantName, textSecondary),
                    pw.SizedBox(height: 6),
                    _metaRow('No. HP / WA', invoice.tenantPhone, textSecondary),
                    pw.SizedBox(height: 6),
                    _metaRow('Email', invoice.tenantEmail, textSecondary),
                    pw.SizedBox(height: 6),
                    _metaRow(
                      'Periode Sewa',
                      AppFormatters.periodLabel(invoice.period),
                      textSecondary,
                    ),
                  ],
                ),
              ),
              pw.SizedBox(height: 20),

              // Itemized Table
              pw.Text(
                'RINCIAN PEMBAYARAN',
                style: pw.TextStyle(
                  color: navyPrimary,
                  fontSize: 11,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.SizedBox(height: 8),
              pw.Table(
                border: pw.TableBorder.all(color: borderGrey),
                columnWidths: {
                  0: const pw.FlexColumnWidth(3),
                  1: const pw.FlexColumnWidth(1.6),
                },
                children: [
                  pw.TableRow(
                    decoration: pw.BoxDecoration(color: navyPrimary),
                    children: [
                      pw.Padding(
                        padding: const pw.EdgeInsets.all(10),
                        child: pw.Text(
                          'Komponen Tagihan',
                          style: pw.TextStyle(
                            color: PdfColors.white,
                            fontWeight: pw.FontWeight.bold,
                            fontSize: 10,
                          ),
                        ),
                      ),
                      pw.Padding(
                        padding: const pw.EdgeInsets.all(10),
                        child: pw.Text(
                          'Nominal',
                          textAlign: pw.TextAlign.right,
                          style: pw.TextStyle(
                            color: PdfColors.white,
                            fontWeight: pw.FontWeight.bold,
                            fontSize: 10,
                          ),
                        ),
                      ),
                    ],
                  ),
                  pw.TableRow(
                    children: [
                      pw.Padding(
                        padding: const pw.EdgeInsets.all(10),
                        child: pw.Text(
                          'Sewa Pokok Bulanan (${AppFormatters.periodLabel(invoice.period)})',
                          style: const pw.TextStyle(fontSize: 10),
                        ),
                      ),
                      pw.Padding(
                        padding: const pw.EdgeInsets.all(10),
                        child: pw.Text(
                          AppFormatters.rupiah(invoice.baseRent),
                          textAlign: pw.TextAlign.right,
                          style: const pw.TextStyle(fontSize: 10),
                        ),
                      ),
                    ],
                  ),
                  pw.TableRow(
                    children: [
                      pw.Padding(
                        padding: const pw.EdgeInsets.all(10),
                        child: pw.Text(
                          'Denda Keterlambatan',
                          style: const pw.TextStyle(fontSize: 10),
                        ),
                      ),
                      pw.Padding(
                        padding: const pw.EdgeInsets.all(10),
                        child: pw.Text(
                          AppFormatters.rupiah(invoice.lateFee),
                          textAlign: pw.TextAlign.right,
                          style: const pw.TextStyle(fontSize: 10),
                        ),
                      ),
                    ],
                  ),
                  pw.TableRow(
                    decoration: pw.BoxDecoration(color: softBg),
                    children: [
                      pw.Padding(
                        padding: const pw.EdgeInsets.all(10),
                        child: pw.Text(
                          'TOTAL DIBAYAR',
                          style: pw.TextStyle(
                            fontSize: 11,
                            fontWeight: pw.FontWeight.bold,
                            color: navyHeader,
                          ),
                        ),
                      ),
                      pw.Padding(
                        padding: const pw.EdgeInsets.all(10),
                        child: pw.Text(
                          AppFormatters.rupiah(invoice.totalAmount),
                          textAlign: pw.TextAlign.right,
                          style: pw.TextStyle(
                            fontSize: 11,
                            fontWeight: pw.FontWeight.bold,
                            color: navyHeader,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              pw.Spacer(),
              pw.Divider(color: borderGrey),
              pw.SizedBox(height: 8),
              pw.Text(
                'Kuitansi ini diterbitkan secara elektronik oleh ${AppConstants.appName} dan sah sebagai bukti pembayaran sewa bulanan tanpa tanda tangan basah.',
                style: pw.TextStyle(fontSize: 9, color: textSecondary),
              ),
            ],
          );
        },
      ),
    );

    return doc.save();
  }

  pw.Widget _metaRow(String label, String value, PdfColor labelColor) {
    return pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.SizedBox(
          width: 145,
          child: pw.Text(
            label,
            style: pw.TextStyle(fontSize: 10, color: labelColor),
          ),
        ),
        pw.Text(': ', style: pw.TextStyle(fontSize: 10, color: labelColor)),
        pw.Expanded(
          child: pw.Text(
            value.isEmpty ? '-' : value,
            style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold),
          ),
        ),
      ],
    );
  }

  Future<void> printReceipt(Invoice invoice) async {
    final bytes = await buildReceiptBytes(invoice);
    await Printing.layoutPdf(
      name:
          'Kuitansi_${(invoice.receiptNumber ?? invoice.invoiceNumber).replaceAll('/', '_')}.pdf',
      onLayout: (_) async => bytes,
    );
  }

  Future<void> shareReceipt(Invoice invoice) async {
    final bytes = await buildReceiptBytes(invoice);
    final safeName = (invoice.receiptNumber ?? invoice.invoiceNumber)
        .replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    await Printing.sharePdf(bytes: bytes, filename: 'Kuitansi_$safeName.pdf');
  }
}

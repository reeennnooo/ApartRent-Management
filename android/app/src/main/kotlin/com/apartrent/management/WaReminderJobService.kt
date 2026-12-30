package com.apartrent.management

import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.content.ContentValues
import android.content.Context
import android.database.sqlite.SQLiteDatabase
import org.json.JSONObject
import java.io.OutputStreamWriter
import java.net.HttpURLConnection
import java.net.URL
import java.text.NumberFormat
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale
import java.util.concurrent.Executors

/**
 * Periodic Android JobService that checks SQLite for invoices & occupied units
 * due in H-2 (2 days before deadline). When a WhatsApp Gateway (Fonnte / Custom
 * API) is configured, it sends the polite PT Sahabat Sakinah Amanah reminder
 * automatically in the background; otherwise it posts a system notification so
 * Admin can dispatch via WhatsApp in one tap.
 */
class WaReminderJobService : JobService() {
    companion object {
        private const val JOB_ID = 202603
        private const val PERIODIC_INTERVAL_MS = 4L * 60L * 60L * 1000L // Every 4 hours
        private const val DB_FILE_NAME = "apartrent_management.db"

        private val MONTHS_FULL_ID = arrayOf(
            "Januari", "Februari", "Maret", "April", "Mei", "Juni",
            "Juli", "Agustus", "September", "Oktober", "November", "Desember",
        )

        fun scheduleOrCancel(context: Context, enabled: Boolean) {
            val scheduler =
                context.getSystemService(Context.JOB_SCHEDULER_SERVICE) as JobScheduler
            if (!enabled) {
                scheduler.cancel(JOB_ID)
                return
            }

            val component = ComponentName(context, WaReminderJobService::class.java)
            val jobInfo = JobInfo.Builder(JOB_ID, component)
                .setPeriodic(PERIODIC_INTERVAL_MS)
                .setPersisted(true)
                .build()
            scheduler.schedule(jobInfo)
        }
    }

    private val executor = Executors.newSingleThreadExecutor()

    override fun onStartJob(params: JobParameters?): Boolean {
        executor.execute {
            try {
                runReminderCheck(applicationContext)
            } catch (_: Exception) {
                // Keep background job resilient
            } finally {
                jobFinished(params, false)
            }
        }
        return true
    }

    override fun onStopJob(params: JobParameters?): Boolean = false

    private fun runReminderCheck(context: Context) {
        val dbFile = context.getDatabasePath(DB_FILE_NAME)
        if (!dbFile.exists()) return

        val db = SQLiteDatabase.openDatabase(
            dbFile.absolutePath,
            null,
            SQLiteDatabase.OPEN_READWRITE,
        )
        db.use { database ->
            var enabled = true
            var daysBefore = 2
            var sendHour = 9
            var companyName = "PT Sahabat Sakinah Amanah"
            var provider = "wa_link"
            var gatewayUrl = ""
            var gatewayToken = ""

            database.rawQuery(
                """
                SELECT auto_wa_enabled, auto_wa_days_before, auto_wa_send_hour,
                       auto_wa_company_name, wa_gateway_provider, wa_gateway_url, wa_gateway_token
                FROM app_settings WHERE id = 1 LIMIT 1
                """.trimIndent(),
                null,
            ).use { cursor ->
                if (cursor.moveToFirst()) {
                    enabled = cursor.getInt(0) == 1
                    daysBefore = cursor.getInt(1).coerceIn(1, 14)
                    sendHour = cursor.getInt(2).coerceIn(0, 23)
                    companyName = cursor.getString(3)?.takeIf { it.isNotBlank() }
                        ?: "PT Sahabat Sakinah Amanah"
                    provider = cursor.getString(4) ?: "wa_link"
                    gatewayUrl = cursor.getString(5) ?: ""
                    gatewayToken = cursor.getString(6) ?: ""
                }
            }

            if (!enabled) return

            val nowCal = Calendar.getInstance()
            if (nowCal.get(Calendar.HOUR_OF_DAY) < sendHour) return

            val targetCal = Calendar.getInstance().apply {
                set(Calendar.HOUR_OF_DAY, 0)
                set(Calendar.MINUTE, 0)
                set(Calendar.SECOND, 0)
                set(Calendar.MILLISECOND, 0)
                add(Calendar.DAY_OF_YEAR, daysBefore)
            }
            val isoFormat = SimpleDateFormat("yyyy-MM-dd", Locale.US)
            val targetIso = isoFormat.format(targetCal.time)
            val targetFullDate = formatFullIndonesianDate(targetCal)
            val targetPeriod = SimpleDateFormat("yyyy-MM", Locale.US).format(targetCal.time)
            val targetPeriodLabel =
                "${MONTHS_FULL_ID[targetCal.get(Calendar.MONTH)]} ${targetCal.get(Calendar.YEAR)}"

            val hasAutoGateway = (provider == "fonnte" && gatewayToken.isNotBlank()) ||
                (provider == "custom_webhook" && gatewayUrl.isNotBlank())

            var pendingCount = 0
            var autoSentCount = 0
            val previewUnits = mutableListOf<String>()
            val coveredUnitIds = mutableSetOf<String>()

            // 1. Check unpaid invoices matching due_date == targetIso
            database.rawQuery(
                """
                SELECT id, invoice_number, unit_id, unit_number_snapshot, tower_snapshot,
                       floor_snapshot, tenant_name_snapshot, tenant_phone_snapshot,
                       period, base_rent, late_fee, total_amount, va_bank, va_number
                FROM invoices
                WHERE status != 'paid'
                  AND substr(due_date, 1, 10) = ?
                  AND auto_wa_reminded_at IS NULL
                """.trimIndent(),
                arrayOf(targetIso),
            ).use { cursor ->
                while (cursor.moveToNext()) {
                    val invId = cursor.getString(0)
                    val invNum = cursor.getString(1)
                    val unitId = cursor.getString(2)
                    val unitNum = cursor.getString(3)
                    val tower = cursor.getString(4)
                    val floor = cursor.getInt(5)
                    val tenantName = cursor.getString(6) ?: "Penyewa Unit $unitNum"
                    val phone = normalizeIndonesianPhone(cursor.getString(7) ?: "")
                    val baseRent = cursor.getLong(9)
                    val lateFee = cursor.getLong(10)
                    val totalAmount = cursor.getLong(11)
                    val vaBank = cursor.getString(12)
                    val vaNumber = cursor.getString(13)

                    coveredUnitIds.add(unitId)
                    if (phone.isEmpty()) continue

                    pendingCount++
                    if (previewUnits.size < 3) previewUnits.add(unitNum)

                    if (hasAutoGateway) {
                        val message = buildPoliteMessage(
                            companyName = companyName,
                            tenantName = tenantName,
                            invoiceNumber = invNum,
                            unitNumber = unitNum,
                            tower = tower,
                            floor = floor,
                            periodLabel = targetPeriodLabel,
                            baseRent = baseRent,
                            lateFee = lateFee,
                            totalAmount = totalAmount,
                            fullDueDate = targetFullDate,
                            daysBefore = daysBefore,
                            vaBank = vaBank,
                            vaNumber = vaNumber,
                        )
                        if (sendViaGateway(provider, gatewayUrl, gatewayToken, phone, message, companyName, invId)) {
                            autoSentCount++
                            val nowIso = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss", Locale.US).format(Date())
                            val invValues = ContentValues().apply {
                                put("auto_wa_reminded_at", nowIso)
                                put("last_sent_at", nowIso)
                                put("last_sent_channel", "WA Auto H-$daysBefore")
                                put("updated_at", nowIso)
                            }
                            database.update("invoices", invValues, "id = ?", arrayOf(invId))

                            val unitValues = ContentValues().apply {
                                put("last_auto_wa_due_date", targetIso)
                                put("updated_at", nowIso)
                            }
                            database.update("units", unitValues, "id = ?", arrayOf(unitId))
                        }
                    }
                }
            }

            // 2. Also check occupied units with payment_due_date == targetIso without an invoice yet
            database.rawQuery(
                """
                SELECT id, unit_number, tower, floor, tenant_name, tenant_phone, monthly_rent, last_payment_date
                FROM units
                WHERE status = 'occupied'
                  AND payment_due_date IS NOT NULL
                  AND substr(payment_due_date, 1, 10) = ?
                  AND (last_auto_wa_due_date IS NULL OR last_auto_wa_due_date != ?)
                """.trimIndent(),
                arrayOf(targetIso, targetIso),
            ).use { cursor ->
                while (cursor.moveToNext()) {
                    val unitId = cursor.getString(0)
                    if (coveredUnitIds.contains(unitId)) continue
                    val unitNum = cursor.getString(1)
                    val tower = cursor.getString(2)
                    val floor = cursor.getInt(3)
                    val tenantName = cursor.getString(4)?.takeIf { it.isNotBlank() } ?: "Penyewa Unit $unitNum"
                    val phone = normalizeIndonesianPhone(cursor.getString(5) ?: "")
                    val rent = cursor.getLong(6)
                    val lastPaid = cursor.getString(7) ?: ""
                    if (phone.isEmpty() || lastPaid.startsWith(targetPeriod)) continue

                    var alreadyPaidInInvoices = false
                    database.rawQuery(
                        "SELECT id FROM invoices WHERE unit_id = ? AND period = ? AND status = 'paid' LIMIT 1",
                        arrayOf(unitId, targetPeriod),
                    ).use { paidCursor ->
                        alreadyPaidInInvoices = paidCursor.moveToFirst()
                    }
                    if (alreadyPaidInInvoices) continue

                    pendingCount++
                    if (previewUnits.size < 3) previewUnits.add(unitNum)

                    if (hasAutoGateway) {
                        val message = buildPoliteMessage(
                            companyName = companyName,
                            tenantName = tenantName,
                            invoiceNumber = null,
                            unitNumber = unitNum,
                            tower = tower,
                            floor = floor,
                            periodLabel = targetPeriodLabel,
                            baseRent = rent,
                            lateFee = 0,
                            totalAmount = rent,
                            fullDueDate = targetFullDate,
                            daysBefore = daysBefore,
                            vaBank = null,
                            vaNumber = null,
                        )
                        if (sendViaGateway(provider, gatewayUrl, gatewayToken, phone, message, companyName, "unit:$unitId")) {
                            autoSentCount++
                            val nowIso = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss", Locale.US).format(Date())
                            val unitValues = ContentValues().apply {
                                put("last_auto_wa_due_date", targetIso)
                                put("updated_at", nowIso)
                            }
                            database.update("units", unitValues, "id = ?", arrayOf(unitId))
                        }
                    }
                }
            }

            if (autoSentCount > 0) {
                WaReminderNotificationHelper.show(
                    context = context,
                    title = "$companyName — Tagih WA H-$daysBefore Terkirim",
                    body = "$autoSentCount pengingat sewa H-$daysBefore berhasil dikirim otomatis ke WhatsApp penyewa.",
                )
            } else if (pendingCount > 0 && !hasAutoGateway) {
                val unitList = previewUnits.joinToString(", ")
                val extra = if (pendingCount > 3) " (+${pendingCount - 3} unit lainnya)" else ""
                WaReminderNotificationHelper.show(
                    context = context,
                    title = "$companyName • Jatuh Tempo H-$daysBefore",
                    body = "Ada $pendingCount penyewa jatuh tempo $daysBefore hari lagi ($unitList$extra). Ketuk untuk kirim WA otomatis.",
                )
            }
        }
    }

    private fun sendViaGateway(
        provider: String,
        gatewayUrl: String,
        gatewayToken: String,
        phone: String,
        message: String,
        companyName: String,
        referenceId: String,
    ): Boolean {
        val endpoint = if (provider == "fonnte") {
            gatewayUrl.takeIf { it.isNotBlank() } ?: "https://api.fonnte.com/send"
        } else {
            gatewayUrl
        }
        if (endpoint.isBlank()) return false

        val connection = (URL(endpoint).openConnection() as HttpURLConnection).apply {
            requestMethod = "POST"
            connectTimeout = 15_000
            readTimeout = 20_000
            doOutput = true
            setRequestProperty("Content-Type", "application/json; charset=UTF-8")
            setRequestProperty("Accept", "application/json")
            if (provider == "fonnte") {
                setRequestProperty("Authorization", gatewayToken)
            } else if (gatewayToken.isNotBlank()) {
                setRequestProperty("Authorization", "Bearer $gatewayToken")
            }
        }

        val payload = JSONObject().apply {
            if (provider == "fonnte") {
                put("target", phone)
                put("message", message)
                put("countryCode", "62")
            } else {
                put("to", phone)
                put("phone", phone)
                put("message", message)
                put("company", companyName)
                put("reference_id", referenceId)
            }
        }

        return try {
            OutputStreamWriter(connection.outputStream, Charsets.UTF_8).use { writer ->
                writer.write(payload.toString())
            }
            connection.responseCode in 200..299
        } catch (_: Exception) {
            false
        } finally {
            connection.disconnect()
        }
    }

    private fun normalizeIndonesianPhone(raw: String): String {
        val digits = raw.replace(Regex("[^0-9]"), "")
        if (digits.isEmpty()) return ""
        return when {
            digits.startsWith("0") -> "62${digits.substring(1)}"
            digits.startsWith("62") -> digits
            else -> "62$digits"
        }
    }

    private fun formatFullIndonesianDate(cal: Calendar): String {
        val day = cal.get(Calendar.DAY_OF_MONTH).toString().padStart(2, '0')
        val month = MONTHS_FULL_ID[cal.get(Calendar.MONTH)]
        val year = cal.get(Calendar.YEAR)
        return "$day $month $year"
    }

    private fun formatRupiah(amount: Long): String {
        val idLocale = Locale.Builder().setLanguage("id").setRegion("ID").build()
        val nf = NumberFormat.getNumberInstance(idLocale)
        return "Rp ${nf.format(amount)}"
    }

    private fun buildPoliteMessage(
        companyName: String,
        tenantName: String,
        invoiceNumber: String?,
        unitNumber: String,
        tower: String,
        floor: Int,
        periodLabel: String,
        baseRent: Long,
        lateFee: Long,
        totalAmount: Long,
        fullDueDate: String,
        daysBefore: Int,
        vaBank: String?,
        vaNumber: String?,
    ): String {
        val sb = StringBuilder()
        sb.appendLine("Assalamu'alaikum warahmatullahi wabarakatuh.")
        sb.appendLine("Salam hangat dari *$companyName*.")
        sb.appendLine()
        sb.appendLine("Yth. Bapak/Ibu $tenantName,")
        sb.appendLine("Semoga Bapak/Ibu beserta keluarga senantiasa dalam keadaan sehat dan penuh keberkahan.")
        sb.appendLine()
        sb.appendLine("Dengan hormat, kami mengingatkan bahwa tagihan sewa apartemen Bapak/Ibu akan jatuh tempo dalam *$daysBefore hari lagi*. Berikut rincian data tagihan Anda:")
        sb.appendLine()
        if (!invoiceNumber.isNullOrBlank()) {
            sb.appendLine("• Nomor Tagihan : $invoiceNumber")
        }
        sb.appendLine("• Nomor Unit    : $unitNumber ($tower, Lantai $floor)")
        sb.appendLine("• Nama Penyewa  : $tenantName")
        sb.appendLine("• Periode Sewa  : $periodLabel")
        sb.appendLine("• Sewa Pokok    : ${formatRupiah(baseRent)}")
        if (lateFee > 0) {
            sb.appendLine("• Denda         : ${formatRupiah(lateFee)}")
        }
        sb.appendLine("• Total Tagihan : *${formatRupiah(totalAmount)}*")
        sb.appendLine("• Batas Bayar   : *$fullDueDate*")
        if (!vaNumber.isNullOrBlank()) {
            sb.appendLine()
            sb.appendLine("Informasi Pembayaran Virtual Account:")
            sb.appendLine("• Bank   : ${vaBank ?: "-"}")
            sb.appendLine("• No. VA : $vaNumber")
        }
        sb.appendLine()
        sb.appendLine("Mohon kesediaannya untuk melakukan pembayaran sebelum tanggal jatuh tempo tersebut melalui QRIS Dinamis atau Virtual Account (BCA, Mandiri, BNI, BRI) yang telah disediakan. Apabila Bapak/Ibu sudah melakukan pembayaran, mohon abaikan pesan pengingat ini atau kirimkan bukti transfer kepada kami.")
        sb.appendLine()
        sb.appendLine("Atas perhatian, kepercayaan, dan kerja sama yang baik dari Bapak/Ibu, kami ucapkan terima kasih.")
        sb.appendLine()
        sb.appendLine("Wassalamu'alaikum warahmatullahi wabarakatuh.")
        sb.appendLine("Hormat kami,")
        sb.append("*$companyName*")
        return sb.toString()
    }
}

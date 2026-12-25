package __NS__

import android.Manifest
import android.app.NotificationManager
import android.content.ComponentName
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.DocumentsContract
import android.provider.Settings
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.IOException
import java.util.concurrent.Executors

/** The parts of Vires that only Android can do: app icon, files and timer alarms. */
class MainActivity : FlutterActivity() {
    private val icons = listOf("Shield", "David", "Michael", "Crusader", "Lion")
    private val io = Executors.newSingleThreadExecutor()

    // the answer Flutter is waiting for while a file screen or permission question is open
    private var waiting: MethodChannel.Result? = null
    private var textToSave: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        MethodChannel(messenger, "vires/icon").setMethodCallHandler(::onIcon)
        MethodChannel(messenger, "vires/files").setMethodCallHandler(::onFiles)
        MethodChannel(messenger, "vires/timer").setMethodCallHandler(::onTimer)
    }

    override fun onDestroy() {
        io.shutdown() // lets a backup that has started finish
        super.onDestroy()
    }

    // ---------------------------------------------------------------- app icon

    private fun onIcon(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "get" -> result.success(icons.firstOrNull { isOn(it) } ?: "Shield")
            "set" -> {
                val name = call.argument<String>("name")
                if (name != null && icons.contains(name)) {
                    selectIcon(name)
                    result.success(null)
                } else {
                    result.error("bad_name", "Unknown icon", null)
                }
            }
            else -> result.notImplemented()
        }
    }

    private fun component(name: String) = ComponentName(packageName, "__NS__.Icon" + name)

    private fun isOn(name: String): Boolean {
        return when (packageManager.getComponentEnabledSetting(component(name))) {
            PackageManager.COMPONENT_ENABLED_STATE_ENABLED -> true
            PackageManager.COMPONENT_ENABLED_STATE_DISABLED -> false
            else -> name == "Shield"
        }
    }

    private fun selectIcon(name: String) {
        packageManager.setComponentEnabledSetting(
            component(name), PackageManager.COMPONENT_ENABLED_STATE_ENABLED, PackageManager.DONT_KILL_APP)
        for (other in icons) {
            if (other != name) {
                packageManager.setComponentEnabledSetting(
                    component(other), PackageManager.COMPONENT_ENABLED_STATE_DISABLED, PackageManager.DONT_KILL_APP)
            }
        }
    }

    // ------------------------------------------------------------------- files

    private fun onFiles(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "save" -> {
                val intent = Intent(Intent.ACTION_CREATE_DOCUMENT)
                    .addCategory(Intent.CATEGORY_OPENABLE)
                    .setType(call.argument<String>("mime"))
                    .putExtra(Intent.EXTRA_TITLE, call.argument<String>("name"))
                if (ask(result, intent, SAVE)) textToSave = call.argument<String>("text")
            }
            "open" -> ask(
                result,
                Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType("*/*"),
                OPEN)
            "pickFolder" -> ask(result, Intent(Intent.ACTION_OPEN_DOCUMENT_TREE), FOLDER)
            "forgetFolder" -> {
                forget(Uri.parse(call.argument<String>("folder")))
                result.success(null)
            }
            "writeDaily" -> {
                val folder = Uri.parse(call.argument<String>("folder"))
                val name = call.argument<String>("name")!!
                val text = call.argument<String>("text")!!
                val keep = call.argument<Int>("keep")!!
                inBackground(result) { writeDaily(folder, name, text, keep) }
            }
            else -> result.notImplemented()
        }
    }

    /** Opens one of Android's own file screens. Only one can be open at a time. */
    private fun ask(result: MethodChannel.Result, intent: Intent, code: Int): Boolean {
        if (waiting != null) {
            result.error("busy", "Another file screen is open", null)
            return false
        }
        waiting = result
        try {
            @Suppress("DEPRECATION")
            startActivityForResult(intent, code)
            return true
        } catch (e: Exception) {
            waiting = null
            result.error("no_files_app", e.message, null)
            return false
        }
    }

    @Deprecated("Still the way to get answers in a plain Activity")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != SAVE && requestCode != OPEN && requestCode != FOLDER) {
            @Suppress("DEPRECATION")
            super.onActivityResult(requestCode, resultCode, data)
            return
        }
        val result = waiting
        val text = textToSave
        waiting = null
        textToSave = null
        val uri = if (resultCode == RESULT_OK) data?.data else null

        if (requestCode == SAVE && uri != null && (result == null || text == null)) {
            // Android closed the app while you were choosing: don't leave an empty file that looks like a backup
            io.execute { runCatching { DocumentsContract.deleteDocument(contentResolver, uri) } }
            return
        }
        if (result == null) return
        if (uri == null) {
            result.success(null) // cancelled
            return
        }
        when (requestCode) {
            SAVE -> inBackground(result) {
                write(uri, text!!)
                true
            }
            OPEN -> inBackground(result) { read(uri) }
            FOLDER -> inBackground(result) {
                contentResolver.takePersistableUriPermission(uri, READ_WRITE)
                val id = DocumentsContract.getTreeDocumentId(uri)
                mapOf("folder" to uri.toString(), "name" to id.substringAfter(':').ifEmpty { "Phone storage" })
            }
        }
    }

    private fun inBackground(result: MethodChannel.Result, work: () -> Any?) {
        io.execute {
            try {
                val value = work()
                runOnUiThread { result.success(value) }
            } catch (e: Exception) {
                runOnUiThread { result.error("file_error", e.message, null) }
            }
        }
    }

    private fun write(uri: Uri, text: String) {
        val out = contentResolver.openOutputStream(uri, "wt") ?: throw IOException("Could not open the file")
        out.use { it.write(text.toByteArray(Charsets.UTF_8)) }
    }

    private fun read(uri: Uri): String {
        val input = contentResolver.openInputStream(uri) ?: throw IOException("Could not open the file")
        input.use {
            val bytes = java.io.ByteArrayOutputStream()
            val buffer = ByteArray(64 * 1024)
            while (true) {
                val n = it.read(buffer)
                if (n < 0) break
                bytes.write(buffer, 0, n)
                if (bytes.size() > 50 * 1024 * 1024) throw IOException("The file is too big")
            }
            return bytes.toString("UTF-8")
        }
    }

    private fun forget(folder: Uri) {
        runCatching { contentResolver.releasePersistableUriPermission(folder, READ_WRITE) }
    }

    /** Writes today's backup, then removes the oldest ones. Only touches files that Vires named itself. */
    private fun writeDaily(folder: Uri, name: String, text: String, keep: Int): Boolean {
        val dirId = DocumentsContract.getTreeDocumentId(folder)
        val dir = DocumentsContract.buildDocumentUriUsingTree(folder, dirId)
        val today = listBackups(folder, dirId)[name]
            ?: DocumentsContract.createDocument(contentResolver, dir, "application/json", name)
            ?: throw IOException("Could not create the file")
        write(today, text)
        listBackups(folder, dirId).toSortedMap(reverseOrder()).values.drop(keep).forEach {
            runCatching { DocumentsContract.deleteDocument(contentResolver, it) }
        }
        return true
    }

    private fun listBackups(folder: Uri, dirId: String): Map<String, Uri> {
        val found = mutableMapOf<String, Uri>()
        contentResolver.query(
            DocumentsContract.buildChildDocumentsUriUsingTree(folder, dirId),
            arrayOf(DocumentsContract.Document.COLUMN_DOCUMENT_ID, DocumentsContract.Document.COLUMN_DISPLAY_NAME),
            null, null, null
        )?.use { c ->
            while (c.moveToNext()) {
                val name = c.getString(1) ?: continue
                if (DAILY.matches(name)) {
                    found[name] = DocumentsContract.buildDocumentUriUsingTree(folder, c.getString(0))
                }
            }
        }
        return found
    }

    // ------------------------------------------------------------------ timers

    private fun onTimer(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            // rings at these times, even if the phone is locked; false means Android won't let us
            "set" -> {
                val times = call.argument<List<Number>>("times")!!.map { it.toLong() }
                val texts = call.argument<List<String>>("texts")!!
                TimerAlarm.set(this, times, texts)
                result.success(alertsAllowed())
            }
            "clear" -> {
                TimerAlarm.clear(this)
                result.success(null)
            }
            "allowed" -> result.success(alertsAllowed())
            "ask" -> {
                if (alertsAllowed() || Build.VERSION.SDK_INT < 33) {
                    result.success(alertsAllowed())
                } else if (waiting != null) {
                    result.success(false)
                } else {
                    waiting = result
                    requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), ALERTS)
                }
            }
            "openSettings" -> {
                val intent = if (Build.VERSION.SDK_INT >= 26) {
                    Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                } else {
                    Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", packageName, null))
                }
                runCatching { startActivity(intent) }
                result.success(null)
            }
            "keepScreenOn" -> {
                if (call.argument<Boolean>("on") == true) {
                    window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                } else {
                    window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                }
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun alertsAllowed() = getSystemService(NotificationManager::class.java).areNotificationsEnabled()

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        if (requestCode == ALERTS) {
            val result = waiting
            waiting = null
            result?.success(alertsAllowed())
        } else {
            super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        }
    }

    private companion object {
        const val SAVE = 4101
        const val OPEN = 4102
        const val FOLDER = 4103
        const val ALERTS = 4104
        const val READ_WRITE = Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION
        val DAILY = Regex("""vires-auto-\d{4}-\d{2}-\d{2}\.json""")
    }
}

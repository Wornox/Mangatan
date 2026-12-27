package com.wornox.mangatan.builds

import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Handler
import android.os.Looper
import androidx.core.content.FileProvider
import org.json.JSONObject
import java.io.File
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone
import java.util.concurrent.Executors

/** The test build next to the real app; android/app/build.gradle names it. */
const val PREVIEW_PACKAGE = "com.wornox.mangatan.preview"

private const val PAGE = "https://github.com/Wornox/Mangatan/releases/download/preview"

/** One entry of builds.json, which tool/preview/publish.py writes. */
class Build(val json: JSONObject) {
    private val file: JSONObject = json.getJSONObject("androidPreview")
    val run = json.getLong("run")
    val number = json.getInt("build")
    val title: String = json.getString("title")
    val test: String = json.optString("test")
    val changes: String = json.optString("changes")
    val url: String = file.getString("url")
    val size = file.getLong("size")
    val sha256: String = file.getString("sha256")

    val name get() = "Build $number"

    val source: String
        get() {
            val pr = json.optInt("pr")
            val from = if (pr == 0) "Everything merged so far" else "Pull request $pr"
            val made = runCatching {
                SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss'Z'", Locale.ROOT)
                    .apply { timeZone = TimeZone.getTimeZone("UTC") }
                    .parse(json.getString("date"))
            }.getOrNull() ?: return from
            return "$from · ${SimpleDateFormat("d MMM, HH:mm", Locale.ENGLISH).format(made)}"
        }
}

/** Runs [work] off the main thread and hands its result to [done] on it. */
fun <T> background(work: () -> T, done: (Result<T>) -> Unit) {
    workers.execute {
        val result = runCatching(work)
        main.post { done(result) }
    }
}

private val workers = Executors.newCachedThreadPool()
private val main = Handler(Looper.getMainLooper())

private fun connect(address: String) = (URL(address).openConnection() as HttpURLConnection).apply {
    connectTimeout = 15_000
    // A stalled connection must end, but a slow one may go on.
    readTimeout = 60_000
    useCaches = false
}

/** The published list, and the one kept from the last time. */
object BuildList {
    private fun kept(context: Context) = File(context.filesDir, "builds.json")

    fun saved(context: Context): List<Build> =
        runCatching { parse(kept(context).readText()) }.getOrDefault(emptyList())

    fun fetch(context: Context): List<Build> {
        // Publishing a build replaces the file, and until that is done the page
        // answers 404. The copy is replaced at another time, so one of the two
        // is there.
        var problem: IOException? = null
        for (attempt in 0 until 10) {
            if (attempt > 0) Thread.sleep(if (attempt == 1) 300 else 2000)
            val connection = connect("$PAGE/${if (attempt % 2 == 0) "builds" else "builds-copy"}.json")
            try {
                val status = connection.responseCode
                if (status == 200) {
                    val text = connection.inputStream.bufferedReader().use { it.readText() }
                    return parse(text).also { kept(context).writeText(text) }
                }
                problem = IOException("GitHub answered $status")
            } catch (e: IOException) {
                problem = e
                // Without a connection there is nothing to wait for.
                if (attempt >= 2) break
            } finally {
                connection.disconnect()
            }
        }
        throw problem!!
    }

    private fun parse(text: String): List<Build> {
        val all = JSONObject(text).getJSONArray("builds")
        return (0 until all.length()).map { all.getJSONObject(it) }
            .filter { it.has("androidPreview") }
            .map { Build(it) }
            .sortedWith(compareByDescending<Build> { it.number }.thenByDescending { it.run })
    }
}

/** The preview that is on the phone. */
object Installed {
    /**
     * The checksum of its APK, which Android keeps as it was downloaded, or
     * null when there is none. Reads 100 MB after every install.
     */
    @Synchronized
    fun sha256(context: Context): String? {
        val info = try {
            context.packageManager.getPackageInfo(PREVIEW_PACKAGE, 0)
        } catch (e: PackageManager.NameNotFoundException) {
            return null
        }
        val known = context.getSharedPreferences("installed", Context.MODE_PRIVATE)
        if (known.getLong("time", 0) != info.lastUpdateTime) {
            val digest = MessageDigest.getInstance("SHA-256")
            File(info.applicationInfo!!.sourceDir).inputStream().use { from ->
                val buffer = ByteArray(1 shl 17)
                while (true) {
                    val count = from.read(buffer)
                    if (count < 0) break
                    digest.update(buffer, 0, count)
                }
            }
            known.edit().putLong("time", info.lastUpdateTime).putString("sha256", digest.hex()).apply()
        }
        return known.getString("sha256", null)
    }
}

private fun MessageDigest.hex() = digest().joinToString("") { "%02x".format(it) }

/** The download that is running, one at a time. Goes on when a screen closes. */
object Download {
    var build: Build? = null
        private set
    var percent = 0
        private set

    /** Called on the main thread with the problem, if any, when it changes. */
    var onChange: ((problem: String?) -> Unit)? = null

    @Volatile
    private var stop = false

    private fun folder(context: Context) = File(context.cacheDir, "builds")
    private fun file(context: Context, build: Build) = File(folder(context), "build-${build.run}.apk")

    /** Whether the checked APK is still here. */
    fun has(context: Context, build: Build) = file(context, build).length() == build.size

    fun clear(context: Context) {
        if (build == null) folder(context).deleteRecursively()
    }

    fun cancel() {
        stop = true
    }

    /** Only one APK is kept, so this deletes the one before. */
    fun start(context: Context, wanted: Build) {
        if (build != null) return
        val app = context.applicationContext
        build = wanted
        percent = 0
        stop = false
        background({ get(app, wanted) }) { result ->
            build = null
            val problem = result.exceptionOrNull()
            onChange?.invoke(if (problem == null || stop) null else problem.message ?: "$problem")
        }
    }

    private fun get(context: Context, wanted: Build) {
        folder(context).deleteRecursively()
        folder(context).mkdirs()
        val part = File(folder(context), "part")
        val connection = connect(wanted.url)
        try {
            if (connection.responseCode != 200) throw IOException("GitHub answered ${connection.responseCode}")
            val digest = MessageDigest.getInstance("SHA-256")
            connection.inputStream.use { from ->
                part.outputStream().use { to ->
                    val buffer = ByteArray(1 shl 16)
                    var done = 0L
                    while (true) {
                        if (stop) throw IOException("Cancelled")
                        val count = from.read(buffer)
                        if (count < 0) break
                        to.write(buffer, 0, count)
                        digest.update(buffer, 0, count)
                        done += count
                        val now = (done * 100 / wanted.size).toInt()
                        if (now != percent) {
                            percent = now
                            main.post { if (build != null) onChange?.invoke(null) }
                        }
                    }
                }
            }
            if (!digest.hex().equals(wanted.sha256, ignoreCase = true)) {
                throw IOException("The download is damaged. Try again.")
            }
            if (!part.renameTo(file(context, wanted))) throw IOException("The phone could not store the file.")
        } finally {
            connection.disconnect()
            part.delete()
        }
    }

    /** Opens Android's own installer, which asks before it installs. */
    fun installer(context: Context, build: Build): Intent =
        Intent(Intent.ACTION_VIEW)
            .setDataAndType(
                FileProvider.getUriForFile(context, "${context.packageName}.files", file(context, build)),
                "application/vnd.android.package-archive",
            )
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
}

package com.wornox.mangatan.builds

import android.app.Activity
import android.graphics.Typeface
import android.os.Bundle
import android.text.SpannableStringBuilder
import android.text.Spanned
import android.text.style.RelativeSizeSpan
import android.text.style.StyleSpan
import android.view.View
import android.view.WindowManager
import android.widget.Button
import android.widget.ProgressBar
import android.widget.TextView
import org.json.JSONObject

/** What to test in one build, and the button that puts it on the phone. */
class BuildActivity : Activity() {
    private lateinit var build: Build
    private var installed = false
    private var problem: String? = null

    /** Whether the installer opens by itself once the download is here. */
    private var installNext = false

    private val note by lazy { findViewById<TextView>(R.id.note) }
    private val progress by lazy { findViewById<ProgressBar>(R.id.progress) }
    private val action by lazy { findViewById<Button>(R.id.action) }

    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        setContentView(R.layout.build)
        actionBar?.setDisplayHomeAsUpEnabled(true)
        build = Build(JSONObject(intent.getStringExtra(BUILD)!!))
        title = build.name
        installNext = state?.getBoolean(INSTALL_NEXT) ?: false
        findViewById<TextView>(R.id.text).text = SpannableStringBuilder().apply {
            heading(build.title, 1.25f)
            append(build.source)
            if (build.test.isNotEmpty()) {
                append("\n\n")
                heading(getString(R.string.what_to_test), 1.1f)
                append(build.test)
            }
            if (build.changes.isNotEmpty()) {
                append("\n\n")
                heading(getString(R.string.what_this_changes), 1.1f)
                append(build.changes)
            }
        }
    }

    private fun SpannableStringBuilder.heading(text: String, size: Float) {
        val start = length
        append(text)
        for (span in listOf(StyleSpan(Typeface.BOLD), RelativeSizeSpan(size))) {
            setSpan(span, start, length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
        }
        append("\n")
    }

    override fun onSaveInstanceState(state: Bundle) {
        super.onSaveInstanceState(state)
        state.putBoolean(INSTALL_NEXT, installNext)
    }

    override fun onResume() {
        super.onResume()
        Download.onChange = {
            problem = it
            show()
        }
        show()
        background({ Installed.sha256(this) }) {
            installed = it.getOrNull() == build.sha256
            // The phone has it now, so the file is not needed any more.
            if (installed) Download.clear(this)
            show()
        }
    }

    override fun onPause() {
        super.onPause()
        Download.onChange = null
    }

    private fun show() {
        val loading = Download.build?.run == build.run
        if (installNext && !loading) {
            installNext = false
            if (Download.has(this, build)) startActivity(Download.installer(this, build))
        }
        progress.visibility = if (loading) View.VISIBLE else View.GONE
        progress.progress = Download.percent
        // The screen going off can stop the connection.
        if (loading) window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        else window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        note.text = when {
            loading -> getString(R.string.downloading, Download.percent)
            problem != null -> problem
            installed -> getString(R.string.is_installed)
            else -> getString(R.string.replaces)
        }
        // Another build's download has to end or be cancelled on its own page.
        action.isEnabled = loading || Download.build == null
        when {
            loading -> button(getString(R.string.cancel)) { Download.cancel() }
            installed -> button(getString(R.string.open)) {
                packageManager.getLaunchIntentForPackage(PREVIEW_PACKAGE)?.let { startActivity(it) }
            }
            Download.has(this, build) -> button(getString(R.string.install)) {
                startActivity(Download.installer(this, build))
            }
            else -> button(getString(R.string.get, (build.size + 500_000) / 1_000_000)) {
                problem = null
                installNext = true
                Download.start(this, build)
                show()
            }
        }
    }

    private fun button(text: String, onClick: () -> Unit) {
        action.text = text
        action.setOnClickListener { onClick() }
    }

    companion object {
        const val BUILD = "build"
        private const val INSTALL_NEXT = "installNext"
    }
}

package com.wornox.mangatan.builds

import android.app.Activity
import android.content.Intent
import android.os.Bundle
import android.view.Menu
import android.view.MenuItem
import android.view.View
import android.view.ViewGroup
import android.widget.BaseAdapter
import android.widget.ListView
import android.widget.TextView

/** The test builds for Android, newest first. */
class ListActivity : Activity() {
    private var builds = emptyList<Build>()
    private var installed: String? = null
    private val message by lazy { findViewById<TextView>(R.id.message) }

    private val rows = object : BaseAdapter() {
        override fun getCount() = builds.size
        override fun getItem(position: Int) = builds[position]
        override fun getItemId(position: Int) = builds[position].run

        override fun getView(position: Int, old: View?, parent: ViewGroup): View {
            val row = old ?: layoutInflater.inflate(R.layout.row, parent, false)
            val build = builds[position]
            row.findViewById<TextView>(R.id.name).text = build.name
            row.findViewById<TextView>(R.id.title).text = build.title
            row.findViewById<TextView>(R.id.source).text = build.source
            row.findViewById<View>(R.id.badge).visibility =
                if (build.sha256 == installed) View.VISIBLE else View.GONE
            return row
        }
    }

    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        setContentView(R.layout.list)
        val list = findViewById<ListView>(R.id.builds)
        list.adapter = rows
        list.setOnItemClickListener { _, _, position, _ ->
            startActivity(
                Intent(this, BuildActivity::class.java)
                    .putExtra(BuildActivity.BUILD, builds[position].json.toString()),
            )
        }
        refresh()
    }

    override fun onResume() {
        super.onResume()
        background({ Installed.sha256(this) }) {
            installed = it.getOrNull()
            rows.notifyDataSetChanged()
        }
    }

    override fun onCreateOptionsMenu(menu: Menu): Boolean {
        menuInflater.inflate(R.menu.list, menu)
        return true
    }

    override fun onOptionsItemSelected(item: MenuItem): Boolean {
        if (item.itemId != R.id.refresh) return super.onOptionsItemSelected(item)
        refresh()
        return true
    }

    private fun refresh() {
        say(getString(R.string.looking))
        background({ BuildList.fetch(this) }) { result ->
            result.onSuccess {
                builds = it
                say(if (it.isEmpty()) getString(R.string.none) else null)
            }.onFailure {
                builds = BuildList.saved(this)
                val text = if (builds.isEmpty()) R.string.no_list else R.string.offline
                say(getString(text, it.message ?: "$it"))
            }
            rows.notifyDataSetChanged()
        }
    }

    private fun say(text: String?) {
        message.text = text
        message.visibility = if (text == null) View.GONE else View.VISIBLE
    }
}

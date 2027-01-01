package dev.pdca.diary

import org.json.JSONObject

// 写入前正文已由独立密码加密。库内草稿与正式记录分两次提交，以便中断后重试。
class Drafts(private val store: Store) {
    private val waiting = mutableMapOf<String, JSONObject>()

    fun save(kind: String, uid: String, row: JSONObject, version: Boolean, trash: Boolean) {
        val id = "$kind/$uid"
        val pending = waiting[id] ?: store.get("draft", id)
        val draft = json("id" to id, "kind" to kind, "uid" to uid, "row" to row,
            "snapshot" to (version || pending?.optBoolean("snapshot") == true), "trash" to trash)
        waiting[id] = draft
        store.put("draft", id, draft)
        apply(draft)
    }

    fun retry() {
        val all = store.rows("draft").associateBy { it.getString("id") } + waiting
        for (draft in all.values) apply(draft)
    }

    private fun apply(draft: JSONObject) {
        val id = draft.getString("id")
        val kind = draft.getString("kind")
        val uid = draft.getString("uid")
        val trash = draft.getBoolean("trash")
        store.transaction {
            if (draft.getBoolean("snapshot")) store.get(kind, uid)?.let {
                store.remember(kind + "History", uid, it, trash)
            }
            if (kind == "private" && trash) {
                store.delete(kind, uid)
                store.put("privateDeleted", uid, json())
            } else {
                store.put(kind, uid, draft.getJSONObject("row"))
                if (kind == "private") store.delete("privateDeleted", uid)
            }
            store.delete("draft", id)
        }
        waiting.remove(id)
    }
}

fun Store.checkActiveKey(scope: String, key: ByteArray) {
    val privateDiary = scope == PRIVATE
    val proof = requireNotNull(if (privateDiary) get("private", "key") else get("book", scope))
    val encrypted = proof.getString(if (privateDiary) "encrypted" else "proof")
    check(Secrets.open(key, scope, encrypted) == proofFor(scope)) { "密码已更新，请重新解锁" }
}

fun Store.rotate(scope: String, current: String, next: String) {
    drafts.retry()
    val privateDiary = scope == PRIVATE
    val kind = if (privateDiary) "private" else "note"
    val table = if (privateDiary) "private" else "book"
    val uid = if (privateDiary) "key" else scope
    val proof = requireNotNull(get(table, uid))
    val old = unlock(this, scope, proof, current)
    try {
        val (record, fresh) = credentials(scope, next)
        try {
            transaction {
                fun change(row: JSONObject): Boolean {
                    if (!privateDiary && row.getString("book") != scope) return false
                    val name = if (privateDiary) "encrypted" else "content"
                    val aad = if (privateDiary) "private-diary/" + row.getString("stamp") else scope + "/" + row.getString("id")
                    row.put(name, Secrets.seal(fresh, aad, Secrets.open(old, aad, row.getString(name))))
                    return true
                }
                for (row in rows(kind)) {
                    val key = row.getString(if (privateDiary) "stamp" else "id")
                    if (privateDiary && key == "key") continue
                    if (change(row)) put(kind, key, row)
                }
                val history = kind + "History"
                for (row in rows(history)) {
                    if (change(row.getJSONObject("value"))) put(history, row.getString("id"), row)
                }
                if (privateDiary) record.put("stamp", "key")
                else record.put("id", uid).put("name", proof.getString("name"))
                put(table, uid, record)
            }
        } finally { fresh.fill(0) }
    } finally { old.fill(0) }
}

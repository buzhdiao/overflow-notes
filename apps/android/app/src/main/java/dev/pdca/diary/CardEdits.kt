package dev.pdca.diary

// Only the changed field is replayed. Photos, scores and other cards may have changed independently.
internal data class CardTextState(
    val value: String,
    val manual: Boolean = false,
    val inherited: String? = null,
    val incoming: List<Incoming> = emptyList()
) {
    fun restore(day: Day, id: String): Day {
        val index = id.toIntOrNull() ?: return CardSnapshot.parse(day.cards).edit(day, id, value)
        val updated = day.edit(index, value)
        return if (index == 0) updated.copy(manual = manual, inherited = inherited, incoming = incoming) else updated
    }

    companion object {
        fun read(day: Day, id: String): CardTextState = when (val index = id.toIntOrNull()) {
            0 -> CardTextState(day.fields[0], day.manual, day.inherited, day.incoming)
            null -> CardTextState(day.layout.custom.single { it.id == id }.text)
            else -> CardTextState(day.fields[index])
        }
    }
}

internal data class CardEdit(val id: String, val from: CardTextState, val to: CardTextState, val at: Long)

internal data class CardEdits(val past: List<CardEdit> = emptyList(), val future: List<CardEdit> = emptyList()) {
    fun recorded(id: String, before: Day, after: Day, time: Long): CardEdits {
        val first = CardTextState.read(before, id)
        val last = CardTextState.read(after, id)
        if (first == last) return this
        val prior = past.lastOrNull()
        // Treat a burst of keyboard operations as one edit instead of retaining every intermediate value.
        val merge = prior != null && prior.id == id && prior.to == first && time - prior.at in 0..750 && future.isEmpty()
        val start = if (merge) requireNotNull(prior).from else first
        val keep = if (merge) past.dropLast(1) else past
        return CardEdits(if (start == last) keep else keep.takeLast(29) + CardEdit(id, start, last, time))
    }

    fun step(day: Day, redo: Boolean): Pair<Day, CardEdits> {
        val change = (if (redo) future else past).last()
        require(CardTextState.read(day, change.id) == if (redo) change.from else change.to)
        val restored = (if (redo) change.to else change.from).restore(day, change.id)
        val next = if (redo) CardEdits(past + change, future.dropLast(1))
            else CardEdits(past.dropLast(1), future + change)
        return restored to next
    }
}

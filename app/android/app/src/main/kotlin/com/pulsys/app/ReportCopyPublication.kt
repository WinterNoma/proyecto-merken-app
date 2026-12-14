package com.pulsys.app

import java.io.OutputStream
import java.util.UUID

internal interface ReportCopyPublication<T : Any> {
    fun createTemporary(): T
    fun openTemporary(temporary: T): OutputStream
    fun renameForPublication(temporary: T, name: String, bytes: Long): T
    fun verifyPublished(document: T, bytes: Long)
    fun discard(document: T)
}

internal fun <T : Any> publishReportCopy(
    destination: ReportCopyPublication<T>,
    originalName: String,
    bytes: Long,
    write: (OutputStream) -> Unit,
) {
    var document = destination.createTemporary()
    try {
        destination.openTemporary(document).use(write)
        // SAF rename has no no-replace option. Draw a fresh suffix just before publication.
        val name = "${originalName.removeSuffix(".json")}-${UUID.randomUUID()}.json"
        document = destination.renameForPublication(document, name, bytes)
        destination.verifyPublished(document, bytes)
    } catch (failure: Exception) {
        try {
            destination.discard(document)
        } catch (cleanup: Exception) {
            failure.addSuppressed(cleanup)
        }
        throw failure
    }
}

internal class ReportCopyName(val requested: String, private val temporary: Boolean) {
    fun matches(displayName: String): Boolean {
        if (!temporary) return requested == displayName

        val expected = requested.removePrefix(".")
        val actual = displayName.removePrefix(".")
        return actual == expected ||
            actual.startsWith("$expected.") && actual.removePrefix("$expected.").matches(extension)
    }

    private companion object {
        val extension = Regex("[a-zA-Z0-9_-]{1,16}")
    }
}

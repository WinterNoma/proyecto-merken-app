package com.pulsys.app

import java.io.ByteArrayOutputStream
import java.io.IOException
import java.io.OutputStream

private const val exportName = "pulsys-export-fixture.json"
private const val blockSize = 32 * 1024

fun main() {
    val source = """{"note":"${"x".repeat(blockSize * 2)}"}""".encodeToByteArray()
    midCopyFailureCleansUpAndRetries(source)
    closeFailureCleansUp(source)
    commitFailureCleansUp(source)
    invalidPublishedSizeCleansUpAndRetries(source)
    normalizedTemporaryNameProvesOwnership()
    println("Passed 5 report publication cases.")
}

private fun midCopyFailureCleansUpAndRetries(source: ByteArray) {
    val provider = Provider(failure = "write")
    val original = provider.files.getValue(exportName).toByteArray()

    check(save(provider, source)?.message == "write")
    check(provider.bytesAtDiscard == blockSize)
    check(provider.files.keys == setOf(exportName))
    check(provider.files.getValue(exportName).toByteArray().contentEquals(original))

    provider.failure = null
    check(save(provider, source) == null)
    val copy = provider.files.keys.single { it != exportName }
    check(copy.startsWith("pulsys-export-fixture-") && copy.endsWith(".json"))
    check(provider.files.getValue(copy).toByteArray().contentEquals(source))
    check(provider.files.getValue(exportName).toByteArray().contentEquals(original))
    check(provider.created.size == 2 && provider.created.distinct().size == 2)
}

private fun closeFailureCleansUp(source: ByteArray) {
    val provider = Provider(failure = "close")
    check(save(provider, source)?.message == "close")
    check(provider.bytesAtDiscard == source.size)
    check(provider.files.keys == setOf(exportName))
}

private fun commitFailureCleansUp(source: ByteArray) {
    val provider = Provider(failure = "publish")
    check(save(provider, source)?.message == "publish")
    check(provider.bytesAtDiscard == source.size)
    check(provider.files.keys == setOf(exportName))
}

private fun invalidPublishedSizeCleansUpAndRetries(source: ByteArray) {
    val provider = Provider(failure = "verify")
    val original = provider.files.getValue(exportName).toByteArray()
    check(save(provider, source)?.message == "verify")
    check(provider.discarded == provider.renamed.single())
    check(provider.bytesAtDiscard == source.size - 1)
    check(provider.files.keys == setOf(exportName))

    provider.failure = null
    check(save(provider, source) == null)
    val retried = provider.renamed.last()
    check(retried != provider.discarded)
    check(provider.files.keys == setOf(exportName, retried))
    check(provider.files.getValue(retried).toByteArray().contentEquals(source))
    check(provider.files.getValue(exportName).toByteArray().contentEquals(original))
}

private fun normalizedTemporaryNameProvesOwnership() {
    val token = "pulsys-export-327c9d55.partial"
    val temporary = ReportCopyName(".$token", temporary = true)
    check(temporary.matches(".$token"))
    check(temporary.matches("$token.bin"))
    check(!temporary.matches("pulsys-export-594c1e67.partial.bin"))
    check(!temporary.matches("$token/other"))
    check(!temporary.matches("$token-suffix.bin"))
    val published = ReportCopyName("copy-327c9d55.json", temporary = false)
    check(!published.matches("copy-327c9d55.json.bin"))
}

private fun save(provider: Provider, source: ByteArray): Throwable? = runCatching {
    publishReportCopy(provider, exportName, source.size.toLong()) { output ->
        for (offset in source.indices step blockSize) {
            output.write(source, offset, minOf(blockSize, source.size - offset))
        }
    }
}.exceptionOrNull()

private class Provider(var failure: String?) : ReportCopyPublication<String> {
    val files = mutableMapOf(exportName to ByteArrayOutputStream().apply { write(7) })
    val created = mutableListOf<String>()
    val renamed = mutableListOf<String>()
    var discarded: String? = null
        private set
    var bytesAtDiscard: Int? = null
        private set
    private val closed = mutableSetOf<String>()

    override fun createTemporary(): String {
        val temporary = ".partial-${created.size}"
        created += temporary
        check(files.put(temporary, ByteArrayOutputStream()) == null)
        return temporary
    }

    override fun openTemporary(temporary: String): OutputStream {
        val file = files.getValue(temporary)
        return object : OutputStream() {
            override fun write(value: Int) = error("Expected block writes")

            override fun write(bytes: ByteArray, offset: Int, length: Int) {
                if (file.size() >= blockSize && failure == "write") throw IOException("write")
                file.write(bytes, offset, length)
            }

            override fun close() {
                closed += temporary
                if (failure == "close") throw IOException("close")
            }
        }
    }

    override fun renameForPublication(temporary: String, name: String, bytes: Long): String {
        check(temporary in closed)
        check(name !in files)
        if (failure == "publish") throw IOException("publish")
        val file = checkNotNull(files.remove(temporary))
        check(file.size().toLong() == bytes)
        files[name] = if (failure == "verify") {
            ByteArrayOutputStream().apply { write(file.toByteArray().dropLast(1).toByteArray()) }
        } else {
            file
        }
        renamed += name
        return name
    }

    override fun verifyPublished(document: String, bytes: Long) {
        if (files.getValue(document).size().toLong() != bytes) throw IOException("verify")
    }

    override fun discard(document: String) {
        check(document in renamed || document in created && document in closed)
        discarded = document
        bytesAtDiscard = checkNotNull(files.remove(document)).size()
    }
}

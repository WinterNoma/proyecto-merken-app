package com.pulsys.app

import android.content.ContentResolver
import android.net.Uri
import android.system.Os
import android.system.OsConstants
import android.system.StructStat
import java.io.File
import java.io.FileDescriptor
import java.io.OutputStream

internal class ReportCopySource private constructor(
    private val file: File,
    private val bytes: Long,
    private val identity: FileIdentity,
) {
    fun copyTo(resolver: ContentResolver, destination: Uri) {
        withExportFile(file, bytes) { descriptor, opened ->
            check(opened == identity)
            publishReportCopy(ReportCopyDirectory(resolver, destination), file.name, bytes) { output ->
                writeContents(descriptor, output)
                check(verifyFile(Os.fstat(descriptor), bytes) == identity)
            }
        }
    }

    private fun writeContents(descriptor: FileDescriptor, output: OutputStream) {
        val buffer = ByteArray(32 * 1024)
        var bytesRemaining = bytes
        while (bytesRemaining > 0) {
            val readLimit = minOf(bytesRemaining, buffer.size.toLong()).toInt()
            val bytesRead = Os.read(descriptor, buffer, 0, readLimit)
            check(bytesRead > 0)
            output.write(buffer, 0, bytesRead)
            bytesRemaining -= bytesRead.toLong()
        }
        check(Os.read(descriptor, buffer, 0, 1) == 0)
    }

    private data class FileIdentity(val device: Long, val inode: Long)

    companion object {
        private val exportFileName = Regex("pulsys-export-[a-zA-Z0-9-]+[.]json")

        fun fromReceipt(privateDirectory: File, path: String, bytes: Long): ReportCopySource {
            val name = File(path).name
            check(exportFileName.matches(name))
            val receiptParent = File(privateDirectory, "exports")
            check(path == File(receiptParent, name).path)
            val canonicalParent = File(privateDirectory.canonicalFile, "exports")
            check(receiptParent.canonicalFile == canonicalParent)
            val source = File(canonicalParent, name)
            check(source.canonicalFile == source)
            return withExportFile(source, bytes) { _, identity ->
                ReportCopySource(source, bytes, identity)
            }
        }

        private fun <T> withExportFile(
            file: File,
            bytes: Long,
            use: (FileDescriptor, FileIdentity) -> T,
        ): T {
            val parent = checkNotNull(file.parent)
            val parentBefore = Os.lstat(parent)
            check(OsConstants.S_ISDIR(parentBefore.st_mode))
            val before = verifyFile(Os.lstat(file.path), bytes)
            val flags = OsConstants.O_RDONLY or OsConstants.O_NOFOLLOW or OsConstants.O_NONBLOCK
            val descriptor = Os.open(file.path, flags, 0)
            try {
                val opened = verifyFile(Os.fstat(descriptor), bytes)
                check(opened == before && identityOf(Os.lstat(parent)) == identityOf(parentBefore))
                return use(descriptor, opened)
            } finally {
                Os.close(descriptor)
            }
        }

        private fun verifyFile(stat: StructStat, bytes: Long): FileIdentity {
            check(OsConstants.S_ISREG(stat.st_mode) && stat.st_size == bytes && stat.st_nlink == 1L)
            return identityOf(stat)
        }

        private fun identityOf(stat: StructStat): FileIdentity =
            FileIdentity(stat.st_dev, stat.st_ino)
    }
}

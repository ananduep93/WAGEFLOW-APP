package com.example.wageflow

import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageInfo
import android.content.pm.PackageInstaller
import android.content.pm.PackageManager
import android.os.Build
import android.widget.Toast
import java.io.File
import java.net.URL
import java.security.MessageDigest
import javax.net.ssl.HttpsURLConnection

class ReleaseInstaller(private val context: Context) {
    private val pm = context.packageManager
    private val name = context.packageName

    fun install(version: String, digest: String, size: Int) {
        require(version.matches(Regex("""\d+\.\d+\.\d+""")))
        require(size in 1..250_000_000)
        val apk = File.createTempFile("update-", ".apk", context.cacheDir)
        try {
            val url = "https://github.com/ananduep93/WAGEFLOW-APP/releases/download/v$version/Kooli-$version.apk"
            val connection = URL(url).openConnection() as HttpsURLConnection
            connection.connectTimeout = 15000
            connection.readTimeout = 45000
            val sha = MessageDigest.getInstance("SHA-256")
            try {
                require(connection.responseCode == 200 && connection.url.protocol == "https")
                connection.inputStream.use { source ->
                    apk.outputStream().use { output ->
                        val bytes = ByteArray(64 * 1024)
                        var total = 0
                        while (true) {
                            val n = source.read(bytes)
                            if (n < 0) break
                            total += n
                            require(total <= size)
                            sha.update(bytes, 0, n)
                            output.write(bytes, 0, n)
                        }
                        require(total == size)
                    }
                }
            } finally {
                connection.disconnect()
            }
            require(sha.digest().joinToString("") { "%02x".format(it) } == digest)
            verify(apk, version)
            commit(apk)
        } finally {
            apk.delete()
        }
    }

    @Suppress("DEPRECATION")
    private fun verify(apk: File, version: String) {
        val flags = if (Build.VERSION.SDK_INT >= 28) PackageManager.GET_SIGNING_CERTIFICATES else PackageManager.GET_SIGNATURES
        val installed = pm.getPackageInfo(name, flags)
        val candidate = requireNotNull(pm.getPackageArchiveInfo(apk.path, flags))
        fun PackageInfo.code() = if (Build.VERSION.SDK_INT >= 28) longVersionCode else versionCode.toLong()
        fun PackageInfo.signers() = if (Build.VERSION.SDK_INT >= 28) signingInfo?.apkContentsSigners else signatures
        require(candidate.packageName == name && candidate.versionName == version && candidate.code() > installed.code())
        val trusted = requireNotNull(installed.signers()).toSet()
        require(trusted.isNotEmpty() && trusted == candidate.signers()?.toSet())
    }

    private fun commit(apk: File) {
        val installer = pm.packageInstaller
        val params = PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL)
        params.setAppPackageName(name)
        params.setSize(apk.length())
        if (Build.VERSION.SDK_INT >= 31) {
            params.setRequireUserAction(PackageInstaller.SessionParams.USER_ACTION_NOT_REQUIRED)
        }
        val id = installer.createSession(params)
        try {
            installer.openSession(id).use { session ->
                session.openWrite("base.apk", 0, apk.length()).use { output ->
                    apk.inputStream().use { input -> input.copyTo(output) }
                    session.fsync(output)
                }
                // PackageInstaller supplies the result extras to this private, explicit receiver.
                val flags = PendingIntent.FLAG_UPDATE_CURRENT or
                    (if (Build.VERSION.SDK_INT >= 31) PendingIntent.FLAG_MUTABLE else 0)
                val callback = PendingIntent.getBroadcast(context, id, Intent(context, InstallResult::class.java), flags)
                session.commit(callback.intentSender)
            }
        } catch (e: Exception) {
            installer.abandonSession(id)
            throw e
        }
    }
}

class InstallResult : BroadcastReceiver() {
    @Suppress("DEPRECATION")
    override fun onReceive(context: Context, intent: Intent) {
        val message = when (intent.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE)) {
            PackageInstaller.STATUS_SUCCESS -> return
            PackageInstaller.STATUS_PENDING_USER_ACTION -> {
                val prompt = intent.getParcelableExtra<Intent>(Intent.EXTRA_INTENT)
                if (prompt != null) {
                    context.startActivity(prompt.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                    return
                }
                "Open Kooli settings to retry the update."
            }
            PackageInstaller.STATUS_FAILURE_CONFLICT -> "Update conflict. Check for another WageFlow or Kooli install."
            PackageInstaller.STATUS_FAILURE_STORAGE -> "Not enough storage. Free up space and retry."
            PackageInstaller.STATUS_FAILURE_BLOCKED -> "Android blocked this update. Check the security notice."
            PackageInstaller.STATUS_FAILURE_INCOMPATIBLE -> "This update is incompatible with this phone."
            PackageInstaller.STATUS_FAILURE_INVALID -> "Invalid update file. Download it again from Kooli settings."
            PackageInstaller.STATUS_FAILURE_ABORTED -> "Update cancelled. Retry from Kooli settings."
            else -> "Update not installed. Try again in Kooli settings."
        }
        Toast.makeText(context, message, Toast.LENGTH_LONG).show()
    }
}

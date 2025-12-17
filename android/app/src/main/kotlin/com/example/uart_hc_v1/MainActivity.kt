package com.example.uart_hc_v1
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream

class MainActivity : FlutterActivity() {

  private val CHANNEL = "tty_sender/serial"
  private val rxBuffers = HashMap<String, StringBuilder>()

  override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
    super.configureFlutterEngine(flutterEngine)

    MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
      when (call.method) {
        "listPorts" -> result.success(listPorts())
        "init" -> {
          val port = call.argument<String>("port") ?: "/dev/ttyS0"
          val baud = call.argument<Int>("baud") ?: 115200
          result.success(initPort(port, baud))
        }
        "send" -> {
          val port = call.argument<String>("port") ?: "/dev/ttyS0"
          val text = call.argument<String>("text") ?: ""
          val newline = call.argument<Boolean>("newline") ?: false
          result.success(sendText(port, text, newline))
        }
        "readAvailable" -> {
          val port = call.argument<String>("port") ?: "/dev/ttyS0"
          result.success(readAvailable(port))
        }
        else -> result.notImplemented()
      }
    }
  }

  private fun listPorts(): List<String> {
    val prefixes = listOf("ttyS", "ttyHS", "ttyUSB", "ttyACM")
    val dir = File("/dev")
    val files = dir.listFiles() ?: return emptyList()
    return files
      .filter { f -> prefixes.any { p -> f.name.startsWith(p) } }
      .map { f -> "/dev/${f.name}" }
      .sorted()
  }

  private fun initPort(port: String, baud: Int): String {
    val cmd = "stty -F ${shEscape(port)} $baud cs8 -cstopb -parenb -ixon -ixoff -crtscts"
    val ok = runSh(cmd)
    if (!ok) return "INIT FAILED ($port) (no permission / stty not available)"
    rxBuffers.getOrPut(port) { StringBuilder() }
    return "INIT OK ($port, $baud 8N1)"
  }

  private fun sendText(port: String, text: String, newline: Boolean): String {
    val data = if (newline) (text + "\n") else text
    return try {
      FileOutputStream(File(port)).use { fos ->
        fos.write(data.toByteArray(Charsets.US_ASCII))
        fos.flush()
      }
      "SENT (${data.length} chars) -> $port"
    } catch (e: Exception) {
      "SEND FAILED ($port): ${e.javaClass.simpleName}: ${e.message}"
    }
  }

  private fun readAvailable(port: String): String {
    val sb = rxBuffers.getOrPut(port) { StringBuilder() }
    return try {
      val f = File(port)
      FileInputStream(f).use { fis ->
        val buf = ByteArray(256)
        while (fis.available() > 0) {
          val n = fis.read(buf)
          if (n <= 0) break
          sb.append(String(buf, 0, n, Charsets.US_ASCII))
          if (sb.length > 4096) sb.delete(0, sb.length - 2048)
        }
      }
      val out = sb.toString()
      sb.setLength(0)
      out
    } catch (_: Exception) {
      ""
    }
  }

  private fun runSh(command: String): Boolean {
    return try {
      val p = ProcessBuilder("sh", "-c", command)
        .redirectErrorStream(true)
        .start()
      p.waitFor() == 0
    } catch (_: Exception) {
      false
    }
  }

  private fun shEscape(path: String): String {
    return "'" + path.replace("'", "'\\''") + "'"
  }
}

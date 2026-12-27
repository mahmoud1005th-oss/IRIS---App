package com.example.iris_app

import android.app.ActivityManager
import android.app.role.RoleManager
import android.content.Context
import android.content.Intent
import android.os.BatteryManager
import android.os.Build
import android.os.Debug
import android.provider.Settings
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterEngineCache
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel

/**
 * الجسر بين Flutter والجزء الأندرويدي: تشغيل/إيقاف خدمة السماع، أرقام القياس
 * (بطارية، رام، مرات إعادة التشغيل)، ودور المساعد الافتراضي.
 */
class MainActivity : FlutterFragmentActivity() {

    private val channelName = "iris/wake"
    private var roleResult: MethodChannel.Result? = null

    /**
     * المحرك بيعيش في الكاش ومش بيتمسح مع الشاشة، عشان الكشف يفضل شغال
     * والموبايل مقفول أو التطبيق في الخلفية. الخدمة هي اللي بتخلّي العملية عايشة.
     */
    override fun provideFlutterEngine(context: Context): FlutterEngine {
        val cache = FlutterEngineCache.getInstance()
        cache.get(ENGINE_ID)?.let { return it }
        val engine = FlutterEngine(context.applicationContext)
        engine.dartExecutor.executeDartEntrypoint(DartExecutor.DartEntrypoint.createDefault())
        cache.put(ENGINE_ID, engine)
        return engine
    }

    override fun shouldDestroyEngineWithHost(): Boolean = false

    /** بتجيب التطبيق قدام الشاشة لما الكلمة تتلقط، حتى لو الشاشة مقفولة. */
    private fun bringToFront() {
        try {
            val i = Intent(this, MainActivity::class.java)
            i.addFlags(
                Intent.FLAG_ACTIVITY_NEW_TASK or
                    Intent.FLAG_ACTIVITY_REORDER_TO_FRONT or
                    Intent.FLAG_ACTIVITY_SINGLE_TOP
            )
            i.putExtra(EXTRA_WAKE, true)
            startActivity(i)
        } catch (_: Exception) {
        }
    }

    private fun wakeWindowFlags(intent: Intent?) {
        if (intent?.getBooleanExtra(EXTRA_WAKE, false) != true) return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(true)
            setTurnScreenOn(true)
        }
    }

    override fun onCreate(savedInstanceState: android.os.Bundle?) {
        super.onCreate(savedInstanceState)
        wakeWindowFlags(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        wakeWindowFlags(intent)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "start" -> {
                        WakeService.start(this)
                        result.success(true)
                    }
                    "stop" -> {
                        WakeService.stop(this)
                        result.success(false)
                    }
                    "running" -> result.success(WakeService.running)
                    "stats" -> result.success(stats())
                    "deviceInfo" -> result.success(deviceInfo())
                    "assistantRole" -> result.success(isAssistant())
                    "requestAssistant" -> requestAssistant(result)
                    "bringToFront" -> {
                        bringToFront()
                        result.success(true)
                    }
                    "assistantSettings" -> {
                        openAssistantSettings()
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    /** sdk;model;manufacturer */
    private fun deviceInfo(): String =
        "${Build.VERSION.SDK_INT};${Build.MODEL};${Build.MANUFACTURER}"

    private fun isAssistant(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return false
        val rm = getSystemService(RoleManager::class.java) ?: return false
        return rm.isRoleHeld(RoleManager.ROLE_ASSISTANT)
    }

    private fun requestAssistant(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
            result.success(false)
            return
        }
        val rm = getSystemService(RoleManager::class.java)
        if (rm == null) {
            result.success(false)
            return
        }
        if (rm.isRoleHeld(RoleManager.ROLE_ASSISTANT)) {
            result.success(true)
            return
        }
        roleResult = result
        try {
            startActivityForResult(rm.createRequestRoleIntent(RoleManager.ROLE_ASSISTANT), ROLE_CODE)
        } catch (e: Exception) {
            roleResult = null
            result.success(false)
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == ROLE_CODE) {
            roleResult?.success(isAssistant())
            roleResult = null
        }
    }

    private fun openAssistantSettings() {
        try {
            val i = Intent(Settings.ACTION_VOICE_INPUT_SETTINGS)
            i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            startActivity(i)
        } catch (_: Exception) {
        }
    }

    /** running;battery%;chargeCounterµAh;rssMB;starts;lastBeatMs */
    private fun stats(): String {
        val bm = getSystemService(Context.BATTERY_SERVICE) as? BatteryManager
        val pct = bm?.getIntProperty(BatteryManager.BATTERY_PROPERTY_CAPACITY) ?: -1
        val charge = bm?.getLongProperty(BatteryManager.BATTERY_PROPERTY_CHARGE_COUNTER) ?: -1L
        val am = getSystemService(Context.ACTIVITY_SERVICE) as? ActivityManager
        var rssMb = -1
        try {
            val info = Debug.MemoryInfo()
            val pids = intArrayOf(android.os.Process.myPid())
            val mem = am?.getProcessMemoryInfo(pids)
            if (mem != null && mem.isNotEmpty()) {
                mem[0].getTotalPss()
                info.getTotalPss()
                rssMb = mem[0].totalPss / 1024
            }
        } catch (_: Exception) {
        }
        val sp = getSharedPreferences(WakeService.PREFS, Context.MODE_PRIVATE)
        val starts = sp.getInt(WakeService.KEY_STARTS, 0)
        val lastBeat = sp.getLong(WakeService.KEY_BEAT, 0L)
        return "${if (WakeService.running) 1 else 0};$pct;$charge;$rssMb;$starts;$lastBeat"
    }

    companion object {
        private const val ROLE_CODE = 4402
        private const val ENGINE_ID = "iris_engine"
        private const val EXTRA_WAKE = "iris_wake"
    }
}

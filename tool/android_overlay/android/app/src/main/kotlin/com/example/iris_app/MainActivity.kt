package com.example.iris_app

import android.app.ActivityManager
import android.app.role.RoleManager
import android.content.Context
import android.content.Intent
import android.os.BatteryManager
import android.os.Build
import android.os.Debug
import android.provider.Settings
import android.app.SearchManager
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
                    "batteryExemption" -> {
                        requestBatteryExemption()
                        result.success(true)
                    }
                    "assistantSettings" -> {
                        openAssistantSettings()
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "iris/phone")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "openApp" -> openApp(
                        call.argument<String>("label") ?: "",
                        call.argument<String>("query") ?: "",
                        result
                    )
                    else -> result.notImplemented()
                }
            }
    }

    /** بيدوّر على التطبيق بالاسم ويفتحه، ولو فيه كلمة بحث بيدور جواها. */
    private fun openApp(label: String, query: String, result: MethodChannel.Result) {
        try {
            val pm = packageManager
            val apps = pm.queryIntentActivities(
                Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER), 0
            )
            val aliases = mapOf(
                "يوتيوب" to "youtube", "واتساب" to "whatsapp", "واتس" to "whatsapp",
                "فيسبوك" to "facebook", "انستجرام" to "instagram", "انستا" to "instagram",
                "تيك توك" to "tiktok", "تليجرام" to "telegram", "تلجرام" to "telegram",
                "كروم" to "chrome", "جيميل" to "gmail", "خرائط" to "maps", "خرايط" to "maps",
                "كاميرا" to "camera", "معرض" to "photos", "جاليري" to "gallery",
                "اعدادات" to "settings", "تقويم" to "calendar", "سبوتيفاي" to "spotify",
                "بلاي ستور" to "play store", "ستور" to "store", "يوتيوب جوجل" to "youtube"
            )
            var want = norm(label)
            for ((k, v) in aliases) {
                if (want == k || want.contains(k)) {
                    want = v
                    break
                }
            }
            var bestPkg: String? = null
            var bestLabel = ""
            var bestScore = 0
            for (info in apps) {
                val l = info.loadLabel(pm).toString()
                val n = norm(l)
                val score = when {
                    n == want -> 100
                    n.startsWith(want) || want.startsWith(n) -> 80
                    n.contains(want) -> 65
                    want.contains(n) && n.length >= 3 -> 60
                    else -> 0
                }
                if (score > bestScore) {
                    bestScore = score
                    bestPkg = info.activityInfo.packageName
                    bestLabel = l
                }
            }
            if (bestPkg == null || bestScore < 55) {
                result.success("notfound")
                return
            }
            if (query.isNotBlank()) {
                val si = Intent(Intent.ACTION_SEARCH).setPackage(bestPkg)
                    .putExtra(SearchManager.QUERY, query)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                try {
                    startActivity(si)
                    result.success("ok:" + bestLabel)
                    return
                } catch (_: Exception) {
                }
                val enc = java.net.URLEncoder.encode(query, "UTF-8")
                val url = if (bestPkg.contains("youtube"))
                    "https://www.youtube.com/results?search_query=" + enc
                else
                    "https://www.google.com/search?q=" + enc
                val vi = Intent(Intent.ACTION_VIEW, android.net.Uri.parse(url))
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                if (bestPkg.contains("youtube")) vi.setPackage(bestPkg)
                try {
                    startActivity(vi)
                    result.success("ok:" + bestLabel)
                    return
                } catch (_: Exception) {
                }
            }
            val li = pm.getLaunchIntentForPackage(bestPkg)
            if (li == null) {
                result.success("notfound")
                return
            }
            li.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            startActivity(li)
            result.success("ok:" + bestLabel)
        } catch (e: Exception) {
            result.success("error:" + (e.message ?: "?"))
        }
    }

    private fun norm(s: String): String = s.lowercase()
        .replace("أ", "ا").replace("إ", "ا").replace("آ", "ا")
        .replace("ة", "ه").replace("ى", "ي").replace("ـ", "")
        .trim()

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

    /** بيطلب من النظام إنه ما يقتلش IRIS في الخلفية. */
    private fun requestBatteryExemption() {
        try {
            val pw = getSystemService(Context.POWER_SERVICE) as? android.os.PowerManager
            if (pw?.isIgnoringBatteryOptimizations(packageName) == true) return
            val i = Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS)
            i.data = android.net.Uri.parse("package:" + packageName)
            i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            startActivity(i)
        } catch (_: Exception) {
            try {
                startActivity(
                    Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                )
            } catch (_: Exception) {
            }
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

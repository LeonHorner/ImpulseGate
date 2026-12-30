package at.leonhorner.impulsegate.blocking

import android.accessibilityservice.AccessibilityService
import android.app.usage.UsageStatsManager
import android.content.Intent
import android.view.accessibility.AccessibilityEvent
import at.leonhorner.impulsegate.core.PolicyEngine
import at.leonhorner.impulsegate.data.FileStateStore
import at.leonhorner.impulsegate.ui.ShieldActivity
import java.io.File
import java.time.LocalDate
import java.time.ZoneId

class ImpulseAccessibilityService : AccessibilityService() {
    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        if (event?.eventType != AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED) return
        val pkg = event.packageName?.toString() ?: return
        if (pkg == packageName) return

        val store = FileStateStore(File(filesDir, "impulsegate-state.json"))
        val state = store.load()
        val now = System.currentTimeMillis()
        val usageMinutes = queryTodayUsageMinutes(pkg, now)

        if (
            PolicyEngine.shouldBlockPackage(
                packageName = pkg,
                state = state,
                dailyUsageMinutes = usageMinutes,
                nowEpochMillis = now,
            )
        ) {
            val shieldIntent =
                Intent(this, ShieldActivity::class.java).apply {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
                    putExtra(ShieldActivity.EXTRA_BLOCKED_PACKAGE, pkg)
                }
            startActivity(shieldIntent)
        }
    }

    override fun onInterrupt() = Unit

    private fun queryTodayUsageMinutes(targetPackage: String, nowEpochMillis: Long): Int {
        val manager = getSystemService(USAGE_STATS_SERVICE) as? UsageStatsManager ?: return 0
        val startOfDay =
            LocalDate.now(ZoneId.systemDefault())
                .atStartOfDay(ZoneId.systemDefault())
                .toInstant()
                .toEpochMilli()
        val stats =
            manager.queryUsageStats(UsageStatsManager.INTERVAL_DAILY, startOfDay, nowEpochMillis)
        val totalMillis =
            stats
                .orEmpty()
                .filter { it.packageName == targetPackage }
                .sumOf { it.totalTimeInForeground }
        return (totalMillis / 60_000L).toInt()
    }
}

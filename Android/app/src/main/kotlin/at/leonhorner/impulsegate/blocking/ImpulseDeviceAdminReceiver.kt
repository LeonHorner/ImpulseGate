package at.leonhorner.impulsegate.blocking

import android.app.admin.DeviceAdminReceiver
import android.content.Context
import android.content.Intent

class ImpulseDeviceAdminReceiver : DeviceAdminReceiver() {
    override fun onDisableRequested(context: Context, intent: Intent): CharSequence =
        "Disabling ImpulseGate admin removes uninstall protection."
}

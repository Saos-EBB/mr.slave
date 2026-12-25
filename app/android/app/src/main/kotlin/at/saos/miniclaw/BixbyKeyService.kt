package at.saos.miniclaw

import android.accessibilityservice.AccessibilityService
import android.content.Intent
import android.view.KeyEvent
import android.view.accessibility.AccessibilityEvent

/**
 * Macht aus der Bixby-Taste die Sprechtaste. Bekommt laut `bixby_key.xml` nur
 * Hardware-Tasten, keine Bildschirminhalte, und reicht alle anderen durch.
 */
class BixbyKeyService : AccessibilityService() {
    override fun onKeyEvent(event: KeyEvent): Boolean {
        if (event.scanCode != BIXBY_SCAN_CODE) return false
        if (event.action == KeyEvent.ACTION_DOWN && event.repeatCount == 0) {
            startActivity(
                Intent(this, MainActivity::class.java)
                    .setAction(MainActivity.ACTION_TALK)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            )
        }
        return true
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent) = Unit

    override fun onInterrupt() = Unit

    private companion object {
        /** `key 703 WINK` in `/system/usr/keylayout/Generic.kl` am Note 8. */
        const val BIXBY_SCAN_CODE = 703
    }
}

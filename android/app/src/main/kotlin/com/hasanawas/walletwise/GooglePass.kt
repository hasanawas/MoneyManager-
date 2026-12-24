package com.hasanawas.walletwise

import androidx.activity.result.IntentSenderRequest
import androidx.activity.result.contract.ActivityResultContracts
import com.google.android.gms.auth.api.identity.AuthorizationRequest
import com.google.android.gms.auth.api.identity.ClearTokenRequest
import com.google.android.gms.auth.api.identity.Identity
import com.google.android.gms.common.api.ApiException
import com.google.android.gms.common.api.CommonStatusCodes
import com.google.android.gms.common.api.Scope
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * Gets a short-lived pass to the app's own hidden folder in the person's Google
 * Drive. It opens nothing else: no emails, no other files.
 */
class GooglePass(private val activity: FlutterFragmentActivity) {
    private var waiting: MethodChannel.Result? = null

    // Made with the activity, because Android only accepts it before the start.
    private val window = activity.registerForActivityResult(
        ActivityResultContracts.StartIntentSenderForResult(),
    ) { answer ->
        val result = waiting ?: return@registerForActivityResult
        waiting = null
        try {
            val token = Identity.getAuthorizationClient(activity)
                .getAuthorizationResultFromIntent(answer.data).accessToken
            if (token == null) notAllowed(result) else result.success(token)
        } catch (e: ApiException) {
            fail(result, e)
        }
    }

    fun listen(messenger: BinaryMessenger) {
        MethodChannel(messenger, "walletwise/google").setMethodCallHandler { call, result ->
            when (call.method) {
                "pass" -> pass(call.arguments as Boolean, result)
                "forget" -> Identity.getAuthorizationClient(activity)
                    .clearToken(
                        ClearTokenRequest.builder().setToken(call.arguments as String).build(),
                    )
                    .addOnCompleteListener { result.success(null) }
                else -> result.notImplemented()
            }
        }
    }

    private fun pass(ask: Boolean, result: MethodChannel.Result) {
        val request = AuthorizationRequest.builder()
            .setRequestedScopes(listOf(Scope("https://www.googleapis.com/auth/drive.appdata")))
            .build()
        Identity.getAuthorizationClient(activity).authorize(request)
            .addOnSuccessListener { answer ->
                val consent = answer.pendingIntent
                when {
                    !answer.hasResolution() && answer.accessToken != null ->
                        result.success(answer.accessToken)
                    ask && consent != null && waiting == null -> {
                        waiting = result
                        window.launch(IntentSenderRequest.Builder(consent.intentSender).build())
                    }
                    else -> notAllowed(result)
                }
            }
            .addOnFailureListener { fail(result, it) }
    }

    private fun notAllowed(result: MethodChannel.Result) =
        result.error("not_allowed", null, null)

    private fun fail(result: MethodChannel.Result, e: Exception) {
        val code = when ((e as? ApiException)?.statusCode) {
            CommonStatusCodes.CANCELED, CommonStatusCodes.SIGN_IN_REQUIRED -> "not_allowed"
            CommonStatusCodes.NETWORK_ERROR, CommonStatusCodes.TIMEOUT -> "offline"
            else -> "unavailable"
        }
        result.error(code, e.message, null)
    }
}

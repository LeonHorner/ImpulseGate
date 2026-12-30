package at.leonhorner.impulsegate.ai

import at.leonhorner.impulsegate.core.AppRuleConfig
import at.leonhorner.impulsegate.core.ChatMessage
import at.leonhorner.impulsegate.core.GatekeeperDecision
import at.leonhorner.impulsegate.core.GatekeeperPromptBuilder
import at.leonhorner.impulsegate.core.GatekeeperResponseParser
import at.leonhorner.impulsegate.core.PolicyLimits
import com.google.mlkit.genai.common.DownloadStatus
import com.google.mlkit.genai.common.FeatureStatus
import com.google.mlkit.genai.prompt.Generation
import kotlinx.coroutines.flow.collect

enum class GatekeeperAvailability {
    AVAILABLE,
    DOWNLOADABLE,
    DOWNLOADING,
    UNAVAILABLE,
}

interface LocalGatekeeperEngine {
    suspend fun checkAvailability(): GatekeeperAvailability

    suspend fun downloadModel(onProgress: (Long) -> Unit = {}): Boolean

    suspend fun evaluate(
        messages: List<ChatMessage>,
        config: AppRuleConfig,
        nowEpochMillis: Long,
        followUpsUsed: Int,
        languageCode: String,
    ): GatekeeperDecision

    fun close() {}
}

class GeminiNanoGatekeeperEngine : LocalGatekeeperEngine {
    private val client = Generation.getClient()

    override suspend fun checkAvailability(): GatekeeperAvailability =
        runCatching {
                when (client.checkStatus()) {
                    FeatureStatus.AVAILABLE -> GatekeeperAvailability.AVAILABLE
                    FeatureStatus.DOWNLOADABLE -> GatekeeperAvailability.DOWNLOADABLE
                    FeatureStatus.DOWNLOADING -> GatekeeperAvailability.DOWNLOADING
                    else -> GatekeeperAvailability.UNAVAILABLE
                }
            }
            .getOrElse { GatekeeperAvailability.UNAVAILABLE }

    override suspend fun downloadModel(onProgress: (Long) -> Unit): Boolean =
        runCatching {
                var completed = false
                client.download().collect { status ->
                    when (status) {
                        is DownloadStatus.DownloadProgress -> onProgress(status.totalBytesDownloaded)
                        is DownloadStatus.DownloadCompleted -> completed = true
                        is DownloadStatus.DownloadFailed -> completed = false
                        else -> Unit
                    }
                }
                completed
            }
            .getOrElse { false }

    override suspend fun evaluate(
        messages: List<ChatMessage>,
        config: AppRuleConfig,
        nowEpochMillis: Long,
        followUpsUsed: Int,
        languageCode: String,
    ): GatekeeperDecision {
        val prompt =
            GatekeeperPromptBuilder.buildPrompt(
                messages = messages,
                config = config,
                nowEpochMillis = nowEpochMillis,
                followUpsUsed = followUpsUsed,
                languageCode = languageCode,
            )
        val response = client.generateContent(prompt)
        val text = response.candidates.firstOrNull()?.text.orEmpty()
        val limits = PolicyLimits.forStrictness(config.gatekeeper.strictness)
        return GatekeeperResponseParser.parse(text, fallbackHoldMinutes = limits.defaultHoldMinutes)
    }

    override fun close() {
        runCatching { client.close() }
    }
}

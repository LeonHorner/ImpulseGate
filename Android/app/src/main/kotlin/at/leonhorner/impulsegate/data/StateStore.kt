package at.leonhorner.impulsegate.data

import at.leonhorner.impulsegate.core.ImpulseGateState
import java.io.File
import kotlinx.serialization.json.Json

interface StateStore {
    fun load(): ImpulseGateState

    fun save(state: ImpulseGateState)
}

class FileStateStore(private val file: File) : StateStore {
    private val json = Json {
        ignoreUnknownKeys = true
        encodeDefaults = true
    }

    override fun load(): ImpulseGateState {
        if (!file.exists()) return ImpulseGateState()
        return runCatching { json.decodeFromString<ImpulseGateState>(file.readText()) }
            .getOrElse { ImpulseGateState() }
    }

    override fun save(state: ImpulseGateState) {
        file.parentFile?.mkdirs()
        val tempFile = File(file.parentFile, "${file.name}.tmp")
        tempFile.writeText(json.encodeToString(state))
        if (!tempFile.renameTo(file)) {
            file.writeText(json.encodeToString(state))
            tempFile.delete()
        }
    }
}

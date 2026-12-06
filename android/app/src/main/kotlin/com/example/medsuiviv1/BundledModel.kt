package com.example.medsuiviv1

import android.content.Context
import android.content.res.AssetManager
import java.io.File
import java.util.Properties

internal object BundledModel {
    fun prepare(context: Context) {
        val properties = Properties()
        context.assets.open("medgemma_bundle/model.properties").use { properties.load(it) }
        ChunkModel.install(File(context.noBackupFilesDir, "local_ai"), properties) { name ->
            context.assets.open("medgemma_bundle/$name", AssetManager.ACCESS_STREAMING)
        }
    }
}

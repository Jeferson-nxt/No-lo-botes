package com.nolobotes

import android.app.Application
import com.nolobotes.data.alerts.AlertNotifier

class NoLoBotesApplication : Application() {
    val container: AppContainer by lazy { AppContainer(this) }
    override fun onCreate() {
        super.onCreate()
        AlertNotifier.createChannel(this)
    }
}

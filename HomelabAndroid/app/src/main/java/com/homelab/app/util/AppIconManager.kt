package com.homelab.app.util

import android.content.ComponentName
import android.content.Context
import android.content.pm.PackageManager
import android.util.Log
import com.homelab.app.BuildConfig
import dagger.hilt.android.qualifiers.ApplicationContext
import javax.inject.Inject
import javax.inject.Singleton

@Singleton
class AppIconManager
    @Inject
    constructor(
        @ApplicationContext private val context: Context,
    ) {
        fun isApplied(option: AppIconOption): Boolean {
            return try {
                val packageManager = context.packageManager
                val packageName = context.packageName
                val selectedComponent = option.componentName(packageName)
                val selectedState = packageManager.getComponentEnabledSetting(selectedComponent)
                if (selectedState != PackageManager.COMPONENT_ENABLED_STATE_ENABLED &&
                    !(option == AppIconOption.DEFAULT && selectedState == PackageManager.COMPONENT_ENABLED_STATE_DEFAULT)
                ) {
                    return false
                }

                AppIconOption.entries
                    .filter { it != option }
                    .all { candidate ->
                        packageManager.getComponentEnabledSetting(candidate.componentName(packageName)) ==
                            PackageManager.COMPONENT_ENABLED_STATE_DISABLED
                    }
            } catch (error: Exception) {
                // On MIUI/Xiaomi devices the PackageManager may throw SecurityException or
                // NameNotFoundException for component aliases. Treat as "not applied" so the
                // caller can attempt to re-apply without crashing.
                Log.e("AppIconManager", "Failed to check icon state for ${option.persistedValue}", error)
                false
            }
        }

        fun apply(option: AppIconOption): Boolean =
            try {
                applyAliases(option)
            } catch (error: Exception) {
                Log.e("AppIconManager", "Failed to switch launcher alias", error)
                false
            }

        private fun applyAliases(option: AppIconOption): Boolean {
            val packageManager = context.packageManager
            val packageName = context.packageName

            if (BuildConfig.DEBUG) {
                val debugRunAlias = ComponentName(packageName, "$packageName.launcher.DebugLauncherAlias")
                if (packageManager.getComponentEnabledSetting(debugRunAlias) != PackageManager.COMPONENT_ENABLED_STATE_ENABLED) {
                    try {
                        packageManager.setComponentEnabledSetting(
                            debugRunAlias,
                            PackageManager.COMPONENT_ENABLED_STATE_ENABLED,
                            PackageManager.DONT_KILL_APP,
                        )
                    } catch (error: Exception) {
                        Log.e("AppIconManager", "Failed to keep debug run alias enabled", error)
                    }
                }
            }

            val orderedOptions = listOf(option) + AppIconOption.entries.filter { it != option }

            for (candidate in orderedOptions) {
                val componentName = candidate.componentName(packageName)
                val desiredState =
                    if (candidate == option) {
                        PackageManager.COMPONENT_ENABLED_STATE_ENABLED
                    } else {
                        PackageManager.COMPONENT_ENABLED_STATE_DISABLED
                    }

                val currentState = packageManager.getComponentEnabledSetting(componentName)
                if (currentState == desiredState) {
                    continue
                }

                packageManager.setComponentEnabledSetting(
                    componentName,
                    desiredState,
                    PackageManager.DONT_KILL_APP,
                )
                if (packageManager.getComponentEnabledSetting(componentName) != desiredState) {
                    return false
                }
            }

            return true
        }
    }

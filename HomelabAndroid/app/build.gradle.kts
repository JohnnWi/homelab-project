plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.plugin.serialization")
    id("org.jetbrains.kotlin.plugin.compose")
    id("com.google.devtools.ksp")
    id("com.google.dagger.hilt.android")
    jacoco
}

android {
    namespace = "com.homelab.app"
    compileSdk {
        version = release(37) {
            minorApiLevel = 1
        }
    }

    defaultConfig {
        applicationId = "io.github.johnnwi.homelab"
        minSdk = 26
        targetSdk = 36
        versionCode = 89
        versionName = "1.7.5-beta.7"
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
        
        vectorDrawables {
            useSupportLibrary = true
        }
    }

    lint {
        baseline = file("lint-baseline.xml")
    }

    buildTypes {
        release {
            isMinifyEnabled = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    buildFeatures {
        compose = true
        buildConfig = true
    }
}

// Kotlin 2.5.0 emette metadata 2.5.0; il compilatore Hilt 2.61 porta
// kotlin-metadata-jvm fermo al supporto 2.4.0 e hiltJavaCompile fallisce.
// Forziamo la libreria metadata alla stessa versione del compilatore Kotlin.
configurations.configureEach {
    resolutionStrategy {
        force("org.jetbrains.kotlin:kotlin-metadata-jvm:2.5.0")
    }
}

dependencies {
    // Compose BOM
    val composeBom = platform("androidx.compose:compose-bom:2026.12.00")
    implementation(composeBom)
    androidTestImplementation(composeBom)

    // Compose Core
    implementation("androidx.compose.ui:ui")
    implementation("androidx.compose.ui:ui-graphics")
    implementation("androidx.compose.ui:ui-tooling-preview")
    implementation("androidx.compose.foundation:foundation")
    implementation("androidx.compose.runtime:runtime-saveable")
    implementation("androidx.activity:activity-compose:1.13.1")

    // Material 3 Expressive
    implementation("androidx.compose.material3:material3")
    implementation("androidx.compose.material:material-icons-extended")

    // Navigation
    implementation("androidx.navigation:navigation-compose:2.10.2")

    // Splash, Biometric, Lifecycle, AppCompat
    implementation("androidx.appcompat:appcompat:1.8.0")
    implementation("androidx.core:core-splashscreen:1.2.0")
    implementation("androidx.biometric:biometric:1.4.0")
    implementation("androidx.fragment:fragment-ktx:1.9.2")
    implementation("androidx.lifecycle:lifecycle-viewmodel-compose:2.11.1")
    implementation("androidx.lifecycle:lifecycle-runtime-compose:2.11.1")
    implementation("androidx.core:core-ktx:1.20.0")

    // Hilt / DI
    implementation("com.google.dagger:hilt-android:2.61")
    ksp("com.google.dagger:hilt-android-compiler:2.61")
    implementation("androidx.hilt:hilt-navigation-compose:1.4.0")

    // Networking (Retrofit, OkHttp, Kotlinx Serialization)
    implementation("com.squareup.retrofit2:retrofit:2.11.0")
    implementation("com.squareup.okhttp3:okhttp:4.12.0")
    implementation("org.jetbrains.kotlinx:kotlinx-serialization-json:1.13.0")
    implementation("com.squareup.retrofit2:converter-kotlinx-serialization:2.11.0")

    // Room
    implementation("androidx.room:room-runtime:2.8.5")
    implementation("androidx.room:room-ktx:2.8.5")
    ksp("androidx.room:room-compiler:2.8.5")

    // DataStore (Preferences)
    implementation("androidx.datastore:datastore-preferences:1.3.0")

    // Coil (Images)
    implementation("io.coil-kt.coil3:coil-compose:3.7.0")
    implementation("io.coil-kt.coil3:coil-network-okhttp:3.7.0")

    // Markdown Parser
    implementation("com.github.jeziellago:compose-markdown:0.7.3")

    // Testing
    testImplementation("org.json:json:20250517")
    testImplementation("junit:junit:4.13.2")
    testImplementation("io.mockk:mockk:1.14.13")
    testImplementation("org.jetbrains.kotlinx:kotlinx-coroutines-test:1.11.0")
    androidTestImplementation("androidx.test.ext:junit:1.3.0")
    androidTestImplementation("androidx.test.espresso:espresso-core:3.7.0")
    androidTestImplementation("androidx.compose.ui:ui-test-junit4")

    // Debug Tools
    debugImplementation("androidx.compose.ui:ui-tooling")
    debugImplementation("androidx.compose.ui:ui-test-manifest")
}

// Copertura dei test unitari (JaCoCo): solo informativa. Il report XML
// viene pubblicato come artefatto dal portale di promozione
// (promotion-gate.yml); nessuna soglia, nessun servizio esterno.
tasks.register<org.gradle.testing.jacoco.tasks.JacocoReport>("jacocoTestReport") {
    dependsOn("testDebugUnitTest")
    reports {
        xml.required.set(true)
        html.required.set(false)
    }
    val buildDirFile = layout.buildDirectory.get().asFile
    sourceDirectories.setFrom(files("src/main/java"))
    // AGP con Kotlin integrato: le classi debug stanno negli intermediates
    // (built_in_kotlinc + javac), NON piu in tmp/kotlin-classes (vuota).
    // Col vecchio percorso il report JaCoCo usciva vuoto (solo sessioninfo)
    // e Codecov lo rifiutava in elaborazione (stato error, 0 file).
    classDirectories.setFrom(files(
        File(buildDirFile, "intermediates/built_in_kotlinc/debug/compileDebugKotlin/classes"),
        File(buildDirFile, "intermediates/javac/debug/compileDebugJavaWithJavac/classes"),
        File(buildDirFile, "tmp/kotlin-classes/debug")
    ))
    executionData.setFrom(fileTree(buildDirFile) { include("**/testDebugUnitTest.exec") })
}

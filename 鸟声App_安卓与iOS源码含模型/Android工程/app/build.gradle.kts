plugins { id("com.android.application") }

android {
    namespace = "icu.webird.soundscape"
    compileSdk = 36

    defaultConfig {
        applicationId = "icu.webird.soundscape"
        minSdk = 26
        targetSdk = 36
        testInstrumentationRunner = "icu.webird.soundscape.ParityInstrumentation"
        versionCode = 5
        versionName = "1.1.3-dark-spectrogram"
    }

    buildFeatures { buildConfig = true }
    androidResources { noCompress += "onnx" }
    packaging { resources.excludes += setOf("META-INF/LICENSE*", "META-INF/NOTICE*") }
}

dependencies {
    implementation("androidx.core:core:1.17.0")
    implementation("com.microsoft.onnxruntime:onnxruntime-android:1.29.0")
}

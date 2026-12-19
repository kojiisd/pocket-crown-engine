plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "io.github.pocketcrown"
    // audioplayers_android / path_provider_android が SDK 36 でのコンパイルを要求する。
    // compileSdk は後方互換なので上げてよい（targetSdk とは別物）。
    compileSdk = 36
    // ndkVersion は指定しない。このプロジェクトはネイティブコードを持たず、
    // NDK を要求する依存 jni（path_provider_android 2.3.0+ 経由）は
    // pubspec.yaml で除外しているため、NDK 自体が不要。
    // ここで特定バージョンを固定すると、その NDK を持たない環境のビルドを妨げる。

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        ndk { abiFilters += setOf("arm64-v8a") }
        // io.github.<GitHubユーザー名>.<リポジトリ名> という一般的な慣例に合わせている。
        // フォークして自分のアプリとして配布する場合は、自分のIDに変更すること。
        applicationId = "io.github.kojiisd.pocketcrown"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = 34
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

import java.io.File
import java.util.Properties
import org.gradle.api.GradleException

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.isFile) {
    keystorePropertiesFile.inputStream().use { keystoreProperties.load(it) }
}

fun resolveSigningValue(envName: String, propertyName: String): String? {
    return System.getenv(envName)?.trim()?.takeIf { it.isNotEmpty() }
        ?: keystoreProperties.getProperty(propertyName)?.trim()?.takeIf { it.isNotEmpty() }
}

fun resolveKeystoreFile(path: String): File {
    val direct = File(path)
    if (direct.isAbsolute) {
        return direct
    }
    val underAndroid = rootProject.file(path)
    if (underAndroid.isFile) {
        return underAndroid
    }
    val underRepoRoot = rootProject.projectDir.parentFile?.resolve(path)
    if (underRepoRoot != null && underRepoRoot.isFile) {
        return underRepoRoot
    }
    return underAndroid
}

val releaseStoreFilePath = resolveSigningValue("ANDROID_KEYSTORE_PATH", "storeFile")
val releaseStorePassword = resolveSigningValue("ANDROID_KEYSTORE_PASSWORD", "storePassword")
val releaseKeyAlias = resolveSigningValue("ANDROID_KEY_ALIAS", "keyAlias")
val releaseKeyPassword = resolveSigningValue("ANDROID_KEY_PASSWORD", "keyPassword")

val hasReleaseSigning =
    releaseStoreFilePath != null &&
        releaseStorePassword != null &&
        releaseKeyAlias != null &&
        releaseKeyPassword != null

val requireReleaseSigning =
    (System.getenv("ANDROID_REQUIRE_RELEASE_SIGNING")?.equals("true", ignoreCase = true) == true) ||
        (project.findProperty("requireReleaseSigning")?.toString()?.toBoolean() == true)

if (requireReleaseSigning && !hasReleaseSigning) {
    throw GradleException(
        "Android release signing is required (ANDROID_REQUIRE_RELEASE_SIGNING=true or " +
            "-PrequireReleaseSigning=true), but signing credentials are missing. Provide " +
            "ANDROID_KEYSTORE_PATH, ANDROID_KEYSTORE_PASSWORD, ANDROID_KEY_ALIAS, " +
            "ANDROID_KEY_PASSWORD or android/key.properties."
    )
}

android {
    namespace = "io.github.usersigma.nowhitewriter"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "io.github.usersigma.nowhitewriter"
        minSdk = 26
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hasReleaseSigning) {
            create("release") {
                val resolvedStoreFile = resolveKeystoreFile(requireNotNull(releaseStoreFilePath))
                if (requireReleaseSigning && !resolvedStoreFile.isFile) {
                    throw GradleException(
                        "Android release keystore file does not exist: ${resolvedStoreFile.absolutePath}"
                    )
                }
                storeFile = resolvedStoreFile
                storePassword = releaseStorePassword
                keyAlias = releaseKeyAlias
                keyPassword = releaseKeyPassword
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (hasReleaseSigning) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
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

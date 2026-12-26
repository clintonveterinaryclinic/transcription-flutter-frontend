import com.android.build.api.dsl.ApplicationExtension
import com.android.build.api.variant.LibraryAndroidComponentsExtension

allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}

// This package asks for versions that are too old for the other ones, so it gets those of
// the app. Remove this when a newer version of it builds without it.
subprojects {
    if (name == "mp_audio_stream") {
        plugins.withId("com.android.library") {
            extensions.configure<LibraryAndroidComponentsExtension> {
                finalizeDsl { library ->
                    val app = project(":app").extensions.getByType<ApplicationExtension>()
                    library.compileSdk = app.compileSdk
                    library.compileSdkMinor = app.compileSdkMinor
                    library.ndkVersion = app.ndkVersion
                    library.defaultConfig.minSdk = app.defaultConfig.minSdk
                }
            }
        }
    }
}

subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}

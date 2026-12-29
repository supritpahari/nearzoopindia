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
subprojects {
    project.evaluationDependsOn(":app")
}

// Pin every subproject (incl. Flutter plugins like :jni, which read
// flutter.ndkVersion = 28.2...) to the NDK already installed on this
// machine, avoiding a fresh ~700MB NDK download. Applied AFTER evaluate
// so the plugin's own ndkVersion assignment is overridden.
subprojects {
    if (state.executed) {
        extensions.configure<com.android.build.gradle.BaseExtension>("android") {
            ndkVersion = "27.1.12297006"
        }
    } else {
        afterEvaluate {
            extensions.configure<com.android.build.gradle.BaseExtension>("android") {
                ndkVersion = "27.1.12297006"
            }
        }
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}

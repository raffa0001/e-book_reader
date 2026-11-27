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

// Third-party plugins (onnxruntime 1.4.1) hardcode an old compileSdk (33) in
// their own android/build.gradle, while the AARs they depend on now require
// >= 34. Fixed by vendoring the plugin (third_party/onnxruntime) with
// compileSdk 36 and overriding the dependency below — see pubspec.yaml.

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}

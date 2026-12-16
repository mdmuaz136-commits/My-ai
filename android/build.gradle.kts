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

// এই Flutter/AGP সংযোগে lint-এর JavaDoc parser webview_flutter_android-এর
// জেনারেটেড Pigeon ফাইল পার্স করতে গিয়ে ক্র্যাশ করে (NoSuchMethodError:
// JavaDocParser.parseDataItem)। এটা আমাদের কোডের বাগ নয় — release বিল্ডে
// ওই মডিউলের lintVital বন্ধ রাখা হলো।
subprojects {
    if (project.name == "webview_flutter_android") {
        project.tasks.configureEach {
            if (name.startsWith("lintVital")) enabled = false
        }
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}

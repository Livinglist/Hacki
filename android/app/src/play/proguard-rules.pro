# ML Kit discovers these registrars by manifest name and constructs them via
# reflection. In strict R8 mode the SDK's class-only rule drops the constructor.
-keep class com.google.mlkit.** implements com.google.firebase.components.ComponentRegistrar {
    public <init>();
}

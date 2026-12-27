/// The registration list. Add one line here to decorate a new kind of surface.
enum BuiltInSurfaces {
    /// Creates fresh providers, in the order of the settings sidebar.
    @MainActor
    static func makeProviders() -> [any SurfaceProvider] {
        [MenuBarSurfaceProvider(), DockSurfaceProvider(), WindowSurfaceProvider()]
    }
}

import UniformTypeIdentifiers

enum ProjectPackageUTTypes {
    static let projectIdentifier = "city.skyz.notiondiy.project"
    static let projectExtension = "notdiy"

    /// Exported package type declared in `Support/AppBundle/Info.plist`.
    static let project = UTType(exportedAs: projectIdentifier)
}

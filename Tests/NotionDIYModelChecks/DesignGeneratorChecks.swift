import Foundation
import NotionDIYCore

private let generatorPageID = fixedUUID("00000000-0000-0000-0000-00000000e401")

func runDesignGeneratorChecks() throws {
    try checkDesignSwiftUIGeneratorSample()
    try checkDesignReactGeneratorSample()
}

func checkDesignSwiftUIGeneratorSample() throws {
    let document = DesignDocument.sample(pageID: generatorPageID, name: "Generator Sample")
    let source = DesignSwiftUIGenerator.generate(document: document, device: .phone)

    try check(source.contains("import SwiftUI"), "SwiftUI output should import SwiftUI")
    try check(source.contains("struct GeneratorSampleView: View"), "SwiftUI output should name the view")
    try check(source.contains("Text("), "SwiftUI output should contain Text")
    try check(source.contains("View"), "SwiftUI output should contain View")
    try check(source.contains("Generator Sample"), "SwiftUI output should contain title text")
    try check(source.contains("Continue"), "SwiftUI output should contain button label")
    try check(source.contains(".opacity(") || source.contains(".stroke("), "SwiftUI output should include opacity or stroke from sample")
}

func checkDesignReactGeneratorSample() throws {
    let document = DesignDocument.sample(pageID: generatorPageID, name: "Generator Sample")
    let source = DesignReactGenerator.generate(document: document, device: .phone)

    try check(source.contains("import React"), "React output should import React")
    try check(source.contains("export function GeneratorSample"), "React output should export component")
    try check(source.contains("<div"), "React output should contain div")
    try check(source.contains("Generator Sample"), "React output should contain title text")
    try check(source.contains("Continue"), "React output should contain button label")
    try check(source.contains("opacity:") || source.contains("borderColor:"), "React output should include opacity or stroke from sample")
}

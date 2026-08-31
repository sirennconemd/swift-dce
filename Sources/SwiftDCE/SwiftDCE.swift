import ArgumentParser
import Foundation

@main
struct SwiftDCECommand: ParsableCommand {
  static let configuration = CommandConfiguration(
    commandName: "swift-dce",
    abstract: "Conservative dead-code reporting for SwiftPM projects.",
    subcommands: [Scan.self]
  )
}

struct Scan: ParsableCommand {
  static let configuration = CommandConfiguration(abstract: "Scan a Swift package.")

  @OptionGroup var options: ScanOptions

  func run() throws {
    let findings = try Scanner().scan(options: options)
    let output = try Reporter().render(findings, json: options.json)
    if !output.isEmpty { print(output) }
    if options.strict && !findings.isEmpty { throw ExitCode(1) }
  }
}

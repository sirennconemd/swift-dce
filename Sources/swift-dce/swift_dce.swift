import Foundation

@main
struct SwiftDCE {
    static func main() {
        do {
            if CommandLine.arguments.dropFirst().first.map({ ["--help", "-h"].contains($0) }) == true {
                print(ScanOptions.usage)
                return
            }
            let options = try ScanOptions.parse(Array(CommandLine.arguments.dropFirst()))
            let findings = try Scanner().scan(options: options)
            let output = try Reporter().render(findings, json: options.json)
            if !output.isEmpty { print(output) }
            if options.strict && !findings.isEmpty { exit(1) }
        } catch let error as ScanError {
            fputs("\(error)\n", stderr)
            exit(2)
        } catch {
            fputs("swift-dce: \(error)\n", stderr)
            exit(2)
        }
    }
}

import Foundation

if CommandLine.arguments.contains("--dump") {
    print(Report.text(PortReader.read()))
    exit(0)
}

if let i = CommandLine.arguments.firstIndex(of: "--render-icon"), i + 1 < CommandLine.arguments.count {
    MainActor.assumeIsolated { IconRenderer.render(to: CommandLine.arguments[i + 1]) }
    exit(0)
}

MainActor.assumeIsolated { CableSpecApp.main() }

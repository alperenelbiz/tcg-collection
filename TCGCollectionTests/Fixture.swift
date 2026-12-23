import Foundation

private final class FixtureBundleToken {}

/// The `Fixtures` folder in the test bundle.
func fixturesDirectory() -> URL {
    let bundle = Bundle(for: FixtureBundleToken.self)
    return (bundle.resourceURL ?? bundle.bundleURL).appendingPathComponent("Fixtures", isDirectory: true)
}

/// The URL of `Fixtures/<name>` in the test bundle.
func fixtureURL(_ name: String) -> URL {
    fixturesDirectory().appendingPathComponent(name)
}

func fixture(_ name: String) throws -> Data {
    try Data(contentsOf: fixtureURL(name))
}

/// Puts the fixture `name` at `file` while an app model runs, dated now, as a download is. A copy keeps the fixture's old
/// date: the launch's clean-up (`ArchiveGate.cleanUp`), which lists the archives and then the folder, takes an archive that
/// comes in between for one cut short in an earlier run, and removes it ("Prices: no archive of …").
func serveFixture(_ name: String, to file: URL) throws {
    try fixture(name).write(to: file, options: .atomic)
}

import XCTest

final class DockLayoutTests: XCTestCase {
    private let halves = DockLayout.halfIDs.map(app)

    private static func app(_ id: String) -> [String: Any] {
        ["tile-type": "file-tile", "tile-data": ["bundle-identifier": id]]
    }

    private func layout(_ names: String) -> DockLayout {
        DockLayout(apps: names.split(separator: " ").map { name in
            switch name {
            case "1": halves[0]
            case "2": halves[1]
            case "-": ["tile-type": "small-spacer-tile"]
            case "_": ["tile-type": "spacer-tile"]
            default: Self.app(String(name))
            }
        })
    }

    private func names(_ layout: DockLayout) -> String {
        layout.apps.map { app in
            let id = (app["tile-data"] as? [String: Any])?["bundle-identifier"] as? String
            return switch id {
            case DockLayout.halfIDs[0]: "1"
            case DockLayout.halfIDs[1]: "2"
            case let id?: id
            case nil: app["tile-type"] as? String == "spacer-tile" ? "_" : "-"
            }
        }.joined(separator: " ")
    }

    func testAddingKeepsEveryOtherIcon() {
        for (before, after) in [("a b c", "a b c 1 2"), ("", "1 2"), ("a - _ - b", "a 1 2 b"), ("a _ b -", "a _ b - 1 2"), ("a 1 2 b", "a 1 2 b"), ("a 2", "a 1 2")] {
            var layout = layout(before)
            layout.insert(halves)
            XCTAssertEqual(names(layout), after, before)
        }
    }

    func testTheOtherHalfFollowsTheOneThatMoved() {
        for (before, start, after) in [
            ("1 a b 2 c", 2, "1 2 a b c"), ("a b 2 c 1", 2, "a b c 1 2"),
            ("2 a b 1 c", 2, "1 2 a b c"), ("a b 1 c 2", 2, "a b c 1 2"),
            ("a b 2 1 c", 2, "a b 1 2 c"),
        ] {
            var layout = layout(before)
            layout.join(movedFrom: start)
            XCTAssertEqual(names(layout), after, before)
            XCTAssertEqual(layout.start, after.split(separator: " ").firstIndex(of: "1"))
        }
    }

    func testRemovingOneHalfRemovesBoth() {
        for before in ["a 1 b", "a b 2"] {
            var layout = layout(before)
            layout.join(movedFrom: 1)
            XCTAssertEqual(names(layout), "a b")
        }
    }
}

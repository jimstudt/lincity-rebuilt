import XCTest

nonisolated final class PadInterfaceTests: XCTestCase {
    @MainActor private func launchCity(in orientation: UIDeviceOrientation = .landscapeRight) -> XCUIApplication {
        XCUIDevice.shared.orientation = orientation
        let app = XCUIApplication()
        app.launchEnvironment["LinCityTestSession"] = UUID().uuidString
        app.launch()
        return app
    }

    @MainActor func testRotation() {
        continueAfterFailure = false
        let app = launchCity()
        defer { XCUIDevice.shared.orientation = .landscapeRight }
        let menu = app.buttons["City menu"]
        XCTAssertTrue(menu.waitForExistence(timeout: 12))
        let map = app.otherElements["cityMap"]
        for (orientation, portrait) in [
            (UIDeviceOrientation.portrait, true), (.landscapeLeft, false),
            (.portraitUpsideDown, true), (.landscapeRight, false),
        ] {
            XCUIDevice.shared.orientation = orientation
            XCTAssertTrue(menu.isHittable)
            XCTAssertTrue(app.buttons["tools.Inspect"].isHittable)
            XCTAssertTrue(app.buttons["panel.Reports"].isHittable)
            XCTAssertEqual(map.frame.height > map.frame.width, portrait, "\(orientation)")
            if orientation == .portrait {
                let capture = XCTAttachment(screenshot: app.screenshot())
                capture.name = "Portrait village"
                capture.lifetime = .keepAlways
                add(capture)
            }
        }
    }

    @MainActor func testFirstRunGuidedTour() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .landscapeRight
        defer { XCUIDevice.shared.orientation = .landscapeRight }
        let app = XCUIApplication()
        app.launchEnvironment["LinCityTestSession"] = UUID().uuidString
        app.launchEnvironment["LinCityTestGuidedTour"] = "1"
        app.launch()

        let next = app.buttons["tutorial-next"]
        for start in ["Tap a category", "Tap Inspect", "Tap Bulldoze",
                      "Layers color the map", "Choose a speed", "Tap the question mark"] {
            let tip = app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch
            XCTAssertTrue(tip.waitForExistence(timeout: 5), start)
            let capture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            capture.name = start
            capture.lifetime = .keepAlways
            add(capture)
            if start == "Tap Bulldoze" { XCUIDevice.shared.orientation = .portrait }
            if start != "Tap the question mark" { next.tap() }
        }
        app.buttons["tutorial-close"].tap()
        XCTAssertTrue(app.buttons["Resume"].waitForExistence(timeout: 5))

        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons["tools.Inspect"].waitForExistence(timeout: 10))
        XCTAssertFalse(next.exists)
        XCTAssertTrue(app.buttons["Resume"].exists)

        #if DEBUG
        app.buttons["City menu"].tap()
        app.buttons["Reset Guided Tour (Testing)"].tap()
        XCTAssertFalse(next.exists)
        app.terminate()
        app.launch()
        XCTAssertTrue(next.waitForExistence(timeout: 8))
        #endif
    }

    @MainActor func testHousingOccupancyLayer() {
        continueAfterFailure = false
        let app = launchCity()
        let layers = app.buttons["panel.Layers"]
        XCTAssertTrue(layers.waitForExistence(timeout: 12))
        layers.tap()
        let position = app.buttons["Housing Occupancy"].frame
        let target = app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: position.midX, dy: position.midY))
        app.buttons["Terrain"].tap()
        layers.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .press(forDuration: 0.55, thenDragTo: target)
        XCTAssertTrue(app.staticTexts.containing(
            NSPredicate(format: "label CONTAINS %@", "Red: overcrowded")).firstMatch.exists)
        let legend = app.descendants(matching: .any)["layer.legend"]
        XCTAssertGreaterThan(legend.frame.width, 510)
        let housingHeight = legend.frame.height
        defer { XCUIDevice.shared.orientation = .landscapeRight }
        XCUIDevice.shared.orientation = .portrait
        XCTAssertTrue(app.buttons["Close legend"].isHittable)
        XCTAssertLessThan(legend.frame.width, app.frame.width)
        XCTAssertGreaterThan(legend.frame.width, app.frame.width * 0.65)
        XCUIDevice.shared.orientation = .landscapeRight
        app.buttons["Close legend"].tap()
        XCTAssertFalse(app.buttons["Close legend"].exists)
        layers.tap()
        app.buttons["layer.open.Power"].tap()
        XCTAssertTrue(app.buttons["Close legend"].exists)
        XCTAssertLessThan(legend.frame.height, housingHeight)
        layers.tap()
        app.buttons["Terrain"].tap()
        XCTAssertFalse(app.buttons["Close legend"].exists)
        let capture = XCTAttachment(screenshot: app.screenshot())
        capture.name = "Housing occupancy on iPad"
        capture.lifetime = .keepAlways
        add(capture)
    }

    @MainActor func testSlidePickersCancelAtScreenEdge() {
        continueAfterFailure = false
        let app = launchCity()
        let layers = app.buttons["panel.Layers"]
        XCTAssertTrue(layers.waitForExistence(timeout: 10))
        let menu = app.buttons["panel.Dashboard"]
        let speed = app.buttons["playback.speed"]
        for (trigger, row) in [(layers, "layer.open.Pollution"), (menu, "dashboard.open.People"),
                               (speed, "speed.open.slow")] {
            trigger.tap()
            XCTAssertTrue(app.buttons[row].waitForExistence(timeout: 3))
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.15)).tap()
            let start = trigger.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            let edge = app.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 0))
                .withOffset(CGVector(dx: -2, dy: trigger.frame.midY))
            start.press(forDuration: 0.3, thenDragTo: edge)
            XCTAssertFalse(app.buttons[row].exists)
        }
        XCTAssertEqual(layers.value as? String, "Terrain")
        XCTAssertEqual(speed.value as? String, "3×")
        XCTAssertTrue(app.buttons["Resume"].exists)
        XCTAssertFalse(app.buttons["Close People"].exists)
    }

    @MainActor func testCoalSurveyCancellation() {
        continueAfterFailure = false
        let app = launchCity()
        let layers = app.buttons["panel.Layers"]
        XCTAssertTrue(layers.waitForExistence(timeout: 12))
        let balance = app.staticTexts["-100"].exists ? -100 : 0
        let heading = app.staticTexts["Survey coal deposits?"]

        layers.tap()
        let coal = app.buttons["layer.open.Coal"]
        XCTAssertTrue(coal.exists)
        XCTAssertFalse(coal.isEnabled)
        app.buttons["Terrain"].tap()

        let menu = app.buttons["City menu"]
        for confirm in [false, true] {
            menu.tap()
            app.buttons["Survey Coal"].tap()
            XCTAssertTrue(heading.waitForExistence(timeout: 4))
            app.buttons[confirm ? "Survey" : "gameSheet.dismiss"].tap()
            XCTAssertTrue(heading.waitForNonExistence(timeout: 4))
            let expected = (balance - (confirm ? 1_000_000 : 0)).formatted()
            XCTAssertTrue(app.staticTexts[expected].exists)
        }
        layers.tap()
        XCTAssertTrue(coal.isEnabled)
        app.buttons["Terrain"].tap()
        menu.tap()
        XCTAssertFalse(app.buttons["Survey Coal"].isEnabled)
    }

    @MainActor func testTransitCapacityResourcePicker() {
        continueAfterFailure = false
        let app = launchCity()
        let layers = app.buttons["panel.Layers"]
        XCTAssertTrue(layers.waitForExistence(timeout: 12))
        layers.tap()
        let capacity = app.buttons["Transit Capacity"]
        if !capacity.isHittable { app.scrollViews.firstMatch.swipeUp() }
        capacity.tap()
        let resource = app.buttons["transitCapacity.resource"]
        XCTAssertTrue(resource.waitForExistence(timeout: 3))
        resource.tap()
        app.buttons["Waste"].tap()
        XCTAssertEqual(resource.value as? String, "Waste")
        app.buttons["Close legend"].tap()
    }

    #if DEBUG
    @MainActor func testTestingCredits() {
        continueAfterFailure = false
        let app = launchCity()
        let menu = app.buttons["City menu"]
        XCTAssertTrue(menu.waitForExistence(timeout: 12))
        let initial = app.staticTexts["-100"].exists ? -100 : 0
        menu.tap()
        app.buttons["Add 1,000,000 Credits (Testing)"].tap()
        XCTAssertTrue(app.staticTexts[(initial + 1_000_000).formatted()].waitForExistence(timeout: 3))
    }

    @MainActor func testUnlockNextTestingTechnology() {
        continueAfterFailure = false
        let app = launchCity()
        let menu = app.buttons["City menu"]
        let community = app.buttons["tools.Community"]
        XCTAssertTrue(menu.waitForExistence(timeout: 12))
        community.tap()
        XCTAssertFalse(app.buttons["build.school"].exists)
        community.tap()
        menu.tap()
        app.buttons["Unlock Next Tech Level (Testing)"].tap()
        let ok = app.buttons["cityNews.ok"]
        XCTAssertTrue(ok.waitForExistence(timeout: 4))
        ok.tap()
        community.tap()
        XCTAssertTrue(app.buttons["build.school"].isEnabled)
    }
    #endif

    @MainActor func testDragBulldoze() {
        continueAfterFailure = false
        let app = launchCity()
        let map = app.otherElements["cityMap"]
        XCTAssertTrue(map.waitForExistence(timeout: 12))
        app.buttons["tools.Bulldoze"].tap()
        let center = map.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        // The northwest corner starts on a track; the southeast ends on a commune.
        let start = center.withOffset(CGVector(dx: -60, dy: -30))
        let end = center.withOffset(CGVector(dx: -30, dy: 0))
        let heading = app.staticTexts["Bulldoze 3 sites?"]
        for confirm in [false, true] {
            start.press(forDuration: 0.12, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.3)
            XCTAssertTrue(heading.waitForExistence(timeout: 4))
            XCTAssertTrue(app.staticTexts["Bulldozing costs 30 credits."].exists)
            app.buttons[confirm ? "demolition.confirm" : "gameSheet.dismiss"].tap()
            XCTAssertTrue(heading.waitForNonExistence(timeout: 4))
        }
        XCTAssertTrue(app.staticTexts["-30"].waitForExistence(timeout: 4))
        end.tap()
        XCTAssertTrue(app.staticTexts["Removal · 1,000"].waitForExistence(timeout: 4))
    }

    @MainActor func testHardwareKeyboardControls() {
        continueAfterFailure = false
        let app = launchCity()
        let map = app.otherElements["cityMap"]
        XCTAssertTrue(map.waitForExistence(timeout: 12))
        let layers = app.buttons["panel.Layers"]
        let legend = app.descendants(matching: .any)["layer.legend"]
        let resume = app.buttons["Resume"]

        app.typeKey("h", modifierFlags: [])
        XCTAssertEqual(layers.value as? String, "Housing Occupancy")
        XCTAssertTrue(legend.exists)
        app.typeKey(".", modifierFlags: [])
        XCTAssertEqual(layers.value as? String, "Terrain")
        XCTAssertFalse(legend.exists)
        XCTAssertTrue(resume.exists)

        app.typeKey("b", modifierFlags: [])
        XCTAssertTrue(app.buttons["tools.Bulldoze"].isSelected)
        app.typeKey("i", modifierFlags: [])
        XCTAssertTrue(app.buttons["tools.Inspect"].isSelected)
        app.typeKey(XCUIKeyboardKey.space.rawValue, modifierFlags: [])
        XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 4))
        app.typeKey(XCUIKeyboardKey.space.rawValue, modifierFlags: [])
        XCTAssertTrue(resume.waitForExistence(timeout: 4))

        let before = map.value as? String
        app.typeKey(XCUIKeyboardKey.rightArrow.rawValue, modifierFlags: [])
        XCTAssertNotEqual(map.value as? String, before)
        app.typeKey("0", modifierFlags: [])
        XCTAssertNotEqual(map.value as? String, before)
        XCTAssertFalse((map.value as? String ?? "").hasSuffix("zoom 100%"))

        app.buttons["toolbar.help"].tap()
        let title = app.staticTexts["atlas.page.title"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        let keyboard = app.buttons["help.link.keyboard"]
        for _ in 0..<5 {
            if keyboard.isHittable { break }
            app.scrollViews["help.article"].swipeUp()
        }
        XCTAssertTrue(keyboard.isHittable)
        keyboard.tap()
        XCTAssertEqual(title.label, "Keyboard shortcuts")
        app.buttons["Close Help"].tap()
        XCTAssertTrue(title.waitForNonExistence(timeout: 5))

        app.typeKey("h", modifierFlags: [])
        XCTAssertEqual(layers.value as? String, "Housing Occupancy")
    }

    @MainActor func testHelpNavigation() {
        continueAfterFailure = false
        let app = launchCity()
        let menu = app.buttons["City menu"]
        XCTAssertTrue(menu.waitForExistence(timeout: 12))
        app.buttons["toolbar.help"].tap()
        XCTAssertTrue(app.images["help.map.A starter village"].waitForExistence(timeout: 5))
        let title = app.staticTexts["atlas.page.title"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertEqual(title.label, "Welcome to LinCity Rebuilt")
        XCTAssertFalse(app.buttons["help.prev"].isEnabled)
        app.buttons["help.next"].tap()
        XCTAssertEqual(title.label, "Your first village")
        app.buttons["help.prev"].tap()
        // The village illustration puts the related links below the fold.
        let housing = app.buttons["help.link.residenceLL"]
        if !housing.exists || !housing.isHittable { app.scrollViews["help.article"].swipeUp() }
        XCTAssertTrue(housing.waitForExistence(timeout: 3))
        housing.tap()
        XCTAssertEqual(title.label, "Housing")
        app.buttons["help.back"].tap()
        XCTAssertEqual(title.label, "Welcome to LinCity Rebuilt")
        let article = app.scrollViews["help.article"]
        let licensing = app.buttons["help.link.licensing"]
        for _ in 0..<6 {
            if licensing.exists && licensing.isHittable { break }
            article.swipeUp()
        }
        XCTAssertTrue(licensing.isHittable)
        licensing.tap()
        XCTAssertEqual(title.label, "Licensing")
        XCTAssertTrue(app.descendants(matching: .any)["help.source.github"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["help.source.original"].exists)
        app.buttons["help.back"].tap()
        XCTAssertEqual(title.label, "Welcome to LinCity Rebuilt")
        for (destination, expectedTitle) in [
            ("aboutRebuild", "About the Rebuild"), ("credits", "Credits"), ("licensing", "Licensing")
        ] {
            let link = app.buttons["help.link." + destination]
            for _ in 0..<6 {
                if link.exists && link.isHittable { break }
                article.swipeUp()
            }
            XCTAssertTrue(link.isHittable)
            link.tap()
            XCTAssertEqual(title.label, expectedTitle)
            if destination == "aboutRebuild" {
                app.buttons["help.next"].tap()
                XCTAssertEqual(title.label, "Deviations from The Original")
                XCTAssertTrue(app.staticTexts["Map and controls"].exists)
                app.buttons["help.prev"].tap()
                XCTAssertEqual(title.label, expectedTitle)
            }
        }
        app.buttons["Close Help"].tap()
        XCTAssertTrue(title.waitForNonExistence(timeout: 3))
    }

    @MainActor func testBuildingAtlas() {
        continueAfterFailure = false
        let app = launchCity()
        let menu = app.buttons["City menu"]
        XCTAssertTrue(menu.waitForExistence(timeout: 12))
        let help = app.buttons["toolbar.help"]
        XCTAssertGreaterThan(help.frame.midX, menu.frame.midX)
        XCTAssertEqual(help.frame.midY, menu.frame.midY, accuracy: 2)
        help.tap()
        app.buttons["help.atlas"].tap()
        let title = app.staticTexts["atlas.page.title"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertEqual(title.label, "Housing")
        XCTAssertTrue(app.staticTexts["Operating notes"].exists)
        XCTAssertTrue(app.staticTexts["Housing types"].exists)

        app.buttons["atlas.entry.commune"].tap()
        XCTAssertEqual(title.label, "Commune")
        let capture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        capture.name = "Building Atlas on iPad"
        capture.lifetime = .keepAlways
        add(capture)
        let output = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", "Coal, ore, and steel", "Coal, ore, and steel")
        ).firstMatch
        XCTAssertTrue(output.exists)

        app.buttons["Close Help"].tap()
        XCTAssertTrue(title.waitForNonExistence(timeout: 3))
        XCTAssertTrue(menu.exists)
        menu.tap()
        XCTAssertFalse(app.buttons["Building Atlas"].exists)
        XCTAssertFalse(app.buttons["Simulation Speed"].exists)
        XCTAssertFalse(app.buttons.matching(NSPredicate(
            format: "label == %@ AND identifier != %@", "Help", "toolbar.help")).firstMatch.exists)
    }

    @MainActor func testLandscapeControls() throws {
        continueAfterFailure = false
        let app = launchCity()
        let reports = app.buttons["panel.Reports"]
        XCTAssertTrue(reports.waitForExistence(timeout: 12))
        XCTAssertGreaterThan(app.frame.width, app.frame.height)
        XCTAssertGreaterThanOrEqual(reports.frame.height, 44)
        let unhoused = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Unhoused residents")).firstMatch
        XCTAssertTrue(unhoused.exists)
        XCTAssertEqual(unhoused.value as? String, "100")
        let unfed = app.buttons["Unfed residents"]
        XCTAssertTrue(unfed.exists)
        XCTAssertFalse(unfed.isEnabled)
        XCTAssertEqual(unfed.value as? String, "0")
        let flame = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Fire warning")).firstMatch
        XCTAssertTrue(flame.exists)
        XCTAssertEqual(flame.value as? String, "Clear")
        let initial = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        initial.name = "Landscape village"
        initial.lifetime = .keepAlways
        add(initial)
        app.buttons["Unhoused residents"].tap()
        let currentPopulation = app.staticTexts["populationWarning.current"]
        XCTAssertTrue(currentPopulation.waitForExistence(timeout: 3))
        XCTAssertEqual(currentPopulation.label, "100 now")
        XCTAssertTrue(app.staticTexts["Monthly history starts at the first month close."].exists)
        let warningHistory = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        warningHistory.name = "Population warning popover"
        warningHistory.lifetime = .keepAlways
        add(warningHistory)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).tap()
        XCTAssertTrue(currentPopulation.waitForNonExistence(timeout: 3))

        reports.tap()
        let heading = app.staticTexts["City Report"]
        XCTAssertTrue(heading.waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["Current figures"].exists)
        XCTAssertFalse(app.buttons["Trend"].exists)
        let report = app.scrollViews["report.document"]
        XCTAssertTrue(report.exists)
        let sections = [
            app.staticTexts["Lifetime statistics"],
            app.staticTexts["Monthly trends"],
            app.descendants(matching: .any)["report.trend.waste"],
            app.staticTexts["Last completed year’s finances"],
            app.staticTexts["Sustainability"],
            app.staticTexts["Building census"],
        ]
        for section in sections {
            for _ in 0..<8 {
                if section.exists && section.isHittable { break }
                report.swipeUp()
            }
            XCTAssertTrue(section.isHittable)
        }
        let capture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        capture.name = "City Report on iPad"
        capture.lifetime = .keepAlways
        add(capture)
        app.buttons["Close City Report"].tap()
        XCTAssertTrue(heading.waitForNonExistence(timeout: 3))
        app.buttons["tools.Resources"].tap()
        XCTAssertTrue(app.buttons["build.farm"].waitForExistence(timeout: 3))
        let menu = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        menu.name = "Construction choices"
        menu.lifetime = .keepAlways
        add(menu)
        app.buttons["build.farm"].tap()
        XCTAssertTrue(app.buttons["tools.Resources"].isSelected)
        XCTAssertTrue(app.staticTexts["Drag to place Farm"].exists)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.53, dy: 0.51)).tap()
        XCTAssertTrue(app.staticTexts["Drag to place Farm"].exists)
        app.buttons["Cancel"].tap()
        app.buttons["tools.Housing"].tap()
        XCTAssertTrue(app.buttons["build.residenceLL"].exists)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.5)).tap()
        XCTAssertFalse(app.buttons["build.residenceLL"].exists)
        XCTAssertTrue(app.buttons["tools.Inspect"].exists)
        app.buttons["tools.Bulldoze"].tap()
        XCTAssertTrue(app.staticTexts["Tap a site to review demolition"].exists)
        app.buttons["tools.Inspect"].tap()
        XCTAssertTrue(app.buttons["tools.Inspect"].isSelected)
        app.buttons["panel.Layers"].tap()
        app.buttons["Pollution"].tap()
        app.buttons["Close legend"].tap()
        XCTAssertFalse(app.buttons["panel.Overview"].exists)
        app.buttons["City menu"].tap()
        XCTAssertTrue(app.buttons["Fit City"].exists)
        app.buttons["Fit City"].tap()
        let speed = app.buttons["playback.speed"]
        let resume = app.buttons["Resume"]
        XCTAssertTrue(speed.exists)
        XCTAssertEqual(speed.value as? String, "3×")
        XCTAssertGreaterThan(speed.frame.minY, reports.frame.maxY)
        XCTAssertGreaterThan(resume.frame.minY, speed.frame.maxY)
        XCTAssertEqual(speed.frame.midX, resume.frame.midX, accuracy: 1)
        speed.tap()
        let speedMenu = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        speedMenu.name = "Sidebar speed selector"
        speedMenu.lifetime = .keepAlways
        add(speedMenu)
        let slow = app.buttons["speed.open.slow"]
        XCTAssertTrue(app.buttons["speed.open.fast"].label.contains("60×"))
        let destination = app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: slow.frame.midX, dy: slow.frame.midY))
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.15)).tap()
        speed.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .press(forDuration: 0.1, thenDragTo: destination)
        XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 3))
        XCTAssertEqual(speed.value as? String, "1×")
        app.buttons["Pause"].tap()
        XCTAssertTrue(resume.waitForExistence(timeout: 3))
        resume.tap()
        XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 3))
        app.buttons["Pause"].tap()
    }
}

extension PadInterfaceTests {
    @MainActor func testCategoriesAndSlideSelection() {
        continueAfterFailure = false
        let app = launchCity()
        XCTAssertTrue(app.buttons["tools.Community"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["tools.Essentials"].exists)
        for (group, kind) in [
            ("Housing", "commune"), ("Resources", "farm"), ("Community", "market"),
            ("Industry", "pottery"), ("Transport", "track"),
        ] {
            let category = app.buttons["tools." + group]
            category.tap()
            let tile = app.buttons["build." + kind]
            XCTAssertTrue(tile.waitForExistence(timeout: 3))
            XCTAssertTrue((tile.value as? String)?.contains("×") == true)
            if kind == "market" {
                let frame = tile.frame
                category.tap()
                let target = app.coordinate(withNormalizedOffset: .zero)
                    .withOffset(CGVector(dx: frame.minX + 48, dy: frame.midY))
                category.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
                    .press(forDuration: 0.3, thenDragTo: target)
            } else {
                tile.tap()
            }
            XCTAssertTrue(category.isSelected)
            XCTAssertFalse(tile.exists)
        }

        let expectedTreasury = app.staticTexts["-100"].exists ? "-101" : "-1"
        let transport = app.buttons["tools.Transport"]
        let target = app.otherElements["cityMap"]
            .coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .withOffset(CGVector(dx: 15, dy: -25))
        transport.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(
            forDuration: 0.3, thenDragTo: target, withVelocity: .slow, thenHoldForDuration: 0.3)
        app.buttons.containing(NSPredicate(format: "label BEGINSWITH %@", "Build ·")).firstMatch.tap()
        XCTAssertTrue(app.staticTexts[expectedTreasury].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["tools.Inspect"].isSelected)
    }

    @MainActor func testBuildingDragCancelsAtScreenEdges() {
        continueAfterFailure = false
        let app = launchCity()
        let community = app.buttons["tools.Community"]
        XCTAssertTrue(community.waitForExistence(timeout: 12))
        let map = app.otherElements["cityMap"]
        let balance = app.staticTexts["-100"].exists ? "-100" : "0"

        // Drag from the palette into the map and all the way to the right edge.
        community.tap()
        let market = app.buttons["build.market"]
        let start = market.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let right = app.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 0.5))
            .withOffset(CGVector(dx: -2, dy: 0))
        start.press(forDuration: 0.15, thenDragTo: right)
        XCTAssertTrue(app.buttons["tools.Inspect"].isSelected)
        XCTAssertTrue(app.staticTexts[balance].exists)

        // In repeated placement mode the edge cancels the gesture and keeps the tool.
        community.tap()
        market.tap()
        let origin = map.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        for (edge, inset) in [
            (CGVector(dx: 0, dy: 0.5), CGVector(dx: 2, dy: 0)),
            (CGVector(dx: 0.5, dy: 0), CGVector(dx: 0, dy: 2)),
            (CGVector(dx: 0.5, dy: 1), CGVector(dx: 0, dy: -2)),
        ] {
            origin.press(forDuration: 0.15, thenDragTo: app.coordinate(withNormalizedOffset: edge).withOffset(inset))
            XCTAssertTrue(app.staticTexts[balance].exists)
            XCTAssertTrue(community.isSelected)
        }
    }

    @MainActor func testDragAndNavigate() throws {
        continueAfterFailure = false
        let app = launchCity()
        let map = app.otherElements["cityMap"]
        XCTAssertTrue(map.waitForExistence(timeout: 10))
        let center = map.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        app.buttons["tools.Community"].tap()
        let market = app.buttons["build.market"]
        // The village always leaves room for two markets between the homes.
        let first = center.withOffset(CGVector(dx: 15, dy: -17))
        let second = center.withOffset(CGVector(dx: 15, dy: -107))
        market.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(
            forDuration: 0.12, thenDragTo: first, withVelocity: .slow, thenHoldForDuration: 0.3)
        XCTAssertTrue(app.staticTexts["-100"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.buttons["tools.Inspect"].isSelected)
        XCTAssertFalse(market.exists)

        // Drop another sidebar market on the occupied footprint.
        app.buttons["tools.Community"].tap()
        market.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(
            forDuration: 0.12, thenDragTo: first, withVelocity: .slow, thenHoldForDuration: 0.3)
        XCTAssertTrue(app.staticTexts["-100"].exists)
        XCTAssertTrue(app.buttons["tools.Inspect"].isSelected)

        // Tapping the tool still allows repeated placement on the map.
        app.buttons["tools.Community"].tap()
        market.tap()
        second.tap()
        XCTAssertTrue(app.staticTexts["-100"].exists)
        first.press(forDuration: 0.1, thenDragTo: second, withVelocity: .slow, thenHoldForDuration: 0.3)
        XCTAssertTrue(app.staticTexts["-200"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.buttons["tools.Community"].isSelected)
        let original = try XCTUnwrap(map.value as? String)
        map.pinch(withScale: 0.5, velocity: -1)
        XCTAssertNotEqual(map.value as? String, original)
        center.withOffset(CGVector(dx: 100, dy: 0)).doubleTap()
        let reset = try XCTUnwrap(map.value as? String)
        XCTAssertTrue(reset.hasSuffix("100%"), reset)
        XCTAssertNotEqual(reset, original)
        XCTAssertTrue(app.staticTexts["-200"].exists)
    }
}

extension PadInterfaceTests {
    @MainActor func testPinchChangesScaleInBothDirections() throws {
        continueAfterFailure = false
        let app = launchCity()
        let map = app.otherElements["cityMap"]
        XCTAssertTrue(map.waitForExistence(timeout: 10))
        func zoom(_ name: String) throws -> Int {
            let value = try XCTUnwrap(map.value as? String)
            let percentage = try XCTUnwrap(value.split(separator: " ").last)
            let percent = try XCTUnwrap(Int(percentage.dropLast()))
            let capture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            capture.name = "\(name) at \(percent) percent"
            capture.lifetime = .keepAlways
            add(capture)
            return percent
        }
        let initial = try zoom("Village")
        XCTAssertEqual(initial, 100)
        map.pinch(withScale: 0.5, velocity: -1)
        let smaller = try zoom("Pinch inward")
        XCTAssertLessThan(smaller, initial - 10)
        map.pinch(withScale: 2, velocity: 1)
        let larger = try zoom("Pinch outward")
        XCTAssertGreaterThan(larger, smaller + 10)
    }
}

extension PadInterfaceTests {
    @MainActor func testPanWithTouchAndTrackpad() throws {
        continueAfterFailure = false
        let app = launchCity()
        let map = app.otherElements["cityMap"]
        XCTAssertTrue(map.waitForExistence(timeout: 10))
        let center = map.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let start = try XCTUnwrap(map.value as? String)
        center.press(forDuration: 0.1, thenDragTo: center.withOffset(CGVector(dx: 120, dy: 0)))
        let dragged = try XCTUnwrap(map.value as? String)
        XCTAssertNotEqual(dragged, start)
        XCTAssertTrue(dragged.hasSuffix("100%"))
        app.buttons["tools.Community"].tap()
        app.buttons["build.market"].tap()
        center.scroll(byDeltaX: 0, deltaY: 150)
        let scrolled = try XCTUnwrap(map.value as? String)
        XCTAssertNotEqual(scrolled, dragged)
        XCTAssertTrue(scrolled.hasSuffix("100%"))
        XCTAssertTrue(app.staticTexts["Drag to place Market"].exists)
        XCTAssertTrue(app.staticTexts["0"].exists)
    }
}

extension PadInterfaceTests {
    @MainActor func testResumeAfterBackgroundAndRelaunch() throws {
        continueAfterFailure = false
        let app = launchCity()
        let map = app.otherElements["cityMap"]
        XCTAssertTrue(map.waitForExistence(timeout: 12))
        let initial = try XCTUnwrap(map.value as? String)
        map.pinch(withScale: 1.6, velocity: 1)
        let zoomed = try XCTUnwrap(map.value as? String)
        XCTAssertNotEqual(initial, zoomed)
        app.buttons["tools.Community"].tap()
        app.buttons["build.market"].tap()
        XCTAssertTrue(app.staticTexts["Drag to place Market"].exists)
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 8))
        app.terminate()
        app.launch()
        XCTAssertTrue(map.waitForExistence(timeout: 12))
        XCTAssertEqual(map.value as? String, zoomed)
        XCTAssertTrue(app.buttons["tools.Community"].isSelected)
        XCTAssertTrue(app.staticTexts["Drag to place Market"].exists)
        XCTAssertTrue(app.buttons["Resume"].exists)
    }
}

extension PadInterfaceTests {
    @MainActor func testEarlierVersionsDisclosureAndDeletion() {
        continueAfterFailure = false
        let app = launchCity()
        let menu = app.buttons["City menu"]
        XCTAssertTrue(menu.waitForExistence(timeout: 12))
        for _ in 0..<2 {
            menu.tap()
            app.buttons["Save City"].tap()
            app.buttons["Save"].tap()
            XCTAssertTrue(menu.waitForExistence(timeout: 5))
        }

        menu.tap()
        app.buttons["Saved Cities"].tap()
        let earlier = app.buttons["savedCity.earlierVersions"]
        XCTAssertTrue(earlier.waitForExistence(timeout: 5))
        // Hit the label area, well to the right of the disclosure arrow.
        earlier.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 70, dy: 22)).tap()
        let delete = app.buttons["Delete Earlier Versions…"]
        XCTAssertTrue(delete.waitForExistence(timeout: 5))
        delete.tap()
        app.buttons["Cancel"].tap()
        XCTAssertTrue(delete.waitForExistence(timeout: 5))
        delete.tap()
        app.buttons["Delete Earlier Versions"].tap()
        XCTAssertTrue(app.buttons["Open"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons.matching(identifier: "Open").count, 1)
        XCTAssertFalse(earlier.exists)
    }

    @MainActor func testOpenProgressPrompt() throws {
        continueAfterFailure = false
        let app = launchCity()
        let menu = app.buttons["City menu"]
        XCTAssertTrue(menu.waitForExistence(timeout: 12))
        menu.tap()
        app.buttons["Save City"].tap()
        app.buttons["Save"].tap()
        XCTAssertTrue(app.buttons["Resume"].waitForExistence(timeout: 5))
        func openSavedCity() {
            menu.tap()
            app.buttons["Saved Cities"].tap()
            app.buttons["Open"].firstMatch.tap()
        }
        openSavedCity()
        XCTAssertTrue(menu.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Discard Progress"].exists)
        app.buttons["Resume"].tap()
        XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 3))
        app.buttons["Pause"].tap()
        openSavedCity()
        XCTAssertTrue(app.buttons["Update Save and Open"].exists)
        XCTAssertTrue(app.buttons["Discard Progress"].exists)
        app.buttons["Cancel"].tap()
        openSavedCity()
        app.buttons["Discard Progress"].tap()
        XCTAssertTrue(menu.waitForExistence(timeout: 5))
        openSavedCity()
        XCTAssertFalse(app.buttons["Discard Progress"].exists)
        XCTAssertTrue(app.buttons["Resume"].waitForExistence(timeout: 5))
    }
}

extension PadInterfaceTests {
    @MainActor func testTileInspectionReleasesWithTouch() {
        let app = launchCity()
        let map = app.otherElements["cityMap"]
        XCTAssertTrue(map.waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["panel.Inspect"].exists)
        let market = map.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .withOffset(CGVector(dx: -150, dy: -90))
        market.press(forDuration: 4)
        XCTAssertFalse(app.descendants(matching: .any)["tileInspection"].exists)
        let trade = app.staticTexts["Trade settings"]
        XCTAssertFalse(trade.exists)
        market.tap()
        XCTAssertTrue(trade.waitForExistence(timeout: 3))
        app.buttons["trade.help"].tap()
        let title = app.staticTexts["atlas.page.title"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertEqual(title.label, "Market controls")
        app.buttons["Close Help"].tap()
        XCTAssertTrue(title.waitForNonExistence(timeout: 3))
        XCTAssertTrue(trade.exists)
    }
}

extension PadInterfaceTests {
    @MainActor func testRightRailEventLog() {
        continueAfterFailure = false
        let app = launchCity()
        let log = app.buttons["panel.Log"]
        let speed = app.buttons["playback.speed"]
        XCTAssertTrue(log.waitForExistence(timeout: 10))
        XCTAssertLessThan(log.frame.maxY, speed.frame.minY)
        let message = app.staticTexts["Village ready. Select Resume to play."]
        XCTAssertFalse(message.exists)
        log.press(forDuration: 2)
        XCTAssertFalse(message.exists)

        let target = app.otherElements["cityMap"]
            .coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .withOffset(CGVector(dx: -135, dy: -17))
        let notice = app.buttons["logNotice"]
        func dropOnMarket() {
            app.buttons["tools.Community"].tap()
            app.buttons["build.market"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
                .press(forDuration: 0.12, thenDragTo: target, withVelocity: .fast, thenHoldForDuration: 0.2)
            XCTAssertTrue(app.buttons["tools.Inspect"].isSelected)
        }

        dropOnMarket()
        XCTAssertTrue(notice.waitForExistence(timeout: 2))
        XCTAssertGreaterThan(notice.frame.width, 200)
        let notification = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        notification.name = "Event message beside the log button"
        notification.lifetime = .keepAlways
        add(notification)
        notice.tap()
        XCTAssertTrue(notice.waitForNonExistence(timeout: 2))

        dropOnMarket()
        XCTAssertTrue(notice.waitForExistence(timeout: 2))
        XCTAssertTrue(notice.waitForNonExistence(timeout: 4))

        dropOnMarket()
        dropOnMarket()
        log.tap()
        let close = app.buttons["Close event log"]
        XCTAssertTrue(close.waitForExistence(timeout: 3))
        let history = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        history.name = "Scrollable event log"
        history.lifetime = .keepAlways
        add(history)
        let scroll = app.descendants(matching: .any)["eventLog"].scrollViews.firstMatch
        XCTAssertTrue(scroll.exists)
        scroll.swipeUp()
        XCTAssertTrue(message.isHittable)
        close.tap()
        XCTAssertTrue(close.waitForNonExistence(timeout: 2))
        XCTAssertFalse(message.isHittable)
    }
}

extension PadInterfaceTests {
    @MainActor func testTileSetMenu() {
        continueAfterFailure = false
        let app = launchCity()
        let menu = app.buttons["City menu"]
        XCTAssertTrue(menu.waitForExistence(timeout: 10))

        func openTileSets() {
            menu.tap()
            app.buttons["Tile Set"].tap()
        }

        openTileSets()
        XCTAssertTrue(app.buttons["Default"].exists)
        #if DEBUG
        app.buttons["Development"].tap()
        XCTAssertTrue(app.otherElements["cityMap"].exists)
        openTileSets()
        XCTAssertTrue(app.buttons["Development"].isSelected)
        #else
        XCTAssertFalse(app.buttons["Development"].exists)
        #endif
        app.buttons["Classic"].tap()
        let download = app.buttons["classicTiles.download"]
        XCTAssertTrue(download.waitForExistence(timeout: 4))
        app.buttons["gameSheet.dismiss"].tap()
        XCTAssertTrue(download.waitForNonExistence(timeout: 4))
        openTileSets()
        #if DEBUG
        XCTAssertTrue(app.buttons["Development"].isSelected)
        #else
        XCTAssertTrue(app.buttons["Default"].isSelected)
        #endif
        app.buttons["Default"].tap()
    }
}

extension PadInterfaceTests {
    @MainActor func testFloatingDashboards() {
        continueAfterFailure = false
        let app = launchCity()
        let menu = app.buttons["panel.Dashboard"]
        XCTAssertTrue(menu.waitForExistence(timeout: 12))
        menu.tap()
        let resources = app.buttons["dashboard.open.Resources"]
        XCTAssertTrue(resources.waitForExistence(timeout: 3))
        let destination = app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: resources.frame.midX, dy: resources.frame.midY))
        app.buttons["People"].tap()
        XCTAssertTrue(app.buttons["Close People"].waitForExistence(timeout: 3))
        menu.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .press(forDuration: 0.55, thenDragTo: destination)
        let title = app.staticTexts["dashboard.title.Resources"]
        XCTAssertTrue(title.waitForExistence(timeout: 3))
        let before = title.frame
        let handle = title.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        handle.press(forDuration: 0.15, thenDragTo: handle.withOffset(CGVector(dx: -210, dy: 140)))
        XCTAssertLessThan(title.frame.minX, before.minX - 100)
        let moved = title.frame.origin
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 8))
        app.terminate()
        app.launch()
        XCTAssertTrue(title.waitForExistence(timeout: 12))
        XCTAssertEqual(title.frame.minX, moved.x, accuracy: 2)
        XCTAssertEqual(title.frame.minY, moved.y, accuracy: 2)
        let capture = XCTAttachment(screenshot: app.screenshot())
        capture.name = "Floating dashboards"
        capture.lifetime = .keepAlways
        add(capture)
        app.buttons["Close Resources"].tap()
        XCTAssertFalse(title.exists)
        XCTAssertTrue(app.buttons["Close People"].exists)
        app.buttons["Close People"].tap()
        XCTAssertFalse(app.buttons["Close People"].exists)

        for panel in ["Finance", "Operating Costs", "Economy", "Sustainability"] {
            menu.tap()
            app.buttons["dashboard.open." + panel].tap()
            let close = app.buttons["Close " + panel]
            XCTAssertTrue(close.waitForExistence(timeout: 3))
            XCTAssertTrue(app.staticTexts["dashboard.title." + panel].exists)
            close.tap()
        }
    }
}

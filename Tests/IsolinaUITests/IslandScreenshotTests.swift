import XCTest

/// Screenshots of the real Dynamic Island and of the in-app Diagnostics,
/// taken in the simulator by CI. PNGs go to `$SIMULATOR_HOST_HOME/isolina-sim`
/// (the runner's home) and to the test attachments. The test only fails if
/// the app cannot be launched: what matters are the pictures.
final class IslandScreenshotTests: XCTestCase {
    private var outDir: URL?
    private let base = ["-settings.onboardingDone", "YES", "-settings.wakeNotification", "NO",
                        "-AppleLanguages", "(it)", "-AppleLocale", "it_IT"]

    override func setUpWithError() throws {
        continueAfterFailure = true
        if let home = ProcessInfo.processInfo.environment["SIMULATOR_HOST_HOME"] {
            let dir = URL(fileURLWithPath: home).appendingPathComponent("isolina-sim")
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            outDir = dir
        }
    }

    /// The island at its resting size, for measuring: the simulator leaves the
    /// idle island out of screenshots, so the app starts an activity with empty
    /// compact views (`geometryProbe`) and the island is drawn without growing.
    @MainActor
    func testGeometry() throws {
        let app = XCUIApplication()
        // No scheduled successor: its alert would make iOS ask for notifications.
        app.launchArguments = base + ["-settings.walk", "NO", "-settings.autoRestart", "NO",
                                      "-uiTestAutoStart", "YES", "-uiTestGeometryProbe", "YES"]
        app.launch()
        pause(3)
        dismissSystemAlerts()
        XCUIDevice.shared.press(.home)
        let model = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] ?? "unknown"
        // Two runs gave two widths: the island may still be animating. Shots
        // over 9 seconds show when it settles.
        for i in 1...6 {
            pause(1.5)
            shot("geometry-\(model)-\(i)")
        }
        shot("00-geometry")
        app.terminate()
    }

    /// Frame-rate probe: the compact island shows sub-second timers
    /// (`fpsProbe`) while the workflow `fps-probe` records the screen and
    /// counts how often they change. Not run by the main CI.
    @MainActor
    func testFpsProbe() throws {
        let app = XCUIApplication()
        app.launchArguments = base + ["-settings.walk", "NO", "-settings.autoRestart", "NO",
                                      "-uiTestAutoStart", "YES", "-diagnostics.fpsProbe", "YES"]
        app.launch()
        pause(3)
        dismissSystemAlerts()
        XCUIDevice.shared.press(.home)
        pause(4)
        shot("fps-1")
        pause(15)
        shot("fps-2")
        app.terminate()
    }

    @MainActor
    func testIslandScreenshots() throws {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

        // 1. The app with the walking pet, starting a fresh Live Activity.
        let app = XCUIApplication()
        app.launchArguments = base + ["-settings.diagnostics", "YES", "-uiTestAutoStart", "YES"]
        app.launch()
        pause(4)
        dismissSystemAlerts()
        shot("01-home")
        pause(0.6)
        shot("01-home-b")
        app.swipeUp()
        pause(1)
        shot("02-previews")

        // 2. Diagnostics (fonts, live tests, activities).
        openDiagnostics(app)

        // 3. The real island, compact: the app goes to the background.
        XCUIDevice.shared.press(.home)
        pause(3)
        for i in 1...3 {
            shot("10-compact-\(i)")
            pause(1)
        }

        // 4. Expanded: long press on the island.
        springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.034)).press(forDuration: 1.2)
        pause(1.5)
        for i in 1...3 {
            shot("20-expanded-\(i)")
            pause(1)
        }

        // 5. Lock Screen look: Notification Center lists the Live Activity.
        XCUIDevice.shared.press(.home)
        pause(1.5)
        let top = springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.002))
        top.press(forDuration: 0.1,
                  thenDragTo: springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.7)))
        pause(2)
        for i in 1...3 {
            shot("30-lock-\(i)")
            pause(1)
        }
    }

    /// Library: a rig pet in the clay style becomes the pet; the running
    /// activity switches with an update, then the island shows it.
    @MainActor
    func testLibrarySwitch() throws {
        let app = XCUIApplication()
        app.launchArguments = base + ["-settings.walk", "NO", "-settings.autoRestart", "NO",
                                      "-uiTestAutoStart", "YES"]
        app.launch()
        pause(3)
        dismissSystemAlerts()
        let tab = app.tabBars.buttons["Libreria"]
        guard tab.waitForExistence(timeout: 5) else {
            shot("40-no-library")
            return
        }
        tab.tap()
        pause(1.5)
        shot("40-library")
        app.buttons["Draghetto"].firstMatch.tap()
        pause(1)
        let card = app.buttons["Scintilla"].firstMatch
        guard card.waitForExistence(timeout: 3) else {
            shot("41-no-card")
            return
        }
        card.tap()
        pause(1.5)
        app.buttons["Clay/sticker"].firstMatch.tap()
        pause(1.5)
        shot("41-detail")
        app.buttons["Scegli Scintilla"].firstMatch.tap()
        pause(2)
        app.swipeUp()
        pause(1)
        shot("42-detail-island")

        XCUIDevice.shared.press(.home)
        pause(3)
        for i in 1...3 {
            shot("43-compact-\(i)")
            pause(1)
        }
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.034)).press(forDuration: 1.2)
        pause(1.5)
        for i in 1...2 {
            shot("44-expanded-\(i)")
            pause(1)
        }
    }

    /// The big pet on the Home keeps moving after the pet is changed in the
    /// library, for every kind of pet (with "the pet's day" on, as on the phone).
    @MainActor
    func testHomePetAnimatesAfterSwitch() throws {
        let app = XCUIApplication()
        // No "-settings.petID": a launch argument would win over every choice made in the app.
        app.launchArguments = base + ["-settings.walk", "NO", "-settings.autoRestart", "NO",
                                      "-uiTestSamplePets", "YES"]
        app.launch()
        pause(3)
        dismissSystemAlerts()
        let library = app.tabBars.buttons["Libreria"], home = app.tabBars.buttons["Pet"]
        guard library.waitForExistence(timeout: 5) else { return XCTFail("no library tab") }
        // Recipe (Scintilla), photo (Micio), Pet Maker (Fatto a mano), the house dogs, Nuvola.
        for name in ["Scintilla", "Micio", "Fatto a mano", "Achille", "Leo", "Nuvola"] {
            library.tap()
            pause(1)
            let card = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
            var tries = 0
            while !(card.exists && card.isHittable) && tries < 8 {
                app.swipeUp()
                tries += 1
            }
            guard card.exists else {
                XCTFail("no card \(name)")
                continue
            }
            card.tap()
            pause(1.5)
            let choose = app.buttons["Scegli \(name)"].firstMatch
            if choose.waitForExistence(timeout: 3) { choose.tap() }
            pause(1)
            app.swipeDown(velocity: .fast)
            pause(1)
            (home.exists ? home : app.tabBars.buttons.element(boundBy: 0)).tap()
            pause(1.5)
            let stage = app.descendants(matching: .any)["home.stage"].firstMatch
            guard stage.waitForExistence(timeout: 3) else {
                XCTFail("no big pet for \(name)")
                continue
            }
            XCTAssertTrue(app.staticTexts[name].firstMatch.waitForExistence(timeout: 3), "the Home does not show \(name)")
            // A few looks over 3 s: a slow pose may keep one frame for a second.
            var frames: Set<Data> = [stage.screenshot().pngRepresentation]
            for _ in 0..<4 {
                pause(0.75)
                frames.insert(stage.screenshot().pngRepresentation)
            }
            shot("45-home-\(name)")
            XCTAssertGreaterThan(frames.count, 1, "the big pet stands still after choosing \(name)")
        }
    }

    /// The big pet on the Home with "the pet's day" on (as on the phone), for
    /// every kind of pet (rig, Nuvola, photo, model, Pet Maker, house dogs,
    /// gallery), then again as with Reduce Motion: it always moves.
    @MainActor
    func testHomePetAnimatesWithDay() throws {
        let pets = ["nuvola", "scintilla", "mochi", "custom-micio", "custom-modello", "custom-handmade",
                    "custom-achille", "custom-leo", "gallery-bao", "gallery-kiko", "gallery-luna", "gallery-capi",
                    "gallery-koko", "gallery-lilo", "gallery-gelly", "gallery-fiammy", "gallery-kitsu",
                    "gallery-boba", "gallery-riso", "gallery-cupi"]
        for calm in [false, true] {
            for id in calm ? ["nuvola", "scintilla", "custom-micio", "custom-modello", "custom-achille", "gallery-gelly"] : pets {
                let app = XCUIApplication()
                app.launchArguments = base + ["-settings.walk", "NO", "-settings.autoRestart", "NO",
                                              "-uiTestAutoStart", "YES", "-uiTestDayActive", "YES",
                                              "-uiTestSamplePets", "YES", "-settings.petID", id,
                                              "-uiTestReduceMotion", calm ? "YES" : "NO"]
                app.launch()
                pause(2)
                dismissSystemAlerts()
                let stage = app.descendants(matching: .any)["home.stage"].firstMatch
                guard stage.waitForExistence(timeout: 5) else {
                    XCTFail("no big pet for \(id)")
                    continue
                }
                var frames: Set<Data> = [stage.screenshot().pngRepresentation]
                for _ in 0..<4 {
                    pause(calm ? 1.0 : 0.6)
                    frames.insert(stage.screenshot().pngRepresentation)
                }
                shot("46-home-day-\(id)\(calm ? "-calm" : "")")
                XCTAssertGreaterThan(frames.count, 1, "the big pet stands still: \(id)\(calm ? ", Reduce Motion" : "")")
                app.terminate()
            }
        }
    }

    /// Home Screen, Lock Screen and StandBy widgets of every kind of pet, drawn
    /// by the widget's own views in the app (the simulator cannot add widgets),
    /// with the memory of one timeline's drawings (budget: 20 MB).
    @MainActor
    func testWidgets() throws {
        for id in ["nuvola", "scintilla", "custom-micio", "custom-modello", "custom-achille", "gallery-bao",
                   "gallery-gelly", "gallery-boba"] {
            let app = XCUIApplication()
            app.launchArguments = base + ["-settings.walk", "NO", "-settings.autoRestart", "NO",
                                          "-uiTestAutoStart", "YES", "-uiTestDayActive", "YES",
                                          "-uiTestSamplePets", "YES", "-uiTestWidgetGallery", "YES",
                                          "-settings.petID", id]
            app.launch()
            let memory = app.staticTexts["widget.memory"].firstMatch
            guard memory.waitForExistence(timeout: 10) else {
                XCTFail("no widget gallery for \(id)")
                continue
            }
            pause(1.5)
            let line = memory.label
            print("widget \(id): \(line)")
            shot("48-widgets-\(id)")
            let parts = Dictionary(uniqueKeysWithValues: line.split(separator: " ").compactMap { part -> (String, Double)? in
                let kv = part.split(separator: "=")
                guard kv.count == 2, let v = Double(kv[1]) else { return nil }
                return (String(kv[0]), v)
            })
            XCTAssertLessThan(parts["imagesMB"] ?? 99, 20, "widget images over budget: \(id) \(line)")
            XCTAssertLessThan(parts["deltaMB"] ?? 99, 20, "widget memory over budget: \(id) \(line)")
            app.terminate()
        }
    }

    /// Without the App Group: the widgets show the pet in the island (Live
    /// Activity), photo, model and built-in pets alike, with its activity.
    @MainActor
    func testWidgetsFromIsland() throws {
        for id in ["custom-achille", "custom-micio", "custom-modello", "scintilla"] {
            let app = XCUIApplication()
            app.launchArguments = base + ["-settings.walk", "NO", "-settings.autoRestart", "NO",
                                          "-uiTestAutoStart", "YES", "-uiTestDayActive", "YES",
                                          "-uiTestSamplePets", "YES", "-uiTestWidgetIsland", "YES",
                                          "-settings.petID", id]
            app.launch()
            let memory = app.staticTexts["widget.memory"].firstMatch
            guard memory.waitForExistence(timeout: 25) else {
                XCTFail("no island for the widgets: \(id)")
                app.terminate()
                continue
            }
            pause(1.5)
            let line = memory.label
            print("widget island \(id): \(line)")
            XCTAssertTrue(line.contains("source=island pet=\(id) "), "widget not on the island's pet: \(line)")
            // "Active pet" with the source shown in the widget's settings.
            let source = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'island · activity'"))
            XCTAssertTrue(source.firstMatch.exists, "no source in the widget: \(id)")
            shot("48-widgets-island-\(id)")
            app.terminate()
        }
    }

    /// Settings › Backup and import: the backup screen with the places' privacy note.
    @MainActor
    func testBackup() throws {
        let app = XCUIApplication()
        app.launchArguments = base + ["-settings.walk", "NO", "-settings.autoRestart", "NO", "-uiTestAutoStart", "YES",
                                      "-uiTestSamplePets", "YES"]
        app.launch()
        pause(2)
        dismissSystemAlerts()
        app.tabBars.buttons.element(boundBy: 2).tap()
        let link = app.buttons["backup.settings"].firstMatch
        var tries = 0
        while !(link.exists && link.isHittable) && tries < 6 { app.swipeUp(); tries += 1 }
        XCTAssertTrue(link.exists, "no Backup in Settings")
        link.tap()
        pause(1)
        let places = app.switches["backup.places"].firstMatch
        if places.waitForExistence(timeout: 3) { places.tap() }
        pause(1)
        shot("49-backup")
        XCTAssertTrue(app.buttons["backup.share"].firstMatch.waitForExistence(timeout: 3), "no backup to share")
    }

    /// "What is it doing?": Automatic, a mood and an activity (dancing), each
    /// with the big pet moving. ("Dance" is among the activities: `DayActivity.pickable`.)
    @MainActor
    func testDayChoices() throws {
        let app = XCUIApplication()
        app.launchArguments = base + ["-settings.walk", "NO", "-settings.autoRestart", "NO", "-uiTestAutoStart", "YES",
                                      "-uiTestDayActive", "YES", "-settings.petID", "gallery-bao"]
        app.launch()
        pause(2)
        dismissSystemAlerts()
        let stage = app.descendants(matching: .any)["home.stage"].firstMatch
        XCTAssertTrue(stage.waitForExistence(timeout: 5))
        for id in ["day.mood.sleep", "day.activity.sleeping", "day.automatic"] {
            let button = app.buttons[id].firstMatch
            var tries = 0
            while !(button.exists && button.isHittable) && tries < 6 { app.swipeUp(); tries += 1 }
            guard button.exists else {
                XCTFail("no \(id)")
                continue
            }
            button.tap()
            pause(1)
            shot("47-day-\(id)")
            app.swipeDown()
            app.swipeDown()
            pause(1)
            var frames: Set<Data> = [stage.screenshot().pngRepresentation]
            for _ in 0..<4 {
                pause(0.6)
                frames.insert(stage.screenshot().pngRepresentation)
            }
            XCTAssertGreaterThan(frames.count, 1, "the big pet stands still after \(id)")
        }
    }

    /// Pet from a photo: a synthetic cut-out cat (`uiTestPhotoPet`) instead of
    /// a photo, pixelated and as a look-alike; then it becomes the pet and the
    /// island shows it.
    @MainActor
    func testPhotoPet() throws {
        let app = XCUIApplication()
        app.launchArguments = base + ["-settings.walk", "NO", "-settings.autoRestart", "NO",
                                      "-uiTestAutoStart", "YES", "-uiTestPhotoPet", "YES"]
        app.launch()
        pause(3)
        dismissSystemAlerts()
        let tab = app.tabBars.buttons["Libreria"]
        guard tab.waitForExistence(timeout: 5) else {
            shot("70-no-library")
            return
        }
        tab.tap()
        pause(3)
        shot("70-photo-pixelate")
        let model = app.buttons["photo.mode.model"].firstMatch
        if model.waitForExistence(timeout: 3) {
            model.tap()
            pause(2)
        }
        shot("70-photo-model")
        let lookAlike = app.buttons["photo.mode.lookAlike"].firstMatch
        if lookAlike.waitForExistence(timeout: 3) {
            lookAlike.tap()
            pause(2)
        }
        shot("71-photo-lookalike")
        app.buttons["photo.mode.pixelate"].firstMatch.tap()
        pause(2)
        // "This one!" › Touch up (the pixel editor) › Name › Save.
        let choose = app.buttons["photo.choose"].firstMatch
        guard choose.waitForExistence(timeout: 5) else {
            shot("72-no-cards")
            return
        }
        choose.tap()
        pause(2)
        shot("72-photo-touch-up")
        app.swipeUp()
        pause(1)
        shot("72-photo-touch-up-poses")
        let next = app.buttons["photo.next"].firstMatch
        guard next.waitForExistence(timeout: 3) else {
            shot("72-no-next")
            return
        }
        next.tap()
        pause(2)
        shot("72-photo-name")
        let make = app.buttons["photo.save"].firstMatch
        guard make.waitForExistence(timeout: 3) else {
            shot("72-no-make")
            return
        }
        make.tap()
        pause(2)
        XCUIDevice.shared.press(.home)
        pause(3)
        for i in 1...3 {
            shot("73-photo-compact-\(i)")
            pause(1)
        }
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.034)).press(forDuration: 1.2)
        pause(1.5)
        for i in 1...2 {
            shot("74-photo-expanded-\(i)")
            pause(1)
        }
        app.terminate()
    }

    /// Wandering pet: a fixed stroll with the island outline on. The simulator
    /// draws no island here, so the outline shows where the pet walks.
    @MainActor
    func testWanderingPet() throws {
        let app = XCUIApplication()
        app.launchArguments = base + ["-settings.walk", "YES", "-diagnostics.islandOutline", "YES",
                                      "-uiTestWalkSeed", "7", "-settings.autoRestart", "NO"]
        app.launch()
        pause(2)
        dismissSystemAlerts()
        for i in 1...10 {
            shot("60-walk-\(i)")
            pause(1.2)
        }
        app.terminate()
    }

    /// "My places": permission state, the "Is this place Home?" guess, and a
    /// pasted Apple Maps link found without typing an address.
    @MainActor
    func testPlacesImport() throws {
        let app = XCUIApplication()
        app.launchArguments = base + ["-settings.walk", "NO", "-uiTestPlaceSuggestion", "YES",
                                      "-settings.autoRestart", "NO"]
        app.launch()
        pause(2)
        dismissSystemAlerts()
        let tab = app.tabBars.buttons["Impostazioni"]
        (tab.waitForExistence(timeout: 3) ? tab : app.tabBars.buttons.element(boundBy: 2)).tap()
        let day = app.descendants(matching: .any).matching(identifier: "day.settings").firstMatch
        var tries = 0
        while !(day.exists && day.isHittable) && tries < 10 { app.swipeUp(); tries += 1 }
        day.tap()
        pause(1)
        let places = app.buttons["I miei luoghi"]
        tries = 0
        while !(places.exists && places.isHittable) && tries < 10 { app.swipeUp(); tries += 1 }
        places.tap()
        pause(2)
        shot("62-places")
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "places.permission").firstMatch.exists)
        XCTAssertTrue(app.buttons["places.suggestion.yes"].exists)
        app.buttons["places.suggestion.yes"].tap()
        pause(2)
        shot("62-places-suggestion")
        app.buttons["places.save"].tap()
        pause(1)
        app.buttons["places.add"].tap()
        pause(1)
        let field = app.textFields["places.query"]
        field.tap()
        field.typeText("Ufficio https://maps.apple.com/?ll=41.9028,12.4964\n")
        pause(3)
        shot("62-places-link")
        XCTAssertTrue(app.buttons["Ufficio"].waitForExistence(timeout: 5))
        app.terminate()
    }

    /// CPU of the Home with the courtyard pet ("In all the app"): the app logs
    /// its use every 5 s (`uiTestCpuLog`), the workflow collects it.
    @MainActor
    func testCourtyardCpu() throws {
        let app = XCUIApplication()
        app.launchArguments = base + ["-settings.walk", "YES", "-settings.walkMode", "app",
                                      "-uiTestCpuLog", "YES", "-settings.autoRestart", "NO"]
        app.launch()
        pause(2)
        dismissSystemAlerts()
        pause(10)
        shot("61-courtyard-1")
        pause(12)
        shot("61-courtyard-2")
        pause(10)
        app.terminate()
    }

    /// Widget cost: the app cycles a rig pet through the styles and some clips
    /// (`uiTestPerfSweep`) while the island shows it; the widget logs drawing
    /// time and memory, collected by the workflow (`log show`).
    @MainActor
    func testWidgetPerf() throws {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let app = XCUIApplication()
        // Diagnostics on (the heaviest views): compact, expanded, then the Lock Screen look.
        app.launchArguments = base + ["-settings.walk", "NO", "-settings.autoRestart", "NO",
                                      "-settings.diagnostics", "YES",
                                      "-uiTestAutoStart", "YES", "-uiTestPerfSweep", "YES"]
        app.launch()
        pause(2)
        dismissSystemAlerts()
        XCUIDevice.shared.press(.home)
        for i in 1...3 {
            pause(2.5)
            shot("50-perf-\(i)")
        }
        springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.034)).press(forDuration: 1.2)
        for i in 4...6 {
            pause(2.5)
            shot("50-perf-\(i)")
        }
        XCUIDevice.shared.press(.home)
        pause(1)
        let top = springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.002))
        top.press(forDuration: 0.1,
                  thenDragTo: springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.7)))
        for i in 7...9 {
            pause(2.5)
            shot("50-perf-\(i)")
        }
        app.terminate()
    }

    // MARK: Memory budget (CI step "Widget memory budget"): one pet per widget
    // process (the workflow ends the previous process first), Diagnostics on,
    // the island opened and closed with the app in the background, then the
    // Lock Screen look. Skipped by the screenshot step.

    @MainActor
    func testBudgetNuvola() throws { budget(pet: "nuvola", scenario: "pixelKawaii/idle", name: "nuvola") }

    @MainActor
    func testBudgetClay() throws { budget(pet: "scintilla", scenario: "claySticker/idle", name: "clay") }

    @MainActor
    func testBudgetPastelRun() throws { budget(pet: "scintilla", scenario: "softPastel/run", name: "pastel-run") }

    @MainActor
    func testBudgetPhoto() throws { budget(pet: "custom-micio", scenario: "pixelKawaii/idle", name: "photo") }

    /// The house dogs (added to the library at first launch), in a lively clip.
    @MainActor
    func testBudgetAchille() throws { budget(pet: "custom-achille", scenario: "claySticker/run", name: "achille") }

    @MainActor
    func testBudgetLeo() throws { budget(pet: "custom-leo", scenario: "softPastel/happy", name: "leo") }

    @MainActor
    private func budget(pet: String, scenario: String, name: String) {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let app = XCUIApplication()
        app.launchArguments = base + ["-settings.walk", "NO", "-settings.autoRestart", "NO",
                                      "-settings.diagnostics", "YES", "-settings.petID", pet,
                                      "-uiTestAutoStart", "YES", "-uiTestScenario", scenario]
        // In CI the first launch after the install came up without these
        // arguments (the island showed the saved pet): launch twice, the
        // second time from a running app, like every other pet, then measure.
        // A fresh widget process before each launch: one pet per process.
        freshWidget()
        app.launch()
        pause(2)
        freshWidget()
        app.launch()
        pause(3)
        dismissSystemAlerts()
        XCUIDevice.shared.press(.home)
        pause(3)
        shot("80-budget-\(name)-compact")
        let island = springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.034))
        for i in 1...3 {
            island.press(forDuration: 1.2)
            pause(2.5)
            if i == 1 { shot("81-budget-\(name)-expanded") }
            XCUIDevice.shared.press(.home)
            pause(2)
        }
        let top = springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.002))
        top.press(forDuration: 0.1,
                  thenDragTo: springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.7)))
        pause(3)
        shot("82-budget-\(name)-lock")
        XCUIDevice.shared.press(.home)
        pause(2)
        island.press(forDuration: 1.2)
        pause(2.5)
        XCUIDevice.shared.press(.home)
        pause(2)
    }

    /// Asks the CI watcher (budget step) to end the widget process, so the
    /// next drawing starts a fresh one; without the watcher it just goes on.
    private func freshWidget() {
        guard let dir = outDir else { return }
        let request = dir.appendingPathComponent("kill-widget")
        let done = dir.appendingPathComponent("widget-killed")
        try? FileManager.default.removeItem(at: done)
        FileManager.default.createFile(atPath: request.path, contents: nil)
        for _ in 0..<20 where !FileManager.default.fileExists(atPath: done.path) {
            pause(0.5)
        }
        try? FileManager.default.removeItem(at: done)
        try? FileManager.default.removeItem(at: request)
        pause(1)
    }

    @MainActor
    private func openDiagnostics(_ app: XCUIApplication) {
        let tab = app.tabBars.buttons["Impostazioni"]
        if tab.waitForExistence(timeout: 3) {
            tab.tap()
        } else {
            app.tabBars.buttons.element(boundBy: 2).tap()
        }
        pause(1)
        let link = app.descendants(matching: .any).matching(identifier: "diagnostics.link").firstMatch
        var tries = 0
        while !(link.exists && link.isHittable) && tries < 10 {
            app.swipeUp()
            tries += 1
        }
        guard link.exists else {
            shot("03-settings-no-link")
            return
        }
        link.tap()
        pause(2)
        shot("03-diagnostics")
        for i in 4...7 {
            app.swipeUp()
            pause(1)
            shot("0\(i)-diagnostics")
        }
    }

    /// Permission alerts (notifications) are drawn by SpringBoard and block
    /// the Home button: answer them with their last button ("Allow").
    @MainActor
    private func dismissSystemAlerts() {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for _ in 0..<3 {
            let alert = springboard.alerts.firstMatch
            guard alert.waitForExistence(timeout: 2) else { return }
            let buttons = alert.buttons
            let count = buttons.count
            if count == 0 { return }
            buttons.element(boundBy: count - 1).tap()
            pause(1)
        }
    }

    @MainActor
    private func shot(_ name: String) {
        let screenshot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        if let dir = outDir {
            try? screenshot.pngRepresentation.write(to: dir.appendingPathComponent(name + ".png"))
        }
    }

    private func pause(_ seconds: TimeInterval) {
        Thread.sleep(forTimeInterval: seconds)
    }
}

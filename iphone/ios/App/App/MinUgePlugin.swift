import Foundation
import UIKit
import HealthKit
import ImageIO
import Vision
import FoundationModels
import Speech
import AVFoundation
import Capacitor

/// Capacitor only registers plugins from npm packages by itself, so the app's own plugin is registered here.
class MinUgeBridgeViewController: CAPBridgeViewController {
    override open func capacitorDidLoad() {
        bridge?.registerPluginInstance(MinUgePlugin())
    }
}

/// Reads Apple Health (read-only) for index.html, keeps a file copy of the app's data, guesses food on photos with Apple Intelligence
/// and turns what the user says into text for the add-food search field.
/// JS: Capacitor.nativePromise('MinUge', method, options). Dates are local 'YYYY-MM-DD' keys, times are ms since 1970.
@objc(MinUgePlugin)
public class MinUgePlugin: CAPPlugin, CAPBridgedPlugin {
    public let identifier = "MinUgePlugin"
    public let jsName = "MinUge"
    public let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "isAvailable", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "requestAuthorization", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "dailySums", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "samples", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "workouts", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "symptoms", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "activity", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "hrStats", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "saveState", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "loadState", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "shareBackup", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "foodAiStatus", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "guessFood", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "foodLabels", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "listen", returnType: CAPPluginReturnCallback),
        CAPPluginMethod(name: "listenStop", returnType: CAPPluginReturnPromise)
    ]

    private let store = HKHealthStore()
    private let io = DispatchQueue(label: "dk.dzenih.minuge.state")
    private let bpm = HKUnit.count().unitDivided(by: .minute())

    // MARK: Types

    private func sumType(_ name: String) -> (HKQuantityType, HKUnit)? {
        switch name {
        case "steps": return (HKQuantityType(.stepCount), .count())
        case "active": return (HKQuantityType(.activeEnergyBurned), .kilocalorie())
        case "exercise": return (HKQuantityType(.appleExerciseTime), .minute())
        case "basal": return (HKQuantityType(.basalEnergyBurned), .kilocalorie())
        case "flights": return (HKQuantityType(.flightsClimbed), .count())
        case "daylight":
            if #available(iOS 17.0, *) { return (HKQuantityType(.timeInDaylight), .minute()) }
            return nil
        default: return nil
        }
    }

    private static let sumNames = ["steps", "active", "exercise", "basal", "flights", "daylight"]
    private static let sampleNames = ["sleep", "flow", "spot", "lh", "cm", "bbt", "wrist", "rhr", "hrv", "weight",
                                      "resp", "spo2", "vo2", "walkhr", "hrr", "fat", "lean", "mindful",
                                      "bd", "effort", "effe", "som"]

    /// Symptoms logged in Health (Cycle Tracking and Symptoms). Keys match HK_SYM in index.html.
    private static let symptomTypes: [(String, HKCategoryTypeIdentifier)] = [
        ("cramps", .abdominalCramps), ("acne", .acne), ("bloating", .bloating), ("breast", .breastPain),
        ("fatigue", .fatigue), ("headache", .headache), ("back", .lowerBackPain), ("nausea", .nausea),
        ("pelvic", .pelvicPain), ("hot", .hotFlashes), ("constipation", .constipation), ("diarrhea", .diarrhea),
        ("dizzy", .dizziness), ("moodch", .moodChanges), ("sleepch", .sleepChanges), ("appetite", .appetiteChanges)
    ]

    private func sampleType(_ name: String) -> (HKSampleType, HKUnit?)? {
        switch name {
        case "sleep": return (HKCategoryType(.sleepAnalysis), nil)
        case "flow": return (HKCategoryType(.menstrualFlow), nil)
        case "spot": return (HKCategoryType(.intermenstrualBleeding), nil)
        case "lh": return (HKCategoryType(.ovulationTestResult), nil)
        case "cm": return (HKCategoryType(.cervicalMucusQuality), nil)
        case "bbt": return (HKQuantityType(.basalBodyTemperature), .degreeCelsius())
        case "wrist": return (HKQuantityType(.appleSleepingWristTemperature), .degreeCelsius())
        case "rhr": return (HKQuantityType(.restingHeartRate), bpm)
        case "hrv": return (HKQuantityType(.heartRateVariabilitySDNN), .secondUnit(with: .milli))
        case "weight": return (HKQuantityType(.bodyMass), .gramUnit(with: .kilo))
        case "resp": return (HKQuantityType(.respiratoryRate), bpm)
        case "spo2": return (HKQuantityType(.oxygenSaturation), .percent())
        case "vo2":
            let unit = HKUnit.literUnit(with: .milli).unitDivided(by: HKUnit.gramUnit(with: .kilo).unitMultiplied(by: .minute()))
            return (HKQuantityType(.vo2Max), unit)
        case "walkhr": return (HKQuantityType(.walkingHeartRateAverage), bpm)
        case "hrr": return (HKQuantityType(.heartRateRecoveryOneMinute), bpm)
        case "fat": return (HKQuantityType(.bodyFatPercentage), .percent())
        case "lean": return (HKQuantityType(.leanBodyMass), .gramUnit(with: .kilo))
        case "mindful": return (HKCategoryType(.mindfulSession), nil)
        case "bd":
            if #available(iOS 18.0, *) { return (HKQuantityType(.appleSleepingBreathingDisturbances), .count()) }
            return nil
        case "effort":
            if #available(iOS 18.0, *) { return (HKQuantityType(.workoutEffortScore), .appleEffortScore()) }
            return nil
        case "effe":
            if #available(iOS 18.0, *) { return (HKQuantityType(.estimatedWorkoutEffortScore), .appleEffortScore()) }
            return nil
        case "som":
            if #available(iOS 18.0, *) { return (HKObjectType.stateOfMindType(), nil) }
            return nil
        default: return nil
        }
    }

    private var readTypes: Set<HKObjectType> {
        var types: Set<HKObjectType> = [HKObjectType.workoutType(), HKQuantityType(.heartRate),
                                        HKQuantityType(.distanceWalkingRunning), HKQuantityType(.distanceCycling),
                                        HKQuantityType(.distanceSwimming), HKObjectType.activitySummaryType()]
        for name in Self.sumNames { if let t = sumType(name) { types.insert(t.0) } }
        for name in Self.sampleNames { if let t = sampleType(name) { types.insert(t.0) } }
        for (_, id) in Self.symptomTypes { types.insert(HKCategoryType(id)) }
        return types
    }

    // MARK: Dates

    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = .current
        return cal
    }

    private func dayStart(_ key: String?) -> Date? {
        let parts = (key ?? "").split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }

    private func dayKey(_ date: Date) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    private func ms(_ date: Date) -> Double { (date.timeIntervalSince1970 * 1000).rounded() }

    /// 'from' and 'to' are inclusive day keys.
    private func range(_ call: CAPPluginCall) -> (Date, Date)? {
        guard let from = dayStart(call.getString("from")), let to = dayStart(call.getString("to")),
              let end = calendar.date(byAdding: .day, value: 1, to: to), from < end else {
            call.reject("Angiv from og to som YYYY-MM-DD")
            return nil
        }
        return (from, end)
    }

    private func source(_ sample: HKSample, into o: inout [String: Any]) {
        o["src"] = sample.sourceRevision.source.bundleIdentifier
        if let p = sample.sourceRevision.productType { o["prod"] = p }
    }

    // MARK: Health

    @objc func isAvailable(_ call: CAPPluginCall) {
        call.resolve(["available": HKHealthStore.isHealthDataAvailable()])
    }

    /// Shows Apple's permission sheet the first time and whenever new types are added. Apple never tells an app
    /// whether reading was allowed, so 'granted' only means the sheet was handled.
    @objc func requestAuthorization(_ call: CAPPluginCall) {
        guard HKHealthStore.isHealthDataAvailable() else {
            call.reject("Sundhed findes ikke på denne enhed", "UNAVAILABLE")
            return
        }
        store.requestAuthorization(toShare: [], read: readTypes) { ok, error in
            if let error = error { call.reject(error.localizedDescription, nil, error); return }
            call.resolve(["granted": ok])
        }
    }

    /// Daily totals the way the Health app shows them (overlapping iPhone and Watch data counted once).
    @objc func dailySums(_ call: CAPPluginCall) {
        guard let (type, unit) = sumType(call.getString("type") ?? "") else { call.reject("Ukendt type"); return }
        guard let (from, end) = range(call) else { return }
        let predicate = HKQuery.predicateForSamples(withStart: from, end: end, options: [])
        let query = HKStatisticsCollectionQuery(quantityType: type, quantitySamplePredicate: predicate,
                                                options: .cumulativeSum, anchorDate: from,
                                                intervalComponents: DateComponents(day: 1))
        query.initialResultsHandler = { [weak self] _, results, error in
            guard let self = self else { return }
            if let error = error { call.reject(error.localizedDescription, nil, error); return }
            var days: [[String: Any]] = []
            results?.enumerateStatistics(from: from, to: end.addingTimeInterval(-1)) { stat, _ in
                if let v = stat.sumQuantity()?.doubleValue(for: unit) {
                    days.append(["date": self.dayKey(stat.startDate), "value": v])
                }
            }
            call.resolve(["days": days])
        }
        store.execute(query)
    }

    /// Raw samples: s/e = start/end (ms), v = category value or quantity in the type's unit.
    @objc func samples(_ call: CAPPluginCall) {
        guard let (type, unit) = sampleType(call.getString("type") ?? "") else { call.reject("Ukendt type"); return }
        guard let (from, end) = range(call) else { return }
        let predicate = HKQuery.predicateForSamples(withStart: from, end: end, options: [])
        let sort = NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: true)
        let query = HKSampleQuery(sampleType: type, predicate: predicate, limit: HKObjectQueryNoLimit,
                                  sortDescriptors: [sort]) { [weak self] _, samples, error in
            guard let self = self else { return }
            if let error = error { call.reject(error.localizedDescription, nil, error); return }
            let out: [[String: Any]] = (samples ?? []).map { sample in
                var o: [String: Any] = ["s": self.ms(sample.startDate), "e": self.ms(sample.endDate)]
                if let c = sample as? HKCategorySample {
                    o["v"] = c.value
                } else if let q = sample as? HKQuantitySample, let unit = unit {
                    o["v"] = q.quantity.doubleValue(for: unit)
                    if #available(iOS 18.0, *), q.quantityType == HKQuantityType(.appleSleepingBreathingDisturbances),
                       HKAppleSleepingBreathingDisturbancesClassification(classifying: q.quantity) == .elevated {
                        o["hi"] = true
                    }
                }
                // State of mind: v = valence (-1…1), k = 1 momentary emotion / 2 daily mood, l = HKStateOfMind.Label raw values
                if #available(iOS 18.0, *), let m = sample as? HKStateOfMind {
                    o["v"] = m.valence
                    o["k"] = m.kind.rawValue
                    o["l"] = m.labels.map { $0.rawValue }
                }
                if (sample.metadata?[HKMetadataKeyMenstrualCycleStart] as? NSNumber)?.boolValue == true { o["cs"] = true }
                self.source(sample, into: &o)
                return o
            }
            call.resolve(["samples": out])
        }
        store.execute(query)
    }

    /// Workouts mapped to the app's activity keys (ACT in index.html).
    @objc func workouts(_ call: CAPPluginCall) {
        guard let (from, end) = range(call) else { return }
        let predicate = HKQuery.predicateForSamples(withStart: from, end: end, options: [])
        let sort = NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: true)
        let query = HKSampleQuery(sampleType: .workoutType(), predicate: predicate, limit: HKObjectQueryNoLimit,
                                  sortDescriptors: [sort]) { [weak self] _, samples, error in
            guard let self = self else { return }
            if let error = error { call.reject(error.localizedDescription, nil, error); return }
            let out: [[String: Any]] = (samples ?? []).compactMap { $0 as? HKWorkout }.map { w in
                var o: [String: Any] = ["id": w.uuid.uuidString, "s": self.ms(w.startDate), "e": self.ms(w.endDate),
                                        "t": Self.activity(w.workoutActivityType),
                                        "r": Int(w.workoutActivityType.rawValue), "min": w.duration / 60]
                if let kcal = w.statistics(for: HKQuantityType(.activeEnergyBurned))?.sumQuantity() {
                    o["kcal"] = kcal.doubleValue(for: .kilocalorie())
                }
                for id in [HKQuantityTypeIdentifier.distanceWalkingRunning, .distanceCycling, .distanceSwimming] {
                    if let km = w.statistics(for: HKQuantityType(id))?.sumQuantity() {
                        o["km"] = km.doubleValue(for: .meterUnit(with: .kilo))
                        break
                    }
                }
                if let hr = w.statistics(for: HKQuantityType(.heartRate)) {
                    if let avg = hr.averageQuantity() { o["hr"] = avg.doubleValue(for: self.bpm) }
                    if let max = hr.maximumQuantity() { o["hrmax"] = max.doubleValue(for: self.bpm) }
                }
                if let up = w.metadata?[HKMetadataKeyElevationAscended] as? HKQuantity {
                    o["elev"] = up.doubleValue(for: .meter())
                }
                if (w.metadata?[HKMetadataKeyIndoorWorkout] as? NSNumber)?.boolValue == true { o["indoor"] = true }
                self.source(w, into: &o)
                return o
            }
            call.resolve(["workouts": out])
        }
        store.execute(query)
    }

    /// Symptoms per day: k = HK_SYM key, v = 1 mild/present, 2 moderate, 3 severe. "Not present" is left out.
    /// Appetite changes come back as k = "appetiteLow" or "appetiteHigh".
    @objc func symptoms(_ call: CAPPluginCall) {
        guard let (from, end) = range(call) else { return }
        let predicate = HKQuery.predicateForSamples(withStart: from, end: end, options: [])
        let group = DispatchGroup(), lock = NSLock()
        var out: [[String: Any]] = []
        for (key, id) in Self.symptomTypes {
            group.enter()
            let query = HKSampleQuery(sampleType: HKCategoryType(id), predicate: predicate, limit: HKObjectQueryNoLimit,
                                      sortDescriptors: nil) { [weak self] _, samples, _ in
                defer { group.leave() }
                guard let self = self else { return }
                let rows: [[String: Any]] = (samples ?? []).compactMap { $0 as? HKCategorySample }.compactMap { c in
                    var k = key, v: Int
                    switch id {
                    case .moodChanges, .sleepChanges: v = c.value == HKCategoryValuePresence.present.rawValue ? 1 : 0
                    case .appetiteChanges:
                        switch HKCategoryValueAppetiteChanges(rawValue: c.value) {
                        case .decreased: k = "appetiteLow"; v = 1
                        case .increased: k = "appetiteHigh"; v = 1
                        default: v = 0
                        }
                    default:
                        switch HKCategoryValueSeverity(rawValue: c.value) {
                        case .notPresent: v = 0
                        case .moderate: v = 2
                        case .severe: v = 3
                        default: v = 1
                        }
                    }
                    guard v > 0 else { return nil }
                    return ["k": k, "s": self.ms(c.startDate), "e": self.ms(c.endDate), "v": v]
                }
                lock.lock(); out.append(contentsOf: rows); lock.unlock()
            }
            store.execute(query)
        }
        group.notify(queue: .global()) { call.resolve(["symptoms": out]) }
    }

    /// Activity rings per day as the Fitness app shows them. mode = "kcal" or "min" (Move in minutes).
    @objc func activity(_ call: CAPPluginCall) {
        guard let (from, end) = range(call) else { return }
        let cal = calendar
        var start = cal.dateComponents([.era, .year, .month, .day], from: from)
        var last = cal.dateComponents([.era, .year, .month, .day], from: end.addingTimeInterval(-1))
        start.calendar = cal
        last.calendar = cal
        let predicate = HKQuery.predicate(forActivitySummariesBetweenStart: start, end: last)
        let query = HKActivitySummaryQuery(predicate: predicate) { [weak self] _, summaries, error in
            guard let self = self else { return }
            if let error = error { call.reject(error.localizedDescription, nil, error); return }
            let out: [[String: Any]] = (summaries ?? []).compactMap { s in
                guard let date = cal.date(from: s.dateComponents(for: cal)) else { return nil }
                var o: [String: Any] = ["date": self.dayKey(date)]
                if s.activityMoveMode == .appleMoveTime {
                    o["mode"] = "min"
                    o["move"] = s.appleMoveTime.doubleValue(for: .minute())
                    o["moveGoal"] = s.appleMoveTimeGoal.doubleValue(for: .minute())
                } else {
                    o["mode"] = "kcal"
                    o["move"] = s.activeEnergyBurned.doubleValue(for: .kilocalorie())
                    o["moveGoal"] = s.activeEnergyBurnedGoal.doubleValue(for: .kilocalorie())
                }
                o["ex"] = s.appleExerciseTime.doubleValue(for: .minute())
                if let g = s.exerciseTimeGoal { o["exGoal"] = g.doubleValue(for: .minute()) }
                o["stand"] = s.appleStandHours.doubleValue(for: .count())
                if let g = s.standHoursGoal { o["standGoal"] = g.doubleValue(for: .count()) }
                return o
            }
            call.resolve(["days": out])
        }
        store.execute(query)
    }

    /// Heart rate summaries for time windows (nights, workouts) so raw all-day heart rate never leaves the phone.
    /// w = flat [start, end, start, end, …] in ms. zones = optional lower bounds in bpm for zones 2–5.
    /// Returns one entry per window: min/avg/max of 1-minute averages and z = minutes in zones 1–5 (empty if no data).
    @objc func hrStats(_ call: CAPPluginCall) {
        let w = call.getArray("w", Double.self) ?? [], zones = call.getArray("zones", Double.self) ?? []
        let count = w.count / 2
        guard count > 0 else { call.resolve(["stats": []]); return }
        let group = DispatchGroup(), lock = NSLock()
        var out = [[String: Any]](repeating: [:], count: count)
        for i in 0..<count {
            let from = Date(timeIntervalSince1970: w[2 * i] / 1000), end = Date(timeIntervalSince1970: w[2 * i + 1] / 1000)
            guard from < end else { continue }
            group.enter()
            let predicate = HKQuery.predicateForSamples(withStart: from, end: end, options: [])
            let query = HKStatisticsCollectionQuery(quantityType: HKQuantityType(.heartRate), quantitySamplePredicate: predicate,
                                                    options: .discreteAverage, anchorDate: from,
                                                    intervalComponents: DateComponents(minute: 1))
            query.initialResultsHandler = { [weak self] _, results, _ in
                defer { group.leave() }
                guard let self = self, let results = results else { return }
                var lo = Double.infinity, hi = 0.0, sum = 0.0, n = 0.0, z = [Double](repeating: 0, count: 5)
                results.enumerateStatistics(from: from, to: end) { stat, _ in
                    guard let v = stat.averageQuantity()?.doubleValue(for: self.bpm) else { return }
                    lo = min(lo, v); hi = max(hi, v); sum += v; n += 1
                    if zones.count == 4 { z[zones.filter { v >= $0 }.count] += 1 }
                }
                guard n > 0 else { return }
                var o: [String: Any] = ["min": lo, "avg": sum / n, "max": hi, "n": n]
                if zones.count == 4 { o["z"] = z }
                lock.lock(); out[i] = o; lock.unlock()
            }
            store.execute(query)
        }
        group.notify(queue: .global()) { call.resolve(["stats": out]) }
    }

    static func activity(_ type: HKWorkoutActivityType) -> String {
        switch type {
        case .walking, .hiking: return "walk"
        case .running: return "run"
        case .cycling, .handCycling: return "bike"
        case .rowing, .paddleSports: return "row"
        case .swimming, .waterFitness: return "swim"
        case .socialDance, .cardioDance, .barre: return "dance"
        case .yoga, .pilates, .mindAndBody, .flexibility, .taiChi, .cooldown, .preparationAndRecovery: return "yoga"
        case .traditionalStrengthTraining, .functionalStrengthTraining, .coreTraining, .crossTraining: return "str"
        default: return "other"
        }
    }

    // MARK: App data

    /// localStorage in a web view can be cleared by iOS when the phone is short on space, so the app keeps a copy here.
    private var stateURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("minuge-state.json")
    }

    @objc func saveState(_ call: CAPPluginCall) {
        guard let json = call.getString("json") else { call.reject("json mangler"); return }
        io.async {
            do {
                try json.write(to: self.stateURL, atomically: true, encoding: .utf8)
                call.resolve()
            } catch {
                call.reject(error.localizedDescription, nil, error)
            }
        }
    }

    @objc func loadState(_ call: CAPPluginCall) {
        io.async {
            if let json = try? String(contentsOf: self.stateURL, encoding: .utf8) {
                call.resolve(["json": json])
            } else {
                call.resolve([:])
            }
        }
    }

    /// The web view cannot download files, so backups go through the share sheet (Save to Files, AirDrop, Mail …).
    @objc func shareBackup(_ call: CAPPluginCall) {
        guard let json = call.getString("json") else { call.reject("json mangler"); return }
        let name = (call.getString("name") ?? "min-uge-backup.json").replacingOccurrences(of: "/", with: "-")
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        do {
            try json.write(to: url, atomically: true, encoding: .utf8)
        } catch {
            call.reject(error.localizedDescription, nil, error)
            return
        }
        DispatchQueue.main.async {
            guard let vc = self.bridge?.viewController else { call.reject("Ingen visning"); return }
            let sheet = UIActivityViewController(activityItems: [url], applicationActivities: nil)
            if let pop = sheet.popoverPresentationController {
                pop.sourceView = vc.view
                pop.sourceRect = CGRect(x: vc.view.bounds.midX, y: vc.view.bounds.midY, width: 0, height: 0)
                pop.permittedArrowDirections = []
            }
            sheet.completionWithItemsHandler = { _, completed, _, error in
                try? FileManager.default.removeItem(at: url)
                if let error = error { call.reject(error.localizedDescription, nil, error); return }
                call.resolve(["completed": completed])
            }
            vc.present(sheet, animated: true)
        }
    }

    // MARK: Food photo

    /// Info.plist 'MinUgeCloudAI' lets Apple's Private Cloud Compute do the guessing. Only turn it on once Apple has
    /// granted the app the com.apple.developer.private-cloud-compute entitlement (see iphone/README.md).
    private var cloudAI: Bool { Bundle.main.object(forInfoDictionaryKey: "MinUgeCloudAI") as? Bool ?? false }

    /// model 'device' / 'cloud' when Apple Intelligence is ready. Otherwise model 'vision' (foodLabels), with 'reason'
    /// telling index.html why Apple Intelligence can't be used yet and 'free' the free storage in bytes, since iOS
    /// only downloads the Apple Intelligence model when there is room for it.
    @objc func foodAiStatus(_ call: CAPPluginCall) {
        var status: [String: Any] = ["available": false, "reason": "oldIOS"]
        if #available(iOS 27.0, *) { status = FoodGuesser(cloud: cloudAI).status }
        if status["available"] as? Bool != true {
            status["available"] = true
            status["model"] = "vision"
            let home = URL(fileURLWithPath: NSHomeDirectory())
            if let free = try? home.resourceValues(forKeys: [.volumeAvailableCapacityKey]).volumeAvailableCapacity {
                status["free"] = free
            }
        }
        call.resolve(status)
    }

    /// Apple's built-in image classification for phones where Apple Intelligence isn't ready. 'image' is a base64 JPEG.
    /// Returns Vision's English labels with confidence 0–1; index.html turns the food labels into Danish foods.
    @objc func foodLabels(_ call: CAPPluginCall) {
        guard let b64 = call.getString("image"), let data = Data(base64Encoded: b64),
              let src = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(src, 0, nil) else {
            call.reject("Billedet kunne ikke læses")
            return
        }
        DispatchQueue.global(qos: .userInitiated).async {
            let request = VNClassifyImageRequest()
            do {
                try VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
            } catch {
                call.reject("Billedgenkendelsen virkede ikke – prøv igen.", "VISION", error)
                return
            }
            let labels = (request.results ?? []).filter { $0.confidence >= 0.05 }.prefix(40)
            call.resolve(["labels": labels.map { ["id": $0.identifier, "c": Double($0.confidence)] }])
        }
    }

    /// 'image' is a base64 JPEG. 'cloud' must be true for Private Cloud Compute to be used, so the text index.html
    /// shows ("på din iPhone" / "hos Apple") never promises less than what happens.
    /// Each item has name, emoji, g (grams) and kcal, p, c, fat, fib for the whole amount.
    @objc func guessFood(_ call: CAPPluginCall) {
        guard #available(iOS 27.0, *) else { call.reject("Kræver iOS 27 med Apple Intelligence", "UNAVAILABLE"); return }
        guard let b64 = call.getString("image"), let data = Data(base64Encoded: b64),
              let src = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(src, 0, nil) else {
            call.reject("Billedet kunne ikke læses")
            return
        }
        let guesser = FoodGuesser(cloud: cloudAI && (call.getBool("cloud") ?? false))
        Task {
            do {
                let (meal, model) = try await guesser.guess(image)
                call.resolve(["model": model, "items": meal.items.map { f -> [String: Any] in
                    ["name": f.name, "emoji": f.emoji, "g": f.g, "kcal": f.kcal, "p": f.p, "c": f.c, "fat": f.fat, "fib": f.fib]
                }])
            } catch {
                call.reject(FoodGuesser.message(error), "AI", error)
            }
        }
    }

    // MARK: Speech

    /// One listening session at a time. These are only touched on the main queue.
    private var speechCall: CAPPluginCall?
    private var speechTask: SFSpeechRecognitionTask?
    private var speechRequest: SFSpeechAudioBufferRecognitionRequest?
    private var speechAudio: AVAudioEngine?
    private var speechText = ""
    private var speechEarlier = ""

    /// Turns what the user says into text for the add-food search field. JS: Capacitor.nativeCallback('MinUge', 'listen', {}, cb).
    /// Sends {state: 'listening', onDevice} when the microphone is on, {text, final: false} while the user talks and ends with
    /// {text, final: true} – after listenStop, when the recogniser decides the speech is over, or with text '' when nothing was heard.
    /// Rejects with code DENIED (speech recognition not allowed), MIC (microphone not allowed) or UNAVAILABLE.
    /// Recognition stays on the phone when iOS supports Danish on the device; otherwise Apple's servers do it, as with dictation.
    @objc func listen(_ call: CAPPluginCall) {
        call.keepAlive = true
        SFSpeechRecognizer.requestAuthorization { status in
            guard status == .authorized else {
                self.speechFail(call, "Appen må ikke bruge talegenkendelse. Slå det til i Indstillinger → Min uge.", "DENIED")
                return
            }
            self.micPermission { ok in
                guard ok else {
                    self.speechFail(call, "Appen må ikke bruge mikrofonen. Slå det til i Indstillinger → Min uge.", "MIC")
                    return
                }
                DispatchQueue.main.async { self.speechStart(call) }
            }
        }
    }

    /// Stops listening. The text heard so far arrives as the final result of listen. 'cancel' throws it away instead.
    @objc func listenStop(_ call: CAPPluginCall) {
        let cancel = call.getBool("cancel") ?? false
        DispatchQueue.main.async {
            if let current = self.speechCall {
                if cancel {
                    self.speechDone(current, text: "")
                } else {
                    // Stop the microphone and let the recogniser finish the last words; finish anyway if it takes too long.
                    self.speechStopAudio()
                    self.speechRequest?.endAudio()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                        if self.speechCall === current { self.speechDone(current, text: self.speechText) }
                    }
                }
            }
            call.resolve()
        }
    }

    private func micPermission(_ done: @escaping (Bool) -> Void) {
        if #available(iOS 17.0, *) {
            AVAudioApplication.requestRecordPermission(completionHandler: done)
        } else {
            AVAudioSession.sharedInstance().requestRecordPermission(done)
        }
    }

    private func speechStart(_ call: CAPPluginCall) {
        if let old = speechCall { speechDone(old, text: "") }
        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "da-DK")), recognizer.isAvailable else {
            speechFail(call, "Talegenkendelsen er ikke klar lige nu – tjek nettet og prøv igen.", "UNAVAILABLE")
            return
        }
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.taskHint = .dictation
        request.addsPunctuation = true
        let onDevice = recognizer.supportsOnDeviceRecognition
        if onDevice { request.requiresOnDeviceRecognition = true }

        let audio = AVAudioEngine()
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement, options: .duckOthers)
            try session.setActive(true, options: .notifyOthersOnDeactivation)
            let input = audio.inputNode
            let format = input.outputFormat(forBus: 0)
            guard format.sampleRate > 0, format.channelCount > 0 else { throw NSError(domain: "MinUge", code: 1) }
            input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in request.append(buffer) }
            audio.prepare()
            try audio.start()
        } catch {
            audio.inputNode.removeTap(onBus: 0)
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            speechFail(call, "Mikrofonen kunne ikke startes – prøv igen.", "UNAVAILABLE", error)
            return
        }

        speechCall = call
        speechRequest = request
        speechAudio = audio
        speechText = ""
        speechEarlier = ""
        speechTask = recognizer.recognitionTask(with: request) { [weak self] result, error in
            DispatchQueue.main.async {
                guard let self = self, self.speechCall === call else { return }
                if let result = result {
                    // After a pause iOS may start a new transcription. Keep what was said before it, unless the new one still contains it.
                    let text = result.bestTranscription.formattedString
                    let bare = { (s: String) in s.lowercased().filter { $0.isLetter || $0.isNumber } }
                    if !self.speechEarlier.isEmpty && bare(text).hasPrefix(bare(self.speechEarlier)) { self.speechEarlier = "" }
                    self.speechText = [self.speechEarlier, text].filter { !$0.isEmpty }.joined(separator: " ")
                    if result.speechRecognitionMetadata != nil && !result.isFinal { self.speechEarlier = self.speechText }
                    if result.isFinal { self.speechDone(call, text: self.speechText); return }
                    call.resolve(["text": self.speechText, "final": false])
                }
                guard let error = error else { return }
                // 1110: nothing was said. 203, 216 and 301: the recogniser was stopped or cancelled.
                let quiet = (error as NSError).domain == "kAFAssistantErrorDomain" && [203, 216, 301, 1110].contains((error as NSError).code)
                if quiet || !self.speechText.isEmpty {
                    self.speechDone(call, text: self.speechText)
                } else {
                    self.speechFail(call, "Talegenkendelsen virkede ikke – prøv igen.", "UNAVAILABLE", error)
                }
            }
        }
        call.resolve(["state": "listening", "onDevice": onDevice])
    }

    private func speechDone(_ call: CAPPluginCall, text: String) {
        if speechCall === call { speechCleanup() }
        call.keepAlive = false
        call.resolve(["text": text, "final": true])
        bridge?.releaseCall(call)
    }

    private func speechFail(_ call: CAPPluginCall, _ message: String, _ code: String, _ error: Error? = nil) {
        DispatchQueue.main.async {
            if self.speechCall === call { self.speechCleanup() }
            call.keepAlive = false
            call.reject(message, code, error)
            self.bridge?.releaseCall(call)
        }
    }

    private func speechStopAudio() {
        guard let audio = speechAudio else { return }
        audio.stop()
        audio.inputNode.removeTap(onBus: 0)
        speechAudio = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func speechCleanup() {
        speechCall = nil
        speechStopAudio()
        speechTask?.cancel()
        speechTask = nil
        speechRequest = nil
        speechText = ""
        speechEarlier = ""
    }
}

// MARK: - Food photo (Apple Intelligence)

@available(iOS 27.0, *)
@Generable
struct FoodGuess {
    @Guide(description: "Kort dansk navn på madvaren eller drikken, fx Rugbrød, Kartofler eller Frikadeller")
    var name: String
    @Guide(description: "Én emoji, der passer til madvaren")
    var emoji: String
    @Guide(description: "Skønnet mængde i gram")
    var g: Int
    @Guide(description: "Kalorier for hele mængden")
    var kcal: Int
    @Guide(description: "Protein i gram for hele mængden")
    var p: Double
    @Guide(description: "Kulhydrat i gram for hele mængden")
    var c: Double
    @Guide(description: "Fedt i gram for hele mængden")
    var fat: Double
    @Guide(description: "Kostfibre i gram for hele mængden")
    var fib: Double
}

@available(iOS 27.0, *)
@Generable
struct MealGuess {
    @Guide(description: "Hver madvare og drik på billedet. Tom, hvis der ikke er mad.", .maximumCount(12))
    var items: [FoodGuess]
}

/// Uses Private Cloud Compute when it is turned on and reachable, otherwise the model on the phone.
@available(iOS 27.0, *)
struct FoodGuesser {
    let cloud: Bool

    static let instructions = """
        Du er en dansk ernæringsekspert. Du ser på billeder af måltider, finder hver madvare og drik og vurderer \
        mængden i gram ud fra tallerkenens, bestikkets og madens størrelse. Brug korte danske navne som i en \
        madvaretabel, fx "Rugbrød", "Kartofler, kogte" eller "Frikadeller", og danske næringsværdier.
        """

    private var device: SystemLanguageModel { .default }

    private var deviceReady: Bool {
        guard case .available = device.availability else { return false }
        return device.capabilities.contains(.vision)
    }

    private var pcc: PrivateCloudComputeLanguageModel? {
        guard cloud else { return nil }
        let model = PrivateCloudComputeLanguageModel()
        guard case .available = model.availability, model.capabilities.contains(.vision) else { return nil }
        return model
    }

    var status: [String: Any] {
        if pcc != nil { return ["available": true, "model": "cloud"] }
        switch device.availability {
        case .available:
            if device.capabilities.contains(.vision) { return ["available": true, "model": "device"] }
            return ["available": false, "reason": "noVision"]
        case .unavailable(let why):
            switch why {
            case .deviceNotEligible: return ["available": false, "reason": "deviceNotEligible"]
            case .appleIntelligenceNotEnabled: return ["available": false, "reason": "appleIntelligenceNotEnabled"]
            case .modelNotReady: return ["available": false, "reason": "modelNotReady"]
            @unknown default: return ["available": false, "reason": "unknown"]
            }
        }
    }

    func guess(_ image: CGImage) async throws -> (MealGuess, String) {
        if let pcc {
            do {
                return (try await ask(pcc, image), "cloud")
            } catch is PrivateCloudComputeLanguageModel.Error where deviceReady {
                // No network, quota used up or service down: the phone takes over.
            }
        }
        return (try await ask(device, image), "device")
    }

    private func ask(_ model: some LanguageModel, _ image: CGImage) async throws -> MealGuess {
        let session = LanguageModelSession(model: model, instructions: Self.instructions)
        return try await session.respond(generating: MealGuess.self, options: GenerationOptions(temperature: 0.2)) {
            "Hvad er der på billedet? Find hver madvare og drik, og vurdér mængden."
            Attachment(image)
        }.content
    }

    static func message(_ error: Error) -> String {
        if let e = error as? LanguageModelError {
            switch e {
            case .guardrailViolation, .refusal:
                return "Apple Intelligence vil ikke gætte på dette billede. Søg eller skriv maden i stedet."
            case .contextSizeExceeded: return "Der var for meget på billedet – prøv med kun tallerkenen."
            case .rateLimited: return "Apple Intelligence har travlt lige nu – prøv igen om lidt."
            case .timeout: return "Det tog for lang tid – prøv igen."
            case .unsupportedLanguageOrLocale: return "Apple Intelligence kan ikke dansk på denne telefon endnu."
            default: break
            }
        }
        if let e = error as? SystemLanguageModel.Error, case .assetsUnavailable = e {
            return "Apple Intelligence bliver gjort klar på telefonen – prøv igen senere."
        }
        if let e = error as? PrivateCloudComputeLanguageModel.Error {
            switch e {
            case .networkFailure: return "Ingen forbindelse – prøv igen."
            case .quotaLimitReached: return "Du har brugt dine gæt for nu – prøv igen senere."
            case .serviceUnavailable: return "Apple svarer ikke lige nu – prøv igen senere."
            @unknown default: break
            }
        }
        return "Kunne ikke gætte maden (\(error.localizedDescription))."
    }
}

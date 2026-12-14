import Foundation
import UIKit
import HealthKit
import Capacitor

/// Capacitor only registers plugins from npm packages by itself, so the app's own plugin is registered here.
class MinUgeBridgeViewController: CAPBridgeViewController {
    override open func capacitorDidLoad() {
        bridge?.registerPluginInstance(MinUgePlugin())
    }
}

/// Reads Apple Health (read-only) for index.html and keeps a file copy of the app's data.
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
        CAPPluginMethod(name: "saveState", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "loadState", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "shareBackup", returnType: CAPPluginReturnPromise)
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
        default: return nil
        }
    }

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
        default: return nil
        }
    }

    private var readTypes: Set<HKObjectType> {
        var types: Set<HKObjectType> = [HKObjectType.workoutType(), HKQuantityType(.heartRate),
                                        HKQuantityType(.distanceWalkingRunning), HKQuantityType(.distanceCycling),
                                        HKQuantityType(.distanceSwimming)]
        for name in ["steps", "active", "exercise"] { if let t = sumType(name) { types.insert(t.0) } }
        for name in ["sleep", "flow", "spot", "lh", "cm", "bbt", "wrist", "rhr", "hrv", "weight"] {
            if let t = sampleType(name) { types.insert(t.0) }
        }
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
                if let hr = w.statistics(for: HKQuantityType(.heartRate))?.averageQuantity() {
                    o["hr"] = hr.doubleValue(for: self.bpm)
                }
                self.source(w, into: &o)
                return o
            }
            call.resolve(["workouts": out])
        }
        store.execute(query)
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
}

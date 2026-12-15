import Foundation
import UIKit
import HealthKit
import ImageIO
import FoundationModels
import Capacitor

/// Capacitor only registers plugins from npm packages by itself, so the app's own plugin is registered here.
class MinUgeBridgeViewController: CAPBridgeViewController {
    override open func capacitorDidLoad() {
        bridge?.registerPluginInstance(MinUgePlugin())
    }
}

/// Reads Apple Health (read-only) for index.html, keeps a file copy of the app's data and guesses food on photos with Apple Intelligence.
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
        CAPPluginMethod(name: "shareBackup", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "foodAiStatus", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "guessFood", returnType: CAPPluginReturnPromise)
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

    // MARK: Food photo

    /// Info.plist 'MinUgeCloudAI' lets Apple's Private Cloud Compute do the guessing. Only turn it on once Apple has
    /// granted the app the com.apple.developer.private-cloud-compute entitlement (see iphone/README.md).
    private var cloudAI: Bool { Bundle.main.object(forInfoDictionaryKey: "MinUgeCloudAI") as? Bool ?? false }

    /// 'available' is false on phones without Apple Intelligence; 'reason' tells index.html why.
    @objc func foodAiStatus(_ call: CAPPluginCall) {
        guard #available(iOS 27.0, *) else { call.resolve(["available": false, "reason": "oldIOS"]); return }
        call.resolve(FoodGuesser(cloud: cloudAI).status)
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

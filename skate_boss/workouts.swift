//
//  workouts.swift
//  
//
//  Created by Bruce Schwartz on 4/10/23.
//

import Foundation
import HealthKit

final class WorkoutsModel: ObservableObject {
    @Published var iceTime = IceTime()
    @Published var initialized = false
    @Published var noData = false
    // why there's nothing to show yet, when Health can't be read
    @Published var problem: String? = nil

    private let healthStore = HKHealthStore()

    #if DEBUG
    // sample skates for App Store screenshots: evening games, and mornings on weekends
    static let demo = ProcessInfo.processInfo.arguments.contains("-demo")
    static func demoSkates(since: Date?) -> [Skate] {
        let calendar = Calendar.current
        let iceMinutes = [24, 31, 27, 22, 29, 18, 26, 33]
        let evenings = [(19, 15), (20, 30), (21, 45), (18, 40)]
        return (0..<80).compactMap { i -> Skate? in
            guard let day = calendar.date(byAdding: .day, value: -(1 + i * 17 / 10), to: Date()) else { return nil }
            let (hour, minute) = calendar.isDateInWeekend(day) ? (9, 10) : evenings[i % evenings.count]
            guard let start = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day) else { return nil }
            let length = TimeInterval((62 + i % 4 * 5) * 60)
            return Skate(start: start, end: start.addingTimeInterval(length), duration: length,
                         metadata: ["ShiftTimeIceSeconds": iceMinutes[i % iceMinutes.count] * 60])
        }
        .filter { $0.start >= since ?? .distantPast }
    }
    #endif

    // only the newest count is shown, in case an older one finishes late
    private var request = 0

    // counting: picks the skates to count, such as the ones in one pair
    func getWorkouts(since: Date?, counting: @escaping ([Skate]) -> [Skate]) {
        request += 1
        let request = request
        #if DEBUG
        if Self.demo {
            show(IceTime(skates: counting(Self.demoSkates(since: since))), noData: false, for: request)
            return
        }
        #endif

        guard HKHealthStore.isHealthDataAvailable() else {
            fail(for: request, "Apple Health isn't available on this device.")
            return
        }

        let workoutType = HKObjectType.workoutType()
        healthStore.requestAuthorization(toShare: [], read: [workoutType]) { (success, error) in
            if !success {
                print("Health authorization failed: \(error?.localizedDescription ?? "Unknown error")")
                // Don't Allow was tapped, or iOS couldn't show the question
                self.fail(for: request, """
                    Skate Boss needs to read your workouts to add up your ice time.

                    To allow it, turn on Workouts in Settings → Privacy & Security → Health → Skate Boss.

                    Not listed there? Close Skate Boss and open it again.
                    """)
                return
            }
            self.queryHockey(since: since) { skates in
                guard let skates = skates else {
                    self.fail(for: request, "Skate Boss couldn't read your workouts from Apple Health.")
                    return
                }
                if skates.isEmpty {
                    self.checkForAnyWorkouts(for: request)
                }
                else {
                    self.show(IceTime(skates: counting(skates)), noData: false, for: request)
                }
            }
        }
    }

    // The skates since another date, without changing what's shown; nil if Health can't say
    func skates(since: Date) async -> [Skate]? {
        #if DEBUG
        if Self.demo { return Self.demoSkates(since: since) }
        #endif
        return await withCheckedContinuation { continuation in
            queryHockey(since: since) { continuation.resume(returning: $0) }
        }
    }

    // Skates that started after the sharpening. Health picks out the hockey, so other
    // workouts never crowd it out.
    private func queryHockey(since: Date?, completion: @escaping ([Skate]?) -> Void) {
        var predicates = [HKQuery.predicateForWorkouts(with: .hockey)]
        if let since = since {
            predicates.append(HKQuery.predicateForSamples(withStart: since, end: nil, options: .strictStartDate))
        }
        let query = HKSampleQuery(sampleType: HKObjectType.workoutType(),
                                  predicate: NSCompoundPredicate(andPredicateWithSubpredicates: predicates),
                                  limit: HKObjectQueryNoLimit,
                                  sortDescriptors: nil) { (_, samples, error) in
            guard let workouts = samples as? [HKWorkout] else {
                print("Error retrieving workouts: \(error?.localizedDescription ?? "Unknown error")")
                completion(nil)
                return
            }
            completion(workouts.map {
                Skate(start: $0.startDate, end: $0.endDate, duration: $0.duration, metadata: $0.metadata ?? [:])
            })
        }
        healthStore.execute(query)
    }

    // No hockey: is that a fresh sharpening, or can't we see any workouts at all?
    // (Health doesn't say when permission to read was refused; it just finds nothing.)
    private func checkForAnyWorkouts(for request: Int) {
        let query = HKSampleQuery(sampleType: HKObjectType.workoutType(), predicate: nil, limit: 1,
                                  sortDescriptors: nil) { (_, samples, _) in
            self.show(IceTime(), noData: samples?.isEmpty ?? false, for: request)
        }
        healthStore.execute(query)
    }

    private func show(_ iceTime: IceTime, noData: Bool, for request: Int) {
        DispatchQueue.main.async {
            guard request == self.request else { return }
            self.iceTime = iceTime
            self.noData = noData
            self.problem = nil
            self.initialized = true
        }
    }

    private func fail(for request: Int, _ message: String) {
        DispatchQueue.main.async {
            guard request == self.request else { return }
            self.problem = message
        }
    }

}

extension HKWorkoutActivityType {

    /*
     Simple mapping of available workout types to a human readable name.
     According to GPT this should be avialble as the .name of an activity type
     */
    var name: String {
        switch self {
        case .americanFootball:             return "American Football"
        case .archery:                      return "Archery"
        case .australianFootball:           return "Australian Football"
        case .badminton:                    return "Badminton"
        case .baseball:                     return "Baseball"
        case .basketball:                   return "Basketball"
        case .bowling:                      return "Bowling"
        case .boxing:                       return "Boxing"
        case .climbing:                     return "Climbing"
        case .crossTraining:                return "Cross Training"
        case .curling:                      return "Curling"
        case .cycling:                      return "Cycling"
        case .dance:                        return "Dance"
        case .danceInspiredTraining:        return "Dance Inspired Training"
        case .elliptical:                   return "Elliptical"
        case .equestrianSports:             return "Equestrian Sports"
        case .fencing:                      return "Fencing"
        case .fishing:                      return "Fishing"
        case .functionalStrengthTraining:   return "Functional Strength Training"
        case .golf:                         return "Golf"
        case .gymnastics:                   return "Gymnastics"
        case .handball:                     return "Handball"
        case .hiking:                       return "Hiking"
        case .hockey:                       return "Hockey"
        case .hunting:                      return "Hunting"
        case .lacrosse:                     return "Lacrosse"
        case .martialArts:                  return "Martial Arts"
        case .mindAndBody:                  return "Mind and Body"
        case .mixedMetabolicCardioTraining: return "Mixed Metabolic Cardio Training"
        case .paddleSports:                 return "Paddle Sports"
        case .play:                         return "Play"
        case .preparationAndRecovery:       return "Preparation and Recovery"
        case .racquetball:                  return "Racquetball"
        case .rowing:                       return "Rowing"
        case .rugby:                        return "Rugby"
        case .running:                      return "Running"
        case .sailing:                      return "Sailing"
        case .skatingSports:                return "Skating Sports"
        case .snowSports:                   return "Snow Sports"
        case .soccer:                       return "Soccer"
        case .softball:                     return "Softball"
        case .squash:                       return "Squash"
        case .stairClimbing:                return "Stair Climbing"
        case .surfingSports:                return "Surfing Sports"
        case .swimming:                     return "Swimming"
        case .tableTennis:                  return "Table Tennis"
        case .tennis:                       return "Tennis"
        case .trackAndField:                return "Track and Field"
        case .traditionalStrengthTraining:  return "Traditional Strength Training"
        case .volleyball:                   return "Volleyball"
        case .walking:                      return "Walking"
        case .waterFitness:                 return "Water Fitness"
        case .waterPolo:                    return "Water Polo"
        case .waterSports:                  return "Water Sports"
        case .wrestling:                    return "Wrestling"
        case .yoga:                         return "Yoga"

        // iOS 10
        case .barre:                        return "Barre"
        case .coreTraining:                 return "Core Training"
        case .crossCountrySkiing:           return "Cross Country Skiing"
        case .downhillSkiing:               return "Downhill Skiing"
        case .flexibility:                  return "Flexibility"
        case .highIntensityIntervalTraining:    return "High Intensity Interval Training"
        case .jumpRope:                     return "Jump Rope"
        case .kickboxing:                   return "Kickboxing"
        case .pilates:                      return "Pilates"
        case .snowboarding:                 return "Snowboarding"
        case .stairs:                       return "Stairs"
        case .stepTraining:                 return "Step Training"
        case .wheelchairWalkPace:           return "Wheelchair Walk Pace"
        case .wheelchairRunPace:            return "Wheelchair Run Pace"

        // iOS 11
        case .taiChi:                       return "Tai Chi"
        case .mixedCardio:                  return "Mixed Cardio"
        case .handCycling:                  return "Hand Cycling"

        // iOS 13
        case .discSports:                   return "Disc Sports"
        case .fitnessGaming:                return "Fitness Gaming"

        // Catch-all
        default:                            return "Other"
        }
    }

}




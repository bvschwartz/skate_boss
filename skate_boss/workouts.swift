//
//  workouts.swift
//  
//
//  Created by Bruce Schwartz on 4/10/23.
//

import Foundation
import HealthKit

final class WorkoutsModel: ObservableObject {
    @Published var numWorkouts: Int = 0
    @Published var workoutTotalSeconds: Int = 0
    @Published var initialized = false
    @Published var noData = false
    // why there's nothing to show yet, when Health can't be read
    @Published var problem: String? = nil

    private let healthStore = HKHealthStore()

    // "1 day, 3 hours, 20 minutes"
    var durationText: String {
        let formatter = DateComponentsFormatter()
        formatter.unitsStyle = .full
        formatter.allowedUnits = [.day, .hour, .minute]
        // whole minutes only, and no "0 days" in front
        let minutes = workoutTotalSeconds / 60
        return formatter.string(from: TimeInterval(minutes * 60)) ?? "\(minutes) minutes"
    }

    func update(since: Date?) {
        self.getWorkouts(since: since)
    }

    func getWorkouts(since: Date?) {
        #if DEBUG
        // sample numbers for App Store screenshots
        if ProcessInfo.processInfo.arguments.contains("-demo") {
            show(count: 14, seconds: 15 * 3600 + 40 * 60, noData: false)
            return
        }
        #endif

        guard HKHealthStore.isHealthDataAvailable() else {
            fail("Apple Health isn't available on this device.")
            return
        }

        let workoutType = HKObjectType.workoutType()
        healthStore.requestAuthorization(toShare: [], read: [workoutType]) { (success, error) in
            if !success {
                print("Health authorization failed: \(error?.localizedDescription ?? "Unknown error")")
                // Don't Allow was tapped, or iOS couldn't show the question
                self.fail("""
                    Skate Boss needs to read your workouts to add up your ice time.

                    To allow it, turn on Workouts in Settings → Privacy & Security → Health → Skate Boss.

                    Not listed there? Close Skate Boss and open it again.
                    """)
                return
            }
            self.queryHockey(since: since)
        }
    }

    // Health picks out the hockey, so other workouts never crowd it out
    private func queryHockey(since: Date?) {
        var predicates = [HKQuery.predicateForWorkouts(with: .hockey)]
        if let since = since {
            predicates.append(HKQuery.predicateForSamples(withStart: since, end: nil))
        }
        let query = HKSampleQuery(sampleType: HKObjectType.workoutType(),
                                  predicate: NSCompoundPredicate(andPredicateWithSubpredicates: predicates),
                                  limit: HKObjectQueryNoLimit,
                                  sortDescriptors: nil) { (_, samples, error) in
            guard let workouts = samples as? [HKWorkout] else {
                print("Error retrieving workouts: \(error?.localizedDescription ?? "Unknown error")")
                self.fail("Skate Boss couldn't read your workouts from Apple Health.")
                return
            }
            let seconds = Int(workouts.reduce(0) { $0 + $1.duration })
            if workouts.isEmpty {
                self.checkForAnyWorkouts()
            }
            else {
                self.show(count: workouts.count, seconds: seconds, noData: false)
            }
        }
        healthStore.execute(query)
    }

    // No hockey: is that a fresh sharpening, or can't we see any workouts at all?
    // (Health doesn't say when permission to read was refused; it just finds nothing.)
    private func checkForAnyWorkouts() {
        let query = HKSampleQuery(sampleType: HKObjectType.workoutType(), predicate: nil, limit: 1,
                                  sortDescriptors: nil) { (_, samples, _) in
            self.show(count: 0, seconds: 0, noData: samples?.isEmpty ?? false)
        }
        healthStore.execute(query)
    }

    private func show(count: Int, seconds: Int, noData: Bool) {
        DispatchQueue.main.async {
            self.numWorkouts = count
            self.workoutTotalSeconds = seconds
            self.noData = noData
            self.problem = nil
            self.initialized = true
        }
    }

    private func fail(_ message: String) {
        DispatchQueue.main.async {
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




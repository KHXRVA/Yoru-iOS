import Foundation
import CoreLocation

private let yoruRegionId = "yoru.region"
private let yoruRegionRadius: ClosedRange<Double> = 200.0 ... 1000.0

final class YoruLocationKeeper: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var isOn = false
    private var inBackground = false
    private var isUpdating = false

    override init() {
        super.init()
        self.manager.delegate = self
        self.manager.desiredAccuracy = kCLLocationAccuracyKilometer
        self.manager.distanceFilter = 500.0
        self.manager.pausesLocationUpdatesAutomatically = false
    }

    func update(isOn: Bool, inBackground: Bool) {
        self.isOn = isOn
        self.inBackground = inBackground
        self.apply()
    }

    private func apply() {
        let isAllowed = self.isOn && self.manager.authorizationStatus == .authorizedAlways
        let updates = isAllowed && self.inBackground
        if updates && !self.isUpdating {
            self.isUpdating = true
            self.manager.allowsBackgroundLocationUpdates = true
            self.manager.startUpdatingLocation()
        } else if !updates && self.isUpdating {
            self.isUpdating = false
            self.manager.stopUpdatingLocation()
            self.manager.allowsBackgroundLocationUpdates = false
        }
        if !isAllowed {
            self.removeRegion()
        }
    }

    private func removeRegion() {
        for region in self.manager.monitoredRegions where region.identifier == yoruRegionId {
            self.manager.stopMonitoring(for: region)
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        self.apply()
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard self.isUpdating, let location = locations.last, CLLocationManager.isMonitoringAvailable(for: CLCircularRegion.self) else {
            return
        }
        let region = CLCircularRegion(center: location.coordinate, radius: min(max(yoruRegionRadius.lowerBound, location.horizontalAccuracy), yoruRegionRadius.upperBound), identifier: yoruRegionId)
        region.notifyOnEntry = false
        region.notifyOnExit = true
        manager.startMonitoring(for: region)
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
    }
}

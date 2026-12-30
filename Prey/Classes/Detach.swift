//
//  Detach.swift
//  Prey
//
//  Created by Javier Cala Uribe on 28/06/16.
//  Copyright © 2016 Prey, Inc. All rights reserved.
//

import Foundation
import UIKit

class Detach: PreyAction, @unchecked Sendable {
    // MARK: Functions

    /// Prey command
    override func start() {
        PreyLogger("Detach device")

        DispatchQueue.main.async {
            self.isActive = true

            // Update ViewController and reset PreyConfig value
            self.detachDevice()

            self.isActive = false
            // Remove detach action
            PreyModule.sharedInstance.checkStatus(self)
        }
    }

    /// Update ViewController and reset PreyConfig value
    func detachDevice() {
        // check when report active
        PreyConfig.sharedInstance.resetValues()

        // Fix: Check app state on main thread to avoid Main Thread Checker warning
        var isAppInBackground = false
        if Thread.isMainThread {
            isAppInBackground = UIApplication.shared.applicationState == .background
        } else {
            DispatchQueue.main.sync {
                isAppInBackground = UIApplication.shared.applicationState == .background
            }
        }

        guard !isAppInBackground else {
            PreyLogger("App in background")
            return
        }

        guard let delegate = UIApplication.shared.delegate else {
            PreyLogger("error with UIApplication delegate")
            return
        }

        guard let appWindow = delegate.window as? UIWindow else {
            PreyLogger("error with sharedApplication")
            return
        }

        (appWindow.rootViewController as? UINavigationController)?.setViewControllers([HomeVC()], animated: false)
    }
}

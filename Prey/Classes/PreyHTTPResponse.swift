//
//  PreyHTTPResponse.swift
//  Prey
//
//  Created by Javier Cala Uribe on 4/05/16.
//  Modified by Patricio Jofré on 04/08/2025.
//  Copyright © 2016 Prey, Inc. All rights reserved.
//

import Foundation
import UIKit

/// Prey Request Tpype
enum RequestType {
    case getToken, logIn, addDevice, deleteDevice, actionDevice, dataSend, statusDevice, infoDevice, settings
}

class PreyHTTPResponse {
    // MARK: Functions

    /// Check Response from Server
    class func checkResponse(_ requestType: RequestType, preyAction: PreyAction?, onCompletion: @escaping (_ isSuccess: Bool) -> Void) -> (Data?, URLResponse?, Error?) -> Void {
        return { data, response, error in
            // Check error with URLSession request
            guard error == nil else {
                callResponseWith(requestType, isResponseSuccess: false, withAction: preyAction, withData: data, withError: error, statusCode: nil, onCompletion: onCompletion)
                return
            }

            // PreyLogger("PreyResponse: data:\(data) \nresponse:\(response) \nerror:\(error)")
            // PreyLogger("PreyData:"+String(decoding: data!, as: UTF8.self))

            let httpURLResponse = response as! HTTPURLResponse
            let code = httpURLResponse.statusCode
            let success = (200 ... 299 ~= code) ? true : false

            callResponseWith(requestType, isResponseSuccess: success, withAction: preyAction, withData: data, withError: error, statusCode: code, onCompletion: onCompletion)
        }
    }

    /// Check Request Type
    class func callResponseWith(_ requestType: RequestType, isResponseSuccess: Bool, withAction action: PreyAction?, withData data: Data?, withError error: Error?, statusCode code: Int?, onCompletion: (_ isSuccess: Bool) -> Void) {
        switch requestType {
        case .getToken:
            checkToken(isResponseSuccess, withData: data, withError: error, statusCode: code)

        case .logIn:
            checkLogIn(isResponseSuccess, withData: data, withError: error, statusCode: code)

        case .addDevice:
            checkAddDevice(isResponseSuccess, withData: data, withError: error, statusCode: code)

        case .deleteDevice:
            checkDeleteDevice(isResponseSuccess, withData: data, withError: error, statusCode: code)

        case .actionDevice:
            checkActionDevice(isResponseSuccess, withData: data, withError: error, statusCode: code)

        case .dataSend:
            checkDataSend(isResponseSuccess, withAction: action, withData: data, withError: error, statusCode: code)

        case .statusDevice:
            checkStatusDevice(isResponseSuccess, withAction: action, withData: data, withError: error, statusCode: code)

        case .settings:
            settings(isResponseSuccess, withAction: action, withData: data, withError: error, statusCode: code)

        case .infoDevice:
            let out = checkInfoDevice(isResponseSuccess, withAction: action, withData: data, withError: error, statusCode: code)
            onCompletion(out)
            return
        }

        onCompletion(isResponseSuccess)
    }

    /// Check Get Token response
    class func checkToken(_ isSuccess: Bool, withData data: Data?, withError error: Error?, statusCode: Int?) {
        guard isSuccess else {
            showErrorLogIn(error, statusCode: statusCode, data: data)
            return
        }

        do {
            guard let dataResponse = data else {
                return
            }
            let jsonObject = try JSONSerialization.jsonObject(with: dataResponse, options: JSONSerialization.ReadingOptions.mutableContainers) as! NSDictionary

            if let tokenPanelStr = jsonObject.object(forKey: "token") as? String {
                PreyConfig.sharedInstance.tokenPanel = tokenPanelStr
                PreyConfig.sharedInstance.tokenWebTimestamp = CFAbsoluteTimeGetCurrent()
                PreyConfig.sharedInstance.saveValues()
            }
        } catch {
            PreyConfig.sharedInstance.reportError(error)
            PreyLogger("json error: \(error.localizedDescription)")
        }
    }

    /// Check LogIn response
    class func checkLogIn(_ isSuccess: Bool, withData data: Data?, withError error: Error?, statusCode: Int?) {
        guard isSuccess else {
            showErrorLogIn(error, statusCode: statusCode, data: data)
            return
        }

        do {
            guard let dataResponse = data else {
                return
            }
            let jsonObject = try JSONSerialization.jsonObject(with: dataResponse, options: JSONSerialization.ReadingOptions.mutableContainers) as! NSDictionary

            guard let userApiKeyStr = jsonObject.object(forKey: "key") as? String else {
                return
            }
            guard let userIsProStr = jsonObject.object(forKey: "pro_account") as? NSNumber else {
                return
            }
            guard let mspAccount = jsonObject.object(forKey: "msp_account") as? NSNumber else {
                return
            }

            PreyConfig.sharedInstance.userApiKey = userApiKeyStr
            PreyConfig.sharedInstance.isPro = userIsProStr.boolValue
            PreyConfig.sharedInstance.isMsp = mspAccount.boolValue
            PreyConfig.sharedInstance.saveValues()
            // After API key is saved, perform a consolidated sync (tokens + status + info)
            SyncCoordinator.performPostAuthOrUpgradeSync(reason: .postLogin)
        } catch {
            PreyConfig.sharedInstance.reportError(error)
            PreyLogger("json error: \(error.localizedDescription)")
        }
    }

    class func getErrorFromData(data: Data?) -> String {
        var errorFromServer = "Error"
        do {
            guard let dataResponse = data else {
                return errorFromServer
            }
            let jsonObject = try JSONSerialization.jsonObject(with: dataResponse, options: JSONSerialization.ReadingOptions.mutableContainers) as! NSDictionary

            for (_, value) in jsonObject {
                guard let errorArray = value as? [Any] else {
                    return errorFromServer
                }
                if let errorMsg = errorArray[0] as? String {
                    errorFromServer = errorMsg
                }
                break
            }
        } catch {
            PreyConfig.sharedInstance.reportError(error)
        }
        return errorFromServer
    }

    /// `isSigningIn` is false when an added device only confirms its account's password.
    class func logInErrorText(_ error: Error?, statusCode: Int?, serverMessage: String?, isSigningIn: Bool) -> (title: String, message: String) {
        let title = isSigningIn ? "We couldn't log you in".localized : "We couldn't confirm your password".localized
        guard error == nil else {
            return (title, "Check your connection and try again.".localized)
        }
        guard statusCode == 401 else {
            return (title, "Our servers aren't responding. Try again in a few minutes.".localized)
        }
        // Other 401 reasons, like an unverified account, have nothing to do with the password.
        if let message = serverMessage, !["Error", "Invalid Credentials"].contains(message) {
            return (title, message.localized)
        }
        return (title, isSigningIn ? "Incorrect email or password. Check them and try again.".localized
            : "Incorrect password. Check it and try again.".localized)
    }

    class func showErrorLogIn(_ error: Error?, statusCode: Int?, data: Data?) {
        if let error = error {
            PreyConfig.sharedInstance.reportError(error)
        } else if ![401, 502, 503].contains(statusCode) {
            PreyConfig.sharedInstance.reportError("LogIn", statusCode: statusCode, errorDescription: "LogIn error")
        }
        let serverMessage = error == nil && statusCode == 401 ? getErrorFromData(data: data) : nil
        let text = logInErrorText(error, statusCode: statusCode, serverMessage: serverMessage,
                                  isSigningIn: !PreyConfig.sharedInstance.isRegistered)
        displayErrorAlert(text.message, titleMessage: text.title)
    }

    /// Check add device response
    class func checkAddDevice(_ isSuccess: Bool, withData data: Data?, withError error: Error?, statusCode: Int?) {
        guard isSuccess else {
            // Check error with URLSession request
            guard error == nil else {
                PreyConfig.sharedInstance.reportError(error)
                let alertMessage = error?.localizedDescription
                displayErrorAlert(alertMessage!.localized, titleMessage: "Couldn't add your device".localized)
                return
            }

            let alertMessage: String

            if (statusCode == 302) || (statusCode == 403) {
                alertMessage = "It seems you've reached your limit for devices on the Control Panel. Try removing this device from your account if you had already added.".localized
            } else {
                alertMessage = String(format: "Error code: %d", statusCode!)
                PreyConfig.sharedInstance.reportError("AddDevice", statusCode: statusCode, errorDescription: "AddDevice error")
            }

            displayErrorAlert(alertMessage.localized, titleMessage: "Couldn't add your device".localized)
            return
        }

        do {
            guard let dataResponse = data else {
                return
            }
            let jsonObject = try JSONSerialization.jsonObject(with: dataResponse, options: JSONSerialization.ReadingOptions.mutableContainers) as! NSDictionary

            if let deviceKeyStr = jsonObject.object(forKey: "key") as? String {
                PreyConfig.sharedInstance.deviceKey = deviceKeyStr
                PreyConfig.sharedInstance.isRegistered = true
                PreyConfig.sharedInstance.isTouchIDEnabled = true
                PreyConfig.sharedInstance.saveValues()
                SyncCoordinator.performPostAuthOrUpgradeSync(reason: .postLogin)
            }
        } catch {
            PreyConfig.sharedInstance.reportError(error)
            PreyLogger("json error: \(error.localizedDescription)")
        }
    }

    /// Check delete device response
    class func checkDeleteDevice(_ isSuccess: Bool, withData _: Data?, withError error: Error?, statusCode: Int?) {
        if isSuccess {
            return
        }
        if let error = error {
            PreyConfig.sharedInstance.reportError(error)
        } else {
            PreyConfig.sharedInstance.reportError("DeleteDevice", statusCode: statusCode, errorDescription: "DeleteDevice error")
        }
        showDeleteDeviceError()
    }

    class func showDeleteDeviceError() {
        displayErrorAlert("It's still in your account. Check your connection and try again.".localized,
                          titleMessage: "We couldn't delete this device".localized)
    }

    /// Check Action Devices response
    class func checkActionDevice(_ isSuccess: Bool, withData data: Data?, withError error: Error?, statusCode: Int?) {
        guard isSuccess else {
            // Check error with URLSession request
            guard error == nil else {
                PreyConfig.sharedInstance.reportError(error)
                PreyLogger("Error in actionDevice: \(String(describing: error))")
                PreyNotification.sharedInstance.handlePushError("Error processing action device request")
                return
            }

            if statusCode == 406 {
                PreyLogger("Deleted device, triggering detach")
                let detachModule = Detach(withTarget: kAction.detach, withCommand: kCommand.start, withOptions: nil)
                detachModule.start()
            } else {
                PreyConfig.sharedInstance.reportError("ActionDevice", statusCode: statusCode, errorDescription: "ActionDevice error")
                PreyLogger("Failed to check action from panel")
            }
            PreyNotification.sharedInstance.handlePushError("Failed to check action from panel")
            return
        }

        guard let dataResponse = data else {
            PreyConfig.sharedInstance.reportError("ActionDeviceData", statusCode: statusCode, errorDescription: "ActionDeviceData error")

            PreyNotification.sharedInstance.handlePushError("Failed to check action from panel - no data")
            return
        }

        // Log the response for debugging
        let responseStr = String(decoding: dataResponse, as: UTF8.self)
        PreyLogger("Action device response: \(responseStr)")

        // First, try to parse as JSON to check for 'command' nodes
        do {
            let jsonObject = try JSONSerialization.jsonObject(with: dataResponse, options: .mutableContainers)

            // Try to extract commands from different structures
            if let dict = jsonObject as? [String: Any] {
                // Look for device status
                if let deviceStatus = dict["status"] as? String {
                    // Check string for status
                    let isMissingDevice = deviceStatus == "missing" ? true : false

                    PreyLogger("Device missing status: \(isMissingDevice)")

                    // Save isMissing value
                    if PreyConfig.sharedInstance.isMissing != isMissingDevice {
                        PreyConfig.sharedInstance.isMissing = isMissingDevice
                        PreyConfig.sharedInstance.saveValues()
                        PreyLogger("Updated device missing status to: \(isMissingDevice)")
                    }
                }

                // Try to find instructions or commands
                var foundCommands = false

                // Check for instructions array
                if let instructions = dict["instruction"] as? [Any], !instructions.isEmpty {
                    PreyLogger("Found instruction array with \(instructions.count) items")

                    let jsonData = try JSONSerialization.data(withJSONObject: instructions, options: .prettyPrinted)
                    if let jsonString = String(data: jsonData, encoding: .utf8) {
                        PreyLogger("Parsing instructions from response: \(jsonString)")
                        PreyModule.sharedInstance.parseActionsFromPanel(jsonString)
                        foundCommands = true
                    }
                }

                // Check for command array
                if let commands = dict["command"] as? [Any], !commands.isEmpty {
                    PreyLogger("Found command array with \(commands.count) items")

                    let jsonData = try JSONSerialization.data(withJSONObject: commands, options: .prettyPrinted)
                    if let jsonString = String(data: jsonData, encoding: .utf8) {
                        PreyLogger("Parsing commands from response: \(jsonString)")
                        PreyModule.sharedInstance.parseActionsFromPanel(jsonString)
                        foundCommands = true
                    }
                }

                // If no commands were found, try parsing the whole response as an array
                if !foundCommands {
                    PreyLogger("No commands found in object structure, trying raw response")
                }
            } else if let array = jsonObject as? [Any], !array.isEmpty {
                let jsonData = try JSONSerialization.data(withJSONObject: array, options: .prettyPrinted)
                if let jsonString = String(data: jsonData, encoding: .utf8) {
                    PreyModule.sharedInstance.parseActionsFromPanel(jsonString)
                }
            }
        } catch {
            // If JSON parsing fails, try the traditional approach
            PreyLogger("JSON parsing failed, trying raw string approach: \(error.localizedDescription)")

            // Only use fallback if JSON parsing actually failed
            if let actionArray = String(data: dataResponse, encoding: String.Encoding.utf8) {
                DispatchQueue.main.async {
                    PreyLogger("Parsing actions from raw string response")
                    PreyModule.sharedInstance.parseActionsFromPanel(actionArray)
                }
            } else {
                PreyConfig.sharedInstance.reportError("ActionDeviceDecode", statusCode: statusCode, errorDescription: "ActionDeviceDecode error")
                PreyLogger("Failed to check action from panel - string decoding failed")
                PreyNotification.sharedInstance.handlePushError("Failed to check action from panel - string decoding failed")
            }
        }

        // Mark verification as succeeded
        // No need to call any verification method here as the action was successful
    }

    /// Check Data Send response
    class func checkDataSend(_ isSuccess: Bool, withAction action: PreyAction?, withData data: Data?, withError error: Error?, statusCode: Int?) {
        guard isSuccess else {
            // Check error with URLSession request
            guard error == nil else {
                PreyConfig.sharedInstance.reportError(error)
                PreyLogger("Error: \(String(describing: error))")
                return
            }
            if statusCode == 406 {
                PreyLogger("Deleted device, triggering detach")
                let detachModule = Detach(withTarget: kAction.detach, withCommand: kCommand.start, withOptions: nil)
                detachModule.start()
            } else {
                PreyConfig.sharedInstance.reportError("DataSend", statusCode: statusCode, errorDescription: "DataSend error")
                var bodyPreview = ""
                if let data = data, !data.isEmpty {
                    if let s = String(data: data, encoding: .utf8) {
                        bodyPreview = s.count > 1000 ? String(s.prefix(1000)) + "…" : s
                    } else {
                        bodyPreview = "<non-utf8 body, base64> " + data.base64EncodedString(options: [])
                    }
                }
                PreyLogger("Failed data send: status code \(String(describing: statusCode)) body=\(bodyPreview)")
            }
            return
        }

        // Check response panel to stop location aware
        if statusCode == 201 {
            if action == nil || action is Location {
                PreyLogger("Stopping location aware due to server 201 response")
                DispatchQueue.main.async {
                    // Remove any pending location_aware actions from the queue
                    let module = PreyModule.sharedInstance
                    module.actionArray.removeAll { $0.target == .location && $0.command == .start_location_aware }
                    // Stop active aware session if running
                    Location.stopLocationAwareIfRunning()
                }
            }
        }

        PreyLogger("Data send: OK")

        if let preyAction = action {
            PreyModule.sharedInstance.checkStatus(preyAction)
        }
    }

    /// Retrieves configuration data
    class func settings(_ isSuccess: Bool, withAction _: PreyAction?, withData data: Data?, withError error: Error?, statusCode: Int?) {
        guard isSuccess else {
            // Check error with URLSession request
            guard error == nil else {
                PreyConfig.sharedInstance.reportError(error)
                PreyLogger("Error: \(String(describing: error))")
                return
            }
            PreyConfig.sharedInstance.reportError("StatusDevice", statusCode: statusCode, errorDescription: "StatusDevice error")
            PreyLogger("Failed check status device")
            return
        }

        do {
            guard let dataResponse = data else {
                PreyLogger("No data in status device response")
                return
            }

            // Log the response for debugging
            let responseStr = String(decoding: dataResponse, as: UTF8.self)
            PreyLogger("Status device response: \(responseStr)")

            let jsonObject = try JSONSerialization.jsonObject(with: dataResponse, options: JSONSerialization.ReadingOptions.mutableContainers) as! NSDictionary

            // Also check for settings/location_aware
            if let dict = jsonObject as? [String: Any],
               let settings = dict["settings"] as? [String: Any],
               let localSettings = settings["local"] as? [String: Any],
               let isActiveLocationAware = localSettings["location_aware"] as? Bool {
                PreyLogger("Location aware setting found isActiveLocationAware: \(isActiveLocationAware)")
                PreyConfig.sharedInstance.isActiveAware = isActiveLocationAware
            }
        } catch {
            PreyConfig.sharedInstance.reportError(error)
            PreyLogger("JSON error in settings device: \(error.localizedDescription)")
        }
    }

    /// Check Status Devices response
    class func checkStatusDevice(_ isSuccess: Bool, withAction action: PreyAction?, withData data: Data?, withError error: Error?, statusCode: Int?) {
        guard isSuccess else {
            // Check error with URLSession request
            guard error == nil else {
                PreyConfig.sharedInstance.reportError(error)
                PreyLogger("Error: \(String(describing: error))")
                return
            }
            if statusCode == 406 {
                PreyLogger("Deleted device on status check, triggering detach")
                let detachModule = Detach(withTarget: kAction.detach, withCommand: kCommand.start, withOptions: nil)
                detachModule.start()
            } else {
                PreyConfig.sharedInstance.reportError("StatusDevice", statusCode: statusCode, errorDescription: "StatusDevice error")
                PreyLogger("Failed check status device")
            }
            return
        }

        do {
            guard let dataResponse = data else {
                PreyLogger("No data in status device response")
                return
            }

            // Log the response for debugging
            let responseStr = String(decoding: dataResponse, as: UTF8.self)
            PreyLogger("Status device response: \(responseStr)")

            let jsonObject = try JSONSerialization.jsonObject(with: dataResponse, options: JSONSerialization.ReadingOptions.mutableContainers) as! NSDictionary

            // Check for commands in the response
            if let commands = jsonObject["command"] as? [Any], !commands.isEmpty {
                PreyLogger("Found commands in status device response: \(commands.count) commands")

                // Process commands from the response
                let jsonData = try JSONSerialization.data(withJSONObject: commands, options: .prettyPrinted)
                if let jsonString = String(data: jsonData, encoding: .utf8) {
                    PreyLogger("Parsing commands from status response: \(jsonString)")
                    PreyModule.sharedInstance.parseActionsFromPanel(jsonString)
                }
            }

            // Also check for settings/location_aware
            if let dict = jsonObject as? [String: Any],
               let settings = dict["settings"] as? [String: Any],
               let localSettings = settings["local"] as? [String: Any],
               let isActiveLocationAware = localSettings["location_aware"] as? Bool {
                PreyLogger("Location aware setting found: \(isActiveLocationAware)")

                if isActiveLocationAware == true {
                    // Active location aware action
                    let locationAction = Location(withTarget: kAction.location, withCommand: kCommand.start_location_aware, withOptions: nil)

                    // Check if this action already exists
                    var hasLocationAwareAction = false
                    for action in PreyModule.sharedInstance.actionArray {
                        if action.target == kAction.location, action.command == kCommand.start_location_aware {
                            hasLocationAwareAction = true
                            break
                        }
                    }

                    if !hasLocationAwareAction {
                        PreyLogger("Adding location_aware action from status device")
                        PreyModule.sharedInstance.actionArray.append(locationAction)
                        PreyModule.sharedInstance.runAction()
                    }
                }
            }
        } catch {
            PreyConfig.sharedInstance.reportError(error)
            PreyLogger("JSON error in status device: \(error.localizedDescription)")
        }
    }

    class func checkInfoDevice(_: Bool, withAction _: PreyAction?, withData data: Data?, withError error: Error?, statusCode _: Int?) -> Bool {
        do {
            guard let dataResponse = data else {
                return true
            }

            let jsonObject = try JSONSerialization.jsonObject(with: dataResponse, options: JSONSerialization.ReadingOptions.mutableContainers) as! NSDictionary

            if let nameDevice = jsonObject.object(forKey: "name") as? String {
                PreyConfig.sharedInstance.nameDevice = nameDevice
                PreyConfig.sharedInstance.saveValues()
            }
            return true
        } catch {
            PreyLogger("json error: \(error.localizedDescription)")
            return false
        }
    }
}

//
//  PreyUser.swift
//  Prey
//
//  Created by Javier Cala Uribe on 9/1/15.
//  Copyright (c) 2015 Prey, Inc. All rights reserved.
//

import Foundation

class PreyUser {
    // MARK: Properties

    var name: String?
    var email: String?
    var country: String?
    var password: String?
    var repassword: String?
    var apiKey: String?
    var isPro: Bool?

    // MARK: Functions

    // Without `isBackground` a person is waiting, so failures answer right away instead of retrying for minutes.

    /// Request Token to Panel Prey
    class func getTokenFromPanel(_ userEmail: String, userPassword: String, isBackground: Bool = false, onCompletion: @escaping (_ isSuccess: Bool) -> Void) {
        PreyHTTPClient.sharedInstance.sendDataToPrey(userEmail, password: userPassword, params: nil, messageId: nil, httpMethod: Method.GET.rawValue, endPoint: tokenEndpoint,
                                                    maxRetries: isBackground ? nil : 0,
                                                    onCompletion: PreyHTTPResponse.checkResponse(RequestType.getToken, preyAction: nil, isBackground: isBackground, onCompletion: onCompletion))
    }

    /// LogIn to Panel Prey
    class func logInToPrey(_ userEmail: String, userPassword: String, isBackground: Bool = false, onCompletion: @escaping (_ isSuccess: Bool) -> Void) {
        let language: String = Locale.preferredLanguages[0] as String
        let languageES = (language as NSString).substring(to: 2)
        let langEndpoint = logInEndpoint + "?lang=" + languageES

        PreyHTTPClient.sharedInstance.sendDataToPrey(userEmail, password: userPassword, params: nil, messageId: nil, httpMethod: Method.GET.rawValue, endPoint: langEndpoint,
                                                    maxRetries: isBackground ? nil : 0,
                                                    onCompletion: PreyHTTPResponse.checkResponse(RequestType.logIn, preyAction: nil, isBackground: isBackground, onCompletion: onCompletion))
    }
}

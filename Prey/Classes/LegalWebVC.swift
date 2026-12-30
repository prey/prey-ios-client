//
//  LegalWebVC.swift
//  Prey
//
//  Copyright (c) 2026 Prey, Inc. All rights reserved.
//

import UIKit
import WebKit

/// Shows a legal page (Terms, Privacy) inside the app.
class LegalWebVC: UIViewController, WKNavigationDelegate {
    private let url: URL
    private let webView = WKWebView()
    private let spinner = UIActivityIndicatorView(style: .medium)

    init(url: URL, title: String) {
        self.url = url
        super.init(nibName: nil, bundle: nil)
        self.title = title
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func loadView() {
        view = webView
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        webView.navigationDelegate = self
        navigationItem.rightBarButtonItem = UIBarButtonItem(customView: spinner)
        spinner.color = PreyPalette.text.resolved(.dark)
        spinner.startAnimating()

        var request = URLRequest(url: url)
        request.timeoutInterval = timeoutIntervalRequest
        webView.load(request)
    }

    // MARK: WKNavigationDelegate

    func webView(_: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        // The legal pages link to the website's pricing; purchases must stay in-app.
        decisionHandler(navigationAction.navigationType == .linkActivated ? .cancel : .allow)
    }

    func webView(_: WKWebView, didFinish _: WKNavigation!) {
        spinner.stopAnimating()
    }

    func webView(_: WKWebView, didFail _: WKNavigation!, withError _: Error) {
        showLoadError()
    }

    func webView(_: WKWebView, didFailProvisionalNavigation _: WKNavigation!, withError _: Error) {
        showLoadError()
    }

    private func showLoadError() {
        spinner.stopAnimating()
        displayErrorAlert("Error loading web, please try again.".localized,
                          titleMessage: "We have a situation!".localized)
    }
}

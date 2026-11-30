import Foundation
import PassKit
import Combine

// Define the donation amounts
enum DonationAmount: String, CaseIterable {
    case five = "5.00"
    case ten = "10.00"
    case twenty = "20.00"
    case fifty = "50.00"
    case other = "Other"

    var description: String {
        if self == .other {
            return "Other"
        }
        return "$\(self.rawValue)"
    }
}

typealias PaymentCompletionHandler = (Bool) -> Void

class PaymentHandler: NSObject, ObservableObject {

    var paymentController: PKPaymentAuthorizationController?
    var paymentSummaryItems = [PKPaymentSummaryItem]()
    var paymentStatus = PKPaymentAuthorizationStatus.failure
    var completionHandler: PaymentCompletionHandler?

    static let supportedNetworks: [PKPaymentNetwork] = [
        .amex,
        .discover,
        .masterCard,
        .visa
    ]

    // Check if the device is capable of making payments
    class func applePayStatus() -> (canMakePayments: Bool, canSetupCards: Bool) {
        return (PKPaymentAuthorizationController.canMakePayments(),
                PKPaymentAuthorizationController.canMakePayments(usingNetworks: supportedNetworks))
    }

    func startPayment(amount: String, completion: @escaping PaymentCompletionHandler) {
        self.completionHandler = completion
        
        let total = PKPaymentSummaryItem(label: "Donation", amount: NSDecimalNumber(string: amount), type: .final)
        paymentSummaryItems = [total]
        
        // Create a payment request
        let paymentRequest = PKPaymentRequest()
        paymentRequest.paymentSummaryItems = paymentSummaryItems
        paymentRequest.merchantIdentifier = "merchant.com.bibletiles"
        paymentRequest.merchantCapabilities = .capability3DS
        paymentRequest.countryCode = "US"
        paymentRequest.currencyCode = "USD"
        paymentRequest.supportedNetworks = PaymentHandler.supportedNetworks
        
        // Display the payment sheet
        paymentController = PKPaymentAuthorizationController(paymentRequest: paymentRequest)
        paymentController?.delegate = self
        paymentController?.present(completion: { (presented: Bool) in
            if presented {
                debugPrint("Presented payment controller")
            } else {
                debugPrint("Failed to present payment controller")
                self.completionHandler?(false)
            }
        })
    }
}

// MARK: - PKPaymentAuthorizationControllerDelegate
extension PaymentHandler: PKPaymentAuthorizationControllerDelegate {

    func paymentAuthorizationController(_ controller: PKPaymentAuthorizationController, didAuthorizePayment payment: PKPayment, handler completion: @escaping (PKPaymentAuthorizationResult) -> Void) {
        
        // Here you would send the payment token to your server or payment provider to process.
        // For this example, we'll assume success.
        // Once processed, return an appropriate status in the completion handler.
        
        self.paymentStatus = .success
        completion(PKPaymentAuthorizationResult(status: self.paymentStatus, errors: nil))
    }

    func paymentAuthorizationControllerDidFinish(_ controller: PKPaymentAuthorizationController) {
        controller.dismiss {
            DispatchQueue.main.async {
                if self.paymentStatus == .success {
                    self.completionHandler?(true)
                } else {
                    self.completionHandler?(false)
                }
            }
        }
    }
}
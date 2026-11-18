//
//  Repository.swift
//  CreditCardApp
//
//  Created by Brian Lara on 11/17/26.
//

import GRDB
import UIKit
import Combine

// abstract offline first protocol based repository for testability
// Domain Layer
protocol TransactionRepositoryProtocol{
    func observerRecentTransactions() -> AnyPublisher<[CCTransaction], Error>
    func refreshTransaction() async throws
    func oldestTransactionDate() async throws -> Date?
    func save(_ transactions: [CCTransaction]) async throws
}

protocol ImageRepositoryProtocol {
    func image(for url: URL) async throws -> UIImage
}

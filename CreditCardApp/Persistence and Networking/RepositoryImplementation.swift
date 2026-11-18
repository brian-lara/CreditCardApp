//
//  TransactionCache.swift
//  CreditCardApp
//
//  Created by Brian Lara on 11/11/26.
//

import Combine
import GRDB
import Foundation
import UIKit

actor ImageOrTransactionCache<Key:Hashable, Value>{
    private var storage: [Key: Value] = [:]
    private var inFlightTasks: [Key: Task<Value, Error>] = [:]
    
    func value(for key: Key, loader: @Sendable @escaping () async throws -> Value) async throws -> Value{
      if let cached = storage[key] {return cached}
      if let existingTask = inFlightTasks[key]{return try await existingTask.value}

      let task = Task{try await loader()}
      inFlightTasks[key] = task

      do{
        let result = try await task.value
        storage[key] = result
        inFlightTasks[key] = nil
        return result
      }
      catch let error{
        inFlightTasks[key] = nil
        throw error
      }
      
    }
}

final class ImageRepository: ImageRepositoryProtocol {
    private let cache = ImageOrTransactionCache<URL, UIImage>()
    private let session: URLSession

    init(session: URLSession = .shared) { self.session = session }

    func image(for url: URL) async throws -> UIImage {
        try await cache.value(for: url) { [session] in
            let (data, _) = try await session.data(from: url)
            guard let image = UIImage(data: data) else {
                throw URLError(.cannotDecodeContentData)
            }
            return image
        }
    }
}

// storage/data layer
final class GRDBRepository: TransactionRepositoryProtocol{
    private let dbWriter: any DatabaseWriter
    private let remote: TransactionRemoteDataSource
    
    init(writer: any DatabaseWriter, remote: TransactionRemoteDataSource) {
        self.dbWriter = writer
        self.remote = remote
    }
    
    func observerRecentTransactions() -> AnyPublisher<[CCTransaction], any Error> {
        // Create the GRDB specific observation
        let observation = ValueObservation.tracking { db in
            try CCTransaction
                .order(Column("date").desc)
                .fetchAll(db)
        }
        
        // Bridge it to Combine
        return observation.publisher(in: dbWriter).eraseToAnyPublisher()
    }
    
    func save(_ transactions: [CCTransaction]) async throws {
        try await dbWriter.write { db in
            for transaction in transactions {
                try transaction.save(db)
            }
        }
    }
    
    func refreshTransaction() async throws {
        let models = try await remote.fetchRecentTransactions()
        
        try await dbWriter.write { db in
            for model in models {
                try model.save(db)   // upsert by primary key
            }
        }
    }
    
    func oldestTransactionDate() async throws -> Date? {
        try await dbWriter.read { db in
            try CCTransaction
                .select(min(Column("date")), as: Date.self)
                .fetchOne(db)
        }
    }
}

protocol TransactionRemoteDataSource {
    func fetchRecentTransactions() async throws -> [CCTransaction]
}

final class URLSessionTransactionRemote: TransactionRemoteDataSource {
    private let session: URLSession
    private let baseURL: URL

    init(session: URLSession = .shared, baseURL: URL) {
        self.session = session
        self.baseURL = baseURL
    }

    func fetchRecentTransactions() async throws -> [CCTransaction] {
//        let url = baseURL.appendingPathComponent("transactions")
        let url = baseURL
        let (data, response) = try await session.data(from: url)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
//        let decoder = JSONDecoder()
//        decoder.dateDecodingStrategy = .iso8601
//        try decoder.decode([CCTransaction].self, from: data)
        
        return [CCTransaction(id: Int.random(in: 1...1_000_000).description, transactionName: "brian", amount: 100, date: Date.now, merchantName: "buckees", merchantLogoURL: "merchantLogo", merchantLogoThumbnailURL: "merchantLogoThumbnail", transactionCategory: TransactionCategory.entertainment)]
    }
}



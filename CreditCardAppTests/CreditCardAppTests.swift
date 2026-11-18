//
//  CreditCardAppTests.swift
//  CreditCardAppTests
//

import Testing
import Foundation
import Combine
import GRDB
@testable import CreditCardApp

// MARK: - Test Helpers & Fixtures

extension CCTransaction {
    static func fixture(
        id: String = UUID().uuidString,
        transactionName: String = "Test Purchase",
        amount: Double = 25.50,
        date: Date = Date(timeIntervalSince1970: 1_700_000_000),
        merchantName: String = "Starbucks",
        category: TransactionCategory = .dining
    ) -> CCTransaction {
        CCTransaction(
            id: id,
            transactionName: transactionName,
            amount: amount,
            date: date,
            merchantName: merchantName,
            merchantLogoURL: "https://example.com/logo.png",
            merchantLogoThumbnailURL: "https://example.com/thumb.png",
            transactionCategory: category
        )
    }
}

// MARK: - Mocks

final class MockTransactionRepository: TransactionRepositoryProtocol {
    let subject = CurrentValueSubject<[CCTransaction], Error>([])
    
    var refreshCallCount = 0
    var saveCallCount = 0
    var oldestDateCallCount = 0
    
    var shouldThrowOnRefresh = false
    var shouldThrowOnSave = false
    var stubbedOldestDate: Date? = Date(timeIntervalSince1970: 1_700_000_000)
    var savedTransactions: [CCTransaction] = []
    
    // Optional hook to pause execution and test concurrency/re-entrancy guards
    var onLoadOldestDate: (() async -> Void)?
    
    func observerRecentTransactions() -> AnyPublisher<[CCTransaction], Error> {
        subject.eraseToAnyPublisher()
    }
    
    func refreshTransaction() async throws {
        refreshCallCount += 1
        if shouldThrowOnRefresh {
            throw URLError(.notConnectedToInternet)
        }
    }
    
    func oldestTransactionDate() async throws -> Date? {
        oldestDateCallCount += 1
        await onLoadOldestDate?()
        return stubbedOldestDate
    }
    
    func save(_ transactions: [CCTransaction]) async throws {
        saveCallCount += 1
        if shouldThrowOnSave {
            throw NSError(domain: "DBError", code: 1)
        }
        savedTransactions.append(contentsOf: transactions)
        // Simulate DB observation update
        var current = subject.value
        current.append(contentsOf: transactions)
        subject.send(current)
    }
}

final class MockRemoteDataSource: TransactionRemoteDataSource {
    var stubbedTransactions: [CCTransaction] = []
    var errorToThrow: Error?
    private(set) var fetchCallCount = 0
    
    func fetchRecentTransactions() async throws -> [CCTransaction] {
        fetchCallCount += 1
        if let error = errorToThrow {
            throw error
        }
        return stubbedTransactions
    }
}

// MARK: - 1. ViewModel Unit Tests

@Suite("TransactionViewModel Tests")
@MainActor
struct TransactionViewModelTests {
    
    private let sampleTransactions: [CCTransaction] = [
        .fixture(id: "1", date: Date(timeIntervalSince1970: 300), merchantName: "Starbucks", category: .dining),
        .fixture(id: "2", date: Date(timeIntervalSince1970: 200), merchantName: "Whole Foods", category: .groceries),
        .fixture(id: "3", date: Date(timeIntervalSince1970: 100), merchantName: "Chipotle", category: .dining),
        .fixture(id: "4", date: Date(timeIntervalSince1970: 50),  merchantName: "Target", category: .shopping)
    ]
    
    /// Helper to initialize the ViewModel and wait for `DispatchQueue.main` Combine delivery
    private func makeSUT(initialData: [CCTransaction] = []) async -> (TransactionViewModel, MockTransactionRepository) {
        let repo = MockTransactionRepository()
        repo.subject.send(initialData)
        let vm = TransactionViewModel(repository: repo)
        // Yield to main runloop so `.receive(on: DispatchQueue.main)` delivers initial value
        await Task.yield()
        try? await Task.sleep(for: .milliseconds(20))
        return (vm, repo)
    }
    
    @Test("Initial state loads transactions from repository observation")
    func initialBinding() async {
        let (vm, _) = await makeSUT(initialData: sampleTransactions)
        
        #expect(vm.ccTransactions.count == 4)
        #expect(vm.filteredTransactions.count == 4)
        #expect(vm.selectedCategory == .all)
        #expect(vm.searchText.isEmpty)
        #expect(vm.refreshError == nil)
    }
    
    @Test("Category filtering returns expected subset", arguments: [
        (TransactionCategory.all, 4),
        (TransactionCategory.dining, 2),
        (TransactionCategory.groceries, 1),
        (TransactionCategory.shopping, 1),
        (TransactionCategory.entertainment, 0) // Edge case: Empty category
    ])
    func categoryFiltering(category: TransactionCategory, expectedCount: Int) async {
        let (vm, _) = await makeSUT(initialData: sampleTransactions)
        
        vm.selectedCategory = category
        
        #expect(vm.filteredTransactions.count == expectedCount)
    }
    
    @Test("Search text filtering handles case-insensitivity, substrings, and non-matches", arguments: [
        ("starbucks", 1),   // lowercase match
        ("STARBUCKS", 1),   // uppercase match
        ("o", 3),           // substring match: Whole Foods, Chipotle
        ("NonExistent", 0), // no matches
        ("", 4)             // empty search returns all
    ])
    func searchFiltering(query: String, expectedCount: Int) async {
        let (vm, _) = await makeSUT(initialData: sampleTransactions)
        
        vm.searchText = query
        
        #expect(vm.filteredTransactions.count == expectedCount)
    }
    
    @Test("Compound filtering applies both Category and Search Text simultaneously")
    func compoundCategoryAndSearchFilter() async {
        let (vm, _) = await makeSUT(initialData: sampleTransactions)
        
        vm.selectedCategory = .dining
        vm.searchText = "chip"
        
        #expect(vm.filteredTransactions.count == 1)
        #expect(vm.filteredTransactions.first?.merchantName == "Chipotle")
    }
    
    @Test("Refresh failure sets user-facing error while preserving cached offline data")
    func refreshFailurePreservesCacheAndRecovers() async {
        let (vm, repo) = await makeSUT(initialData: sampleTransactions)
        repo.shouldThrowOnRefresh = true
        
        // 1. Trigger failed refresh
        await vm.refresh()
        
        #expect(repo.refreshCallCount == 1)
        #expect(vm.refreshError == "Couldn't refresh. Showing saved transactions.")
        #expect(vm.filteredTransactions.count == 4) // Cached data remains intact!
        
        // 2. Recover on next refresh
        repo.shouldThrowOnRefresh = false
        await vm.refresh()
        
        #expect(repo.refreshCallCount == 2)
        #expect(vm.refreshError == nil)
    }
    
    @Test("Pagination only triggers when the last item of filteredTransactions appears")
    func paginationTriggerBoundaries() async {
        let (vm, repo) = await makeSUT(initialData: sampleTransactions)
        
        // Appearing on first or middle items should NOT trigger loadMore
        await vm.loadMoreIfNeeded(currentItem: sampleTransactions[0])
        await vm.loadMoreIfNeeded(currentItem: sampleTransactions[1])
        #expect(repo.saveCallCount == 0)
        
        // Appearing on the last item SHOULD trigger loadMore
        let lastItem = sampleTransactions[3]
        await vm.loadMoreIfNeeded(currentItem: lastItem)
        
        #expect(repo.oldestDateCallCount == 1)
        #expect(repo.saveCallCount == 1)
        #expect(repo.savedTransactions.count == 50)
    }
    
    @Test("Pagination prevents duplicate concurrent requests when isLoadingMore is true")
    func paginationReentrancyGuard() async {
        let (vm, repo) = await makeSUT(initialData: sampleTransactions)
        let lastItem = sampleTransactions[3]
        
        // Pause repository execution mid-flight
        repo.onLoadOldestDate = {
            try? await Task.sleep(for: .milliseconds(50))
        }
        
        // Fire two concurrent loadMoreIfNeeded calls for the last item
        async let firstCall: Void = vm.loadMoreIfNeeded(currentItem: lastItem)
        try? await Task.sleep(for: .milliseconds(10)) // Ensure firstCall sets isLoadingMore = true
        #expect(vm.isLoadingMore == true)
        
        async let secondCall: Void = vm.loadMoreIfNeeded(currentItem: lastItem)
        _ = await (firstCall, secondCall)
        
        // Only one batch should have been fetched and saved
        #expect(repo.saveCallCount == 1)
        #expect(vm.isLoadingMore == false)
    }
}

// MARK: - 2. Repository & Database Integration Tests

@Suite("GRDBRepository Integration Tests")
struct GRDBRepositoryTests {
    
    /// Creates an isolated, in-memory SQLite database with migrations applied (without the 50 random seed items)
    private func makeInMemoryDatabase() throws -> DatabaseQueue {
        let dbQueue = try DatabaseQueue()
        try dbQueue.write { db in
            try db.create(table: "transactions") { t in
                t.primaryKey("id", .text)
                t.column("amount", .double)
                t.column("transactionName", .text).notNull()
                t.column("date", .date).notNull()
                t.column("location", .text)
                t.column("transactionCategory", .text).notNull()
                t.column("merchantLogoURL", .text)
                t.column("merchantLogoThumbnailURL", .text)
                t.column("merchantName", .text)
            }
        }
        return dbQueue
    }
    
    @Test("AppDatabase migration and initial seeding creates 50 records idempotently")
    func appDatabaseInitialSeeding() throws {
        let dbQueue = try DatabaseQueue()
        let appDB = try AppDatabase(dbWriter: dbQueue)
        
        let count = try appDB.dbWriter.read { db in
            try CCTransaction.fetchCount(db)
        }
        #expect(count == 50)
        
        // Re-initializing AppDatabase on the same writer should NOT duplicate seed data
        let secondInit = try AppDatabase(dbWriter: dbQueue)
        let countAfterReinit = try secondInit.dbWriter.read { db in
            try CCTransaction.fetchCount(db)
        }
        #expect(countAfterReinit == 50)
    }
    
    @Test("Save persists records and oldestTransactionDate returns the minimum date")
    func saveAndOldestDateQuery() async throws {
        let dbQueue = try makeInMemoryDatabase()
        let remote = MockRemoteDataSource()
        let repo = GRDBRepository(writer: dbQueue, remote: remote)
        
        // Edge case: Empty database returns nil for oldestTransactionDate
        let emptyOldest = try await repo.oldestTransactionDate()
        #expect(emptyOldest == nil)
        
        let t1 = CCTransaction.fixture(id: "t1", date: Date(timeIntervalSince1970: 500))
        let t2 = CCTransaction.fixture(id: "t2", date: Date(timeIntervalSince1970: 100)) // Oldest
        let t3 = CCTransaction.fixture(id: "t3", date: Date(timeIntervalSince1970: 900)) // Newest
        
        try await repo.save([t1, t2, t3])
        
        let oldest = try await repo.oldestTransactionDate()
        #expect(oldest == Date(timeIntervalSince1970: 100))
    }
    
    @Test("Refresh upserts existing primary keys without duplicating records")
    func refreshUpsertIdempotency() async throws {
        let dbQueue = try makeInMemoryDatabase()
        let remote = MockRemoteDataSource()
        let repo = GRDBRepository(writer: dbQueue, remote: remote)
        
        let original = CCTransaction.fixture(id: "same-id", amount: 10.0, merchantName: "Pending Starbucks")
        try await repo.save([original])
        
        // Remote returns updated amount and merchant name for the same transaction ID
        let updated = CCTransaction.fixture(id: "same-id", amount: 12.50, merchantName: "Starbucks")
        remote.stubbedTransactions = [updated]
        
        try await repo.refreshTransaction()
        
        let allRecords = try await dbQueue.read { db in
            try CCTransaction.fetchAll(db)
        }
        
        #expect(allRecords.count == 1)
        #expect(allRecords.first?.amount == 12.50)
        #expect(allRecords.first?.merchantName == "Starbucks")
    }
}

// MARK: - 3. Generator & Cursor Boundary Tests

@Suite("CCTransaction Fake Data Generator Tests")
struct FakeDataGeneratorTests {
    
    @Test("generateFakeData strictly generates dates earlier than beforeDate cursor")
    func generateFakeDataRespectsCursorDate() {
        let cursorDate = Date(timeIntervalSince1970: 1_700_000_000)
        let batch = CCTransaction.generateFakeData(count: 50, beforeDate: cursorDate)
        
        #expect(batch.count == 50)
        for transaction in batch {
            #expect(transaction.date < cursorDate)
            #expect(transaction.transactionCategory != .all)
            #expect(transaction.amount >= 5.0 && transaction.amount <= 200.0)
        }
    }
}

// MARK: - 4. Networking Tests (URLProtocol Stubbing)

final class MockURLProtocol: URLProtocol {
    static var requestHandler: ((URLRequest) throws -> (HTTPURLResponse, Data))?
    
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    
    override func startLoading() {
        guard let handler = MockURLProtocol.requestHandler else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        do {
            let (response, data) = try handler(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }
    
    override func stopLoading() {}
}

@Suite("URLSessionTransactionRemote Tests", .serialized)
struct URLSessionTransactionRemoteTests {
    
    private func makeMockSession() -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        return URLSession(configuration: config)
    }
    
    @Test("Throws badServerResponse on non-2xx HTTP status codes", arguments: [400, 401, 404, 500, 503])
    func non200StatusCodesThrowError(statusCode: Int) async throws {
        let session = makeMockSession()
        let url = try #require(URL(string: "https://api.capitalone.mock/transactions"))
        let remote = URLSessionTransactionRemote(session: session, baseURL: url)
        
        MockURLProtocol.requestHandler = { _ in
            let response = HTTPURLResponse(url: url, statusCode: statusCode, httpVersion: nil, headerFields: nil)!
            return (response, Data())
        }
        
        await #expect(throws: URLError.self) {
            _ = try await remote.fetchRecentTransactions()
        }
    }
    
    @Test("Succeeds on 200 OK HTTP response")
    func valid200ResponseReturnsTransactions() async throws {
        let session = makeMockSession()
        let url = try #require(URL(string: "https://api.capitalone.mock/transactions"))
        let remote = URLSessionTransactionRemote(session: session, baseURL: url)
        
        MockURLProtocol.requestHandler = { _ in
            let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (response, Data())
        }
        
        let transactions = try await remote.fetchRecentTransactions()
        #expect(!transactions.isEmpty)
    }
}

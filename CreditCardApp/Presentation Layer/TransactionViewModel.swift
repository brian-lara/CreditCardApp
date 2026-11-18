//
//  TransactionViewModel.swift
//  CreditCardApp
//
//  Created by Brian Lara on 11/12/26.
//

import Combine
import Foundation

@Observable
@MainActor
final class TransactionViewModel{
    // MARK: -Inputs
    var searchText:String = ""
    var selectedCategory: TransactionCategory = .all
    private(set) var refreshError: String?
    private(set) var isLoadingMore = false
    
    //Mark: - State
    private(set) var ccTransactions: [CCTransaction] = []
    
    @ObservationIgnored
    private let repository:TransactionRepositoryProtocol
    @ObservationIgnored
    private var cancellables = Set<AnyCancellable>()
    
    init(repository: TransactionRepositoryProtocol){
        self.repository = repository
    }
    
    // MARK: - Computed Outputs for the View
    var filteredTransactions: [CCTransaction] {
        var result = ccTransactions
        
        // 1. Apply Category Filter
        if selectedCategory != .all {
            result = result.filter { $0.transactionCategory == selectedCategory }
        }
        
        // 2. Apply Search Text Filter
        if !searchText.isEmpty {
            result = result.filter {
                $0.merchantName.localizedCaseInsensitiveContains(searchText)
            }
        }
        
        return result
    }
    
    func refresh() async {
        refreshError = nil
        do {
            try await repository.refreshTransaction()
        } catch {
            refreshError = "Couldn't refresh. Showing saved transactions."
        }
    }
    
    // Called by each row as it appears; only the last visible-list row triggers a load.
    func loadMoreIfNeeded(currentItem: CCTransaction) async {
        guard !isLoadingMore,
              currentItem.id == filteredTransactions.last?.id else { return }
        await loadMore()
    }
    
    func loadMore() async {
        isLoadingMore = true
        defer { isLoadingMore = false }
        
        do {
            // Oldest record in the DB (not in the filtered list), so filters don't skew the cursor.
            // If the DB is empty this returns nil, and generateFakeData falls back to "past 30 days".
            let oldestDate = try await repository.oldestTransactionDate()
            
            let newRecords = CCTransaction.generateFakeData(
                count: 50,
                beforeDate: oldestDate
            )
            
            try await repository.save(newRecords)
            
        } catch {
            print("Failed to load more transactions: \(error)")
        }
    }
    
    func startObserving(){
        repository.observerRecentTransactions()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] completion in
                if case .failure(let error) = completion {
                    self?.handleObservationError(error)
                }
            } receiveValue: { [weak self] freshData in
                self?.ccTransactions = freshData
            }
            .store(in: &cancellables)
    }
    
    private func handleObservationError(_ error: Error) {
        print("Observation failed: \(error)")   // or os.Logger / crash reporter
    }
}

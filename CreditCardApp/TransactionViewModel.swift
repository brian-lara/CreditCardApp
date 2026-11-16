//
//  TransactionViewModel.swift
//  CreditCardApp
//
//  Created by Brian Lara on 11/12/26.
//

import Combine
import Foundation

@MainActor
final class TransactionViewModel: ObservableObject{
    // MARK: -Inputs
    @Published var searchText:String = ""
    @Published var selectedCategory: TransactionCategory = .all
    @Published private(set) var refreshError: String?
    
    //Mark: - State
    @Published private(set) var ccTransactions: [CCTransaction] = []
    
    private let repository:TransactionRepositoryProtocol
    private var cancellables = Set<AnyCancellable>()
    
    init(repository: TransactionRepositoryProtocol){
        self.repository = repository
        bindDatabase()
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
            // Unstructured Task: see note below about cancellation.
            try await Task { try await repository.refreshTransaction() }.value
        } catch {
            refreshError = "Couldn't refresh. Showing saved transactions."
        }
    }
    
    private func bindDatabase(){
        repository.observerRecentTransactions()
            .receive(on: DispatchQueue.main)
            .sink { _ in //Handle error state
                
            } receiveValue: { [weak self] freshData in
                self?.ccTransactions = freshData
            }
            .store(in: &cancellables)
    }
}

//
//  TransactionModel.swift
//  CreditCardApp
//
//  Created by Brian Lara on 11/11/26.
//

// Phase 3: Data Model and API Design
import Foundation
import GRDB

enum TransactionCategory: String, Codable, CaseIterable, Identifiable {
    case all = "All"
    case dining = "Dining"
    case groceries = "Groceries"
    case entertainment = "Entertainment"
    case shopping = "Shopping"
    
    var id: String { self.rawValue }
}

// In production create TransactionDTO for remote resourse and TransactionEntity for local DB
struct CCTransaction: Codable, Identifiable, FetchableRecord, PersistableRecord{
    
    static let databaseTableName = "transactions"
    
    let id: String
    let transactionName: String
    let amount: Double
    let date: Date
    let merchantName: String
    let merchantLogoURL: String
    let merchantLogoThumbnailURL: String
    let transactionCategory: TransactionCategory
}

/* Cursor/reference pagination(date and id encoded in base 64) is better than offset(numerical) based pagination to prevent duplicates
 
 API Contract:
 
 fetchPaginatedFeed
 /getTransactionList?cursor=X&limit=50
 
 /getLatestTransactions
  
 /reportIssueWithTransaction/{id}

 */


/* Phase 4: Deep Dive - Transaction Loading Flow
 1. App Launch: Present Cached transactions from persisted storage
 2. Pull to refresh downloads latest transactions from API in background
 3. Diff new data against stored data: update UI
 4. As user scrolls prefetch new data: cursor based pagination
*/


extension CCTransaction {
    static func generateFakeData(count: Int, beforeDate: Date? = nil) -> [CCTransaction] {
        // Map merchants to logical categories (excluding the .all filter)
        let merchantData: [(String, TransactionCategory)] = [
            ("Starbucks", .dining),
            ("Whole Foods", .groceries),
            ("AMC Theatres", .entertainment),
            ("Target", .shopping),
            ("Chipotle", .dining),
            ("Amazon", .shopping),
            ("Publix", .groceries),
            ("Topgolf", .entertainment)
        ]
        
        // If a date is given, generate records before it; otherwise use now (past 30 days)
        let referenceDate = beforeDate ?? Date()
        
        return (0..<count).map { _ in
            let merchant = merchantData.randomElement()!
            // Generate a random amount between $5 and $200
            let amount = Double(Int.random(in: 500...20000)) / 100.0
            // Generate a random date within the 30 days before the reference date.
            // The lower bound of 0.001 days (~1.5 min) keeps dates strictly before
            // a provided beforeDate instead of possibly equaling it.
            let randomDaysAgo = Double.random(in: (beforeDate == nil ? 0 : 0.001)...30)
            let randomDate = referenceDate.addingTimeInterval(-randomDaysAgo * 86400)
            
            return CCTransaction(
                id: UUID().uuidString,
                transactionName: "\(merchant.0) Purchase",
                amount: amount,
                date: randomDate,
                merchantName: merchant.0,
                merchantLogoURL: "https://via.placeholder.com/150?text=\(merchant.0.prefix(1))",
                merchantLogoThumbnailURL: "https://via.placeholder.com/50?text=\(merchant.0.prefix(1))",
                transactionCategory: merchant.1
            )
        }
    }
}

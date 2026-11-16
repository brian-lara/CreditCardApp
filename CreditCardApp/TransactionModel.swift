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
    static func generateFakeData(count: Int = 100) -> [CCTransaction] {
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
        
        return (0..<count).map { _ in
            let merchant = merchantData.randomElement()!
            // Generate a random amount between $5 and $200
            let amount = Double(Int.random(in: 500...20000)) / 100.0
            // Generate a random date within the last 30 days
            let randomDaysAgo = Double.random(in: 0...30)
            let randomDate = Date().addingTimeInterval(-randomDaysAgo * 86400)
            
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

//try db.create(table:"transactions") { t in
//    t.autoIncrementedPrimaryKey("id")
//    t.column("amount", .double)
//    t.column("transactionName", .text).notNull()
//    t.column("date", .date).notNull()
//    t.column("location", .text).notNull()
//    t.column("transactionCategory", .text)
//    t.column("merchantLogoURL", .text)
//    t.column("merchantLogoThumbnailURL", .text)
//    t.column("merchantName", .text)
//}

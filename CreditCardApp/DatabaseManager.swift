//
//  TransactionTable.swift
//  CreditCardApp
//
//  Created by Brian Lara on 11/12/26.
//

import GRDB
import Foundation

final class AppDatabase{
    
    let dbWriter: any DatabaseWriter
    
    init(dbWriter: any DatabaseWriter) throws{
        self.dbWriter = dbWriter
        
        // Run table migrations
        try migrator.migrate(dbWriter)
        
        // Seed data if table is empty
        try seedFakeData()
    }
    
    private var migrator: DatabaseMigrator{
        
        var migrator = DatabaseMigrator()
        
        migrator.registerMigration("createTransactionTable") { db in
            try db.create(table:"transactions") { t in
                t.primaryKey("id",.text)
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
        
        return migrator
    }
    
    private func seedFakeData() throws {
        try dbWriter.write { db in
            // Check if the table already has data to prevent duplicate seeding
            let count = try CCTransaction.fetchCount(db)
            guard count == 0 else { return }
            
            let mockTransactions = CCTransaction.generateFakeData(count: 50)
            
            // Because CCTransaction conforms to PersistableRecord,
            // you can call .insert(db) directly on the struct.
            for transaction in mockTransactions {
                try transaction.insert(db)
            }
            
            print("Successfully seeded \(mockTransactions.count) fake transactions.")
        }
    }
}

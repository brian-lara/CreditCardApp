//
//  CreditCardAppApp.swift
//  CreditCardApp
//
//  Created by Brian Lara on 11/10/26.
//

import SwiftUI
import GRDB
import Foundation

@main
struct CreditCardApp: App {
    
    //Hold reference to repository protocol
    private let transactionRepository: TransactionRepositoryProtocol?
    private let startupError: Error?
    
    init(){
        do{
            //Setup database connection
            let databaseURL = try FileManager.default
                .url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
                .appendingPathComponent("db.sqlite")
            
            // Remove leftovers from the previous run BEFORE opening the DB (fresh mock data)
            Self.deleteDatabaseFiles(at: databaseURL)
            
            // Database pool is recommended for concurrent multi threading in prod
            let dbPool = try DatabasePool(path: databaseURL.path)
            
            // initialize app database (this syncronously runs the migration)
            let appDatabase = try AppDatabase(dbWriter: dbPool)
            
            //placeholder url
            let remoteURL = URLSessionTransactionRemote(baseURL: URL(string: "https://google.com")!)
                                        
            // inject database into repository
            self.transactionRepository = GRDBRepository(writer: appDatabase.dbWriter, remote: remoteURL)
            self.startupError = nil
        }
        catch let error{
            self.transactionRepository = nil
            self.startupError = error
            fatalError("Database failed to initialize")
        }
    }
    
    private static func deleteDatabaseFiles(at url: URL) {
        let fm = FileManager.default
        // DatabasePool uses WAL mode, so there are companion files too
        for suffix in ["", "-wal", "-shm"] {
            let fileURL = URL(fileURLWithPath: url.path + suffix)
            try? fm.removeItem(at: fileURL)
        }
    }
    
    var body: some Scene {
        WindowGroup {
            if let repo = transactionRepository{
                //Inject the protocol into view model for UI to consume
                TransactionFeedView(viewModel: TransactionViewModel(repository: repo))
            }
            else{
                StartupErrorView(error: startupError)
            }
        }
    }
}

struct StartupErrorView: View {
    let error: Error?
    var body: some View {
        ContentUnavailableView(
            "Something went wrong",
            systemImage: "exclamationmark.triangle",
            description: Text("The app couldn't load its data. Please restart the app or reinstall if the problem continues.")
        )
    }
}

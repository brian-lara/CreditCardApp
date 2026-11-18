import SwiftUI

struct TransactionFeedView: View {
    // The view observes the ViewModel, but doesn't own the lifecycle of the data source
    @State private var viewModel: TransactionViewModel
    
    // Dependency Injection via initializer
    init(viewModel: TransactionViewModel) {
        _viewModel = State(wrappedValue: viewModel)
    }
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Category Filter Pills
                categoryPicker
                
                // Transaction List
                List {
                    ForEach(viewModel.filteredTransactions) { transaction in
                        TransactionRow(transaction: transaction)
                            .onAppear {
                                Task {
                                    await viewModel.loadMoreIfNeeded(currentItem: transaction)
                                }
                            }
                    }
                    
                    if viewModel.isLoadingMore {
                        HStack {
                            Spacer()
                            ProgressView()
                            Spacer()
                        }
                        .listRowSeparator(.hidden)
                    }
                }
                .listStyle(.plain)
                .refreshable {
                    await viewModel.refresh()
                }
                .overlay {
                    if viewModel.filteredTransactions.isEmpty {
                        ContentUnavailableView.search
                    }
                }
            }
            .navigationTitle("Recent Transactions")
            // Native SwiftUI Search Bar
            .searchable(
                text: $viewModel.searchText,
                prompt: "Search merchants..."
            )
        }
        .task {
            viewModel.startObserving()
        }
    }
    
    // MARK: - Subviews
    
    private var categoryPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(TransactionCategory.allCases) { category in
                    Text(category.rawValue)
                        .font(.subheadline)
                        .fontWeight(.medium)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(
                            viewModel.selectedCategory == category
                            ? Color.blue
                            : Color.gray.opacity(0.2)
                        )
                        .foregroundColor(
                            viewModel.selectedCategory == category
                            ? .white
                            : .primary
                        )
                        .clipShape(Capsule())
                        .onTapGesture {
                            withAnimation(.easeInOut) {
                                viewModel.selectedCategory = category
                            }
                        }
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 10)
        }
        .background(Color(UIColor.systemBackground))
    }
}

// A reusable row component
struct TransactionRow: View {
    let transaction: CCTransaction
    
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(transaction.merchantName)
                    .font(.headline)
                
                Text(transaction.date.formatted(date: .abbreviated, time: .omitted))
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            
            Spacer()
            
            Text(transaction.amount, format: .currency(code: "USD"))
                .font(.body.bold())
        }
        .padding(.vertical, 4)
    }
}

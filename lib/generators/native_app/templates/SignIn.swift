import SwiftUI

struct SignInView: View {
    @ObservedObject var account: Account
    @State private var email = ""
    @State private var password = ""
    @State private var problem: String?
    @State private var waiting = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if let known = account.email {
                        Text(known).foregroundStyle(.secondary)
                    } else {
                        TextField("Email", text: $email)
                            .textContentType(.username)
                            .keyboardType(.emailAddress)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    }
                    SecureField("Password", text: $password)
                        .textContentType(.password)
                        .onSubmit(signIn)
                } footer: {
                    if let problem = problem ?? account.problem { Text(problem).foregroundStyle(.red) }
                }
                Button("Sign in", action: signIn)
                    .disabled(waiting || password.isEmpty || (account.email == nil && email.isEmpty))
                if account.email != nil {
                    SignOutButton(account: account).disabled(waiting)
                }
            }
            .navigationTitle(account.email == nil ? "Sign in" : "Sign in again")
        }
    }

    private func signIn() {
        guard !waiting, !password.isEmpty else { return }
        waiting = true
        Task {
            problem = await account.signIn(email: email, password: password)
            password = ""
            waiting = false
        }
    }
}

/// `swift "SignOut"` in a Ruby screen.
struct SignOutButton: View {
    let account: Account
    @State private var asking = false

    var body: some View {
        Button("Sign out", role: .destructive) { asking = true }
            .confirmationDialog("Sign out?", isPresented: $asking, titleVisibility: .visible) {
                Button("Sign out", role: .destructive) { account.signOut() }
            } message: {
                Text("What has not been sent from this phone yet is lost.")
            }
    }
}

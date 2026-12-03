package com.nolobotes.viewmodel

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.nolobotes.domain.model.*
import com.nolobotes.domain.repository.AccountRepository
import kotlinx.coroutines.flow.*
import kotlinx.coroutines.launch

data class AccountUiState(val busy: Boolean = false, val error: String? = null)

class AccountViewModel(private val account: AccountRepository) : ViewModel() {
    private val state = MutableStateFlow(AccountUiState())
    val uiState = state.asStateFlow()

    private fun run(onSuccess: () -> Unit = {}, action: suspend () -> AccountResult) {
        if (state.value.busy) return
        state.value = AccountUiState(busy = true)
        viewModelScope.launch {
            when (val result = action()) {
                AccountResult.Success -> { state.value = AccountUiState(); onSuccess() }
                is AccountResult.Failure -> state.value = AccountUiState(error = result.message)
            }
        }
    }

    private fun fail(message: String) { state.value = AccountUiState(error = message) }

    private fun signInProblem(email: String, password: String) =
        AccountValidator.email(email) ?: "Escribe la contraseña.".takeIf { password.isEmpty() }

    fun signIn(email: String, password: String) {
        val problem = signInProblem(email, password)
        if (problem != null) fail(problem) else run { account.signIn(email, password) }
    }

    fun signInWithFirebase(email: String, password: String) {
        val problem = signInProblem(email, password)
        if (problem != null) fail(problem) else run { account.signInWithFirebase(email, password) }
    }

    fun register(family: String, email: String, password: String, profile: String) {
        val problem = AccountValidator.familyName(family) ?: AccountValidator.email(email)
            ?: AccountValidator.newPassword(password) ?: AccountValidator.profileName(profile)
        if (problem != null) fail(problem) else run { account.register(family, email, password, profile) }
    }

    fun addProfile(name: String, onAdded: () -> Unit) {
        val problem = AccountValidator.profileName(name)
        if (problem != null) fail(problem) else run(onAdded) { account.addProfile(name) }
    }

    fun clearError() = state.update { it.copy(error = null) }
    fun choose(profile: Profile) { viewModelScope.launch { account.chooseProfile(profile.id) } }
    fun switchProfile() { viewModelScope.launch { account.switchProfile() } }
    fun signOut() { viewModelScope.launch { account.signOut() } }
}

package com.homelab.app.ui.unraid

import android.content.Context
import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.homelab.app.R
import com.homelab.app.data.repository.ServicesRepository
import com.homelab.app.data.repository.UnraidDashboardSnapshot
import com.homelab.app.data.repository.UnraidRepository
import com.homelab.app.domain.model.ServiceInstance
import com.homelab.app.util.ErrorHandler
import com.homelab.app.util.ServiceType
import com.homelab.app.util.UiState
import dagger.hilt.android.lifecycle.HiltViewModel
import dagger.hilt.android.qualifiers.ApplicationContext
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.launch
import javax.inject.Inject

@HiltViewModel
class UnraidViewModel
    @Inject
    constructor(
        private val repository: UnraidRepository,
        private val servicesRepository: ServicesRepository,
        savedStateHandle: SavedStateHandle,
        @param:ApplicationContext private val context: Context,
    ) : ViewModel() {
        val instanceId: String = checkNotNull(savedStateHandle["instanceId"])

        private val _uiState = MutableStateFlow<UiState<UnraidDashboardSnapshot>>(UiState.Loading)
        val uiState: StateFlow<UiState<UnraidDashboardSnapshot>> = _uiState.asStateFlow()

        private val _isRefreshing = MutableStateFlow(false)
        val isRefreshing: StateFlow<Boolean> = _isRefreshing.asStateFlow()

        val instances: StateFlow<List<ServiceInstance>> =
            servicesRepository.instancesByType
                .map { it[ServiceType.UNRAID].orEmpty() }
                .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), emptyList())

        private val _busy = MutableStateFlow(false)
        val busy = _busy.asStateFlow()
        private val _actionError = MutableStateFlow<String?>(null)
        val actionError = _actionError.asStateFlow()

        init {
            fetchDashboard(forceLoading = true)
        }

        fun clearActionError() {
            _actionError.value = null
        }

        fun containerAction(
            id: String,
            action: String,
        ) = perform { repository.containerAction(instanceId, id, action) }

        fun vmAction(
            id: String,
            action: String,
        ) = perform { repository.vmAction(instanceId, id, action) }

        fun setArrayState(start: Boolean) = perform { repository.setArrayState(instanceId, start) }

        fun parityAction(action: String) = perform { repository.parityAction(instanceId, action) }

        private fun perform(action: suspend () -> Unit) {
            if (_isRefreshing.value || !_busy.compareAndSet(false, true)) return
            viewModelScope.launch {
                try {
                    action()
                    reload(false)
                } catch (e: CancellationException) {
                    throw e
                } catch (e: Exception) {
                    _actionError.value = e.message ?: context.getString(R.string.unraid_failed)
                } finally {
                    _busy.value = false
                }
            }
        }

        fun fetchDashboard(forceLoading: Boolean = false) {
            if (_busy.value || _isRefreshing.value) return
            viewModelScope.launch { reload(forceLoading) }
        }

        private suspend fun reload(forceLoading: Boolean) {
            if (forceLoading || _uiState.value !is UiState.Success) {
                _uiState.value = UiState.Loading
            }
            _isRefreshing.value = true
            try {
                val data = repository.getDashboard(instanceId)
                _uiState.value = UiState.Success(data)
                servicesRepository.markInstanceReachable(instanceId)
            } catch (error: Exception) {
                _uiState.value =
                    UiState.Error(
                        message = ErrorHandler.getMessage(context, error),
                        retryAction = { fetchDashboard(forceLoading = true) },
                    )
            } finally {
                _isRefreshing.value = false
            }
        }

        fun setPreferredInstance(newInstanceId: String) {
            viewModelScope.launch {
                servicesRepository.setPreferredInstance(ServiceType.UNRAID, newInstanceId)
            }
        }
    }

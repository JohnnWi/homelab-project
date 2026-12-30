package com.homelab.app.ui.homeassistant

import android.content.Context
import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.homelab.app.data.repository.HomeAssistantDashboardSnapshot
import com.homelab.app.data.repository.HomeAssistantEntity
import com.homelab.app.data.repository.HomeAssistantRepository
import com.homelab.app.data.repository.ServicesRepository
import com.homelab.app.domain.model.ServiceInstance
import com.homelab.app.util.ErrorHandler
import com.homelab.app.util.ServiceType
import com.homelab.app.util.UiState
import dagger.hilt.android.lifecycle.HiltViewModel
import dagger.hilt.android.qualifiers.ApplicationContext
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import javax.inject.Inject

@HiltViewModel
class HomeAssistantViewModel
    @Inject
    constructor(
        private val repository: HomeAssistantRepository,
        private val servicesRepository: ServicesRepository,
        savedStateHandle: SavedStateHandle,
        @param:ApplicationContext private val context: Context,
    ) : ViewModel() {
        val instanceId: String = checkNotNull(savedStateHandle["instanceId"])

        private val _uiState = MutableStateFlow<UiState<HomeAssistantDashboardSnapshot>>(UiState.Loading)
        val uiState: StateFlow<UiState<HomeAssistantDashboardSnapshot>> = _uiState.asStateFlow()

        private val _isRefreshing = MutableStateFlow(false)
        val isRefreshing: StateFlow<Boolean> = _isRefreshing.asStateFlow()

        val instances: StateFlow<List<ServiceInstance>> =
            servicesRepository.instancesByType
                .map { it[ServiceType.HOME_ASSISTANT].orEmpty() }
                .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), emptyList())

        private val refreshMutex = Mutex()
        private val _busyEntities = MutableStateFlow<Set<String>>(emptySet())
        val busyEntities = _busyEntities.asStateFlow()
        private val _actionError = MutableStateFlow<String?>(null)
        val actionError = _actionError.asStateFlow()

        init {
            fetchDashboard(forceLoading = true)
        }

        fun clearActionError() {
            _actionError.value = null
        }

        fun performAction(
            entity: HomeAssistantEntity,
            service: String,
        ) {
            if (entity.id in _busyEntities.value) return
            _busyEntities.value += entity.id
            viewModelScope.launch {
                try {
                    repository.callService(instanceId, entity.domain, service, entity.id)
                    refreshDashboard(forceLoading = false)
                } catch (error: kotlinx.coroutines.CancellationException) {
                    throw error
                } catch (error: Exception) {
                    _actionError.value = ErrorHandler.getMessage(context, error)
                } finally {
                    _busyEntities.value -= entity.id
                }
            }
        }

        fun fetchDashboard(forceLoading: Boolean = false) {
            viewModelScope.launch { refreshDashboard(forceLoading) }
        }

        private suspend fun refreshDashboard(forceLoading: Boolean) {
            refreshMutex.withLock {
                if (forceLoading || _uiState.value !is UiState.Success) {
                    _uiState.value = UiState.Loading
                }
                _isRefreshing.value = true
                try {
                    val data = repository.getDashboard(instanceId)
                    _uiState.value = UiState.Success(data)
                    servicesRepository.markInstanceReachable(instanceId)
                } catch (error: kotlinx.coroutines.CancellationException) {
                    throw error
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
        }

        fun setPreferredInstance(newInstanceId: String) {
            viewModelScope.launch {
                servicesRepository.setPreferredInstance(ServiceType.HOME_ASSISTANT, newInstanceId)
            }
        }
    }

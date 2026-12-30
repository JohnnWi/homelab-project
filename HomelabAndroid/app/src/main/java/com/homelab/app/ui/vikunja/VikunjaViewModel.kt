package com.homelab.app.ui.vikunja

import android.content.Context
import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.homelab.app.R
import com.homelab.app.data.repository.ServicesRepository
import com.homelab.app.data.repository.VikunjaDashboardSnapshot
import com.homelab.app.data.repository.VikunjaRepository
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
import javax.inject.Inject

@HiltViewModel
class VikunjaViewModel
    @Inject
    constructor(
        private val repository: VikunjaRepository,
        private val servicesRepository: ServicesRepository,
        savedStateHandle: SavedStateHandle,
        @param:ApplicationContext private val context: Context,
    ) : ViewModel() {
        val instanceId: String = checkNotNull(savedStateHandle["instanceId"])

        private val _uiState = MutableStateFlow<UiState<VikunjaDashboardSnapshot>>(UiState.Loading)
        val uiState: StateFlow<UiState<VikunjaDashboardSnapshot>> = _uiState.asStateFlow()

        private val _isRefreshing = MutableStateFlow(false)
        val isRefreshing: StateFlow<Boolean> = _isRefreshing.asStateFlow()

        val instances: StateFlow<List<ServiceInstance>> =
            servicesRepository.instancesByType
                .map { it[ServiceType.VIKUNJA].orEmpty() }
                .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), emptyList())

        init {
            fetchDashboard(forceLoading = true)
        }

        fun fetchDashboard(forceLoading: Boolean = false) = refresh(forceLoading)

        fun addTask(
            projectId: Long,
            title: String,
        ) = refresh {
            repository.addTask(instanceId, projectId, title)
        }

        fun setDone(
            record: com.homelab.app.data.repository.VikunjaTaskRecord,
            done: Boolean,
        ) = refresh {
            repository.setDone(instanceId, record, done)
        }

        private fun refresh(
            forceLoading: Boolean = false,
            write: suspend () -> Unit = {},
        ) {
            if (!_isRefreshing.compareAndSet(false, true)) return
            viewModelScope.launch {
                if (forceLoading || _uiState.value !is UiState.Success) {
                    _uiState.value = UiState.Loading
                }
                try {
                    loadDashboard(write)
                } finally {
                    _isRefreshing.value = false
                }
            }
        }

        private suspend fun loadDashboard(write: suspend () -> Unit) {
            try {
                write()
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
            }
        }

        fun setPreferredInstance(newInstanceId: String) {
            viewModelScope.launch {
                servicesRepository.setPreferredInstance(ServiceType.VIKUNJA, newInstanceId)
            }
        }
    }

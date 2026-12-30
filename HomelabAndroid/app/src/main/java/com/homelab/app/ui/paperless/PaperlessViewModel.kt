package com.homelab.app.ui.paperless

import android.content.Context
import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.homelab.app.R
import com.homelab.app.data.repository.PaperlessDashboardSnapshot
import com.homelab.app.data.repository.PaperlessRepository
import com.homelab.app.data.repository.ServicesRepository
import com.homelab.app.domain.model.ServiceInstance
import com.homelab.app.util.ErrorHandler
import com.homelab.app.util.ServiceType
import com.homelab.app.util.UiState
import dagger.hilt.android.lifecycle.HiltViewModel
import dagger.hilt.android.qualifiers.ApplicationContext
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.receiveAsFlow
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.launch
import org.json.JSONObject
import javax.inject.Inject

@HiltViewModel
class PaperlessViewModel
    @Inject
    constructor(
        private val repository: PaperlessRepository,
        private val servicesRepository: ServicesRepository,
        savedStateHandle: SavedStateHandle,
        @param:ApplicationContext private val context: Context,
    ) : ViewModel() {
        val instanceId: String = checkNotNull(savedStateHandle["instanceId"])

        private val _uiState = MutableStateFlow<UiState<PaperlessDashboardSnapshot>>(UiState.Loading)
        val uiState: StateFlow<UiState<PaperlessDashboardSnapshot>> = _uiState.asStateFlow()

        private val _isRefreshing = MutableStateFlow(false)
        val isRefreshing: StateFlow<Boolean> = _isRefreshing.asStateFlow()

        val instances: StateFlow<List<ServiceInstance>> =
            servicesRepository.instancesByType
                .map { it[ServiceType.PAPERLESS].orEmpty() }
                .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), emptyList())

        init {
            fetchDashboard(forceLoading = true)
        }

        private val messages = Channel<String>(Channel.BUFFERED)
        val actionMessages = messages.receiveAsFlow()

        fun assignCorrespondent(
            id: Long,
            value: Long,
        ) = edit(id, "set_correspondent", JSONObject().put("correspondent", value))

        fun assignDocumentType(
            id: Long,
            value: Long,
        ) = edit(id, "set_document_type", JSONObject().put("document_type", value))

        fun reprocess(id: Long) = edit(id, "reprocess", null)

        private fun edit(
            id: Long,
            method: String,
            parameters: JSONObject?,
        ) {
            if (!_isRefreshing.compareAndSet(false, true)) return
            viewModelScope.launch {
                try {
                    repository.bulkEdit(instanceId, id, method, parameters)
                    messages.send(context.getString(R.string.paperless_action_accepted))
                    loadDashboard()
                } catch (error: kotlinx.coroutines.CancellationException) {
                    throw error
                } catch (error: Exception) {
                    messages.send(ErrorHandler.getMessage(context, error))
                } finally {
                    _isRefreshing.value = false
                }
            }
        }

        fun fetchDashboard(forceLoading: Boolean = false) {
            if (!_isRefreshing.compareAndSet(false, true)) return
            viewModelScope.launch {
                if (forceLoading || _uiState.value !is UiState.Success) {
                    _uiState.value = UiState.Loading
                }
                try {
                    loadDashboard()
                } finally {
                    _isRefreshing.value = false
                }
            }
        }

        private suspend fun loadDashboard() {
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
            }
        }

        fun setPreferredInstance(newInstanceId: String) {
            viewModelScope.launch {
                servicesRepository.setPreferredInstance(ServiceType.PAPERLESS, newInstanceId)
            }
        }
    }

package com.homelab.app.ui.jellyfin

import android.content.Context
import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.homelab.app.R
import com.homelab.app.data.repository.JellyfinDashboardSnapshot
import com.homelab.app.data.repository.JellyfinRepository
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
import javax.inject.Inject

@HiltViewModel
class JellyfinViewModel
    @Inject
    constructor(
        private val repository: JellyfinRepository,
        private val servicesRepository: ServicesRepository,
        savedStateHandle: SavedStateHandle,
        @param:ApplicationContext private val context: Context,
    ) : ViewModel() {
        val instanceId: String = checkNotNull(savedStateHandle["instanceId"])

        private val _uiState = MutableStateFlow<UiState<JellyfinDashboardSnapshot>>(UiState.Loading)
        val uiState: StateFlow<UiState<JellyfinDashboardSnapshot>> = _uiState.asStateFlow()

        private val _isRefreshing = MutableStateFlow(false)
        val isRefreshing: StateFlow<Boolean> = _isRefreshing.asStateFlow()

        private val _actionBusy = MutableStateFlow(false)
        val actionBusy = _actionBusy.asStateFlow()
        private val messages = Channel<String>(Channel.BUFFERED)
        val actionMessages = messages.receiveAsFlow()

        fun pauseSession(id: String) = runAction { repository.pauseSession(instanceId, id) }

        fun resumeSession(id: String) = runAction { repository.resumeSession(instanceId, id) }

        fun stopSession(id: String) = runAction { repository.stopSession(instanceId, id) }

        fun refreshLibrary() = runAction(scan = true) { repository.refreshLibrary(instanceId) }

        private fun runAction(
            scan: Boolean = false,
            action: suspend () -> Unit,
        ) {
            if (_isRefreshing.value || !_actionBusy.compareAndSet(false, true)) return
            viewModelScope.launch {
                try {
                    action()
                    if (scan) {
                        messages.send(context.getString(R.string.jellyfin_scan_started))
                    } else {
                        fetchDashboard()
                    }
                } catch (error: kotlinx.coroutines.CancellationException) {
                    throw error
                } catch (error: JellyfinRepository.HttpStatusException) {
                    messages.send(error.message ?: context.getString(R.string.error_network))
                } catch (error: Exception) {
                    messages.send(ErrorHandler.getMessage(context, error))
                } finally {
                    _actionBusy.value = false
                }
            }
        }

        val instances: StateFlow<List<ServiceInstance>> =
            servicesRepository.instancesByType
                .map { it[ServiceType.JELLYFIN].orEmpty() }
                .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), emptyList())

        init {
            fetchDashboard(forceLoading = true)
        }

        fun fetchDashboard(forceLoading: Boolean = false) {
            viewModelScope.launch {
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
                servicesRepository.setPreferredInstance(ServiceType.JELLYFIN, newInstanceId)
            }
        }
    }

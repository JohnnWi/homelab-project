package com.homelab.app.ui.media

import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.homelab.app.data.repository.MediaArrAction
import com.homelab.app.data.repository.MediaArrActionResult
import com.homelab.app.data.repository.MediaArrRepository
import com.homelab.app.data.repository.MediaArrRequestConfiguration
import com.homelab.app.data.repository.MediaArrRequestConfigurationRequiredException
import com.homelab.app.data.repository.MediaArrRequestSelection
import com.homelab.app.data.repository.MediaArrSearchResultItem
import com.homelab.app.data.repository.MediaArrSnapshot
import com.homelab.app.data.repository.ServiceInstancesRepository
import com.homelab.app.domain.model.ServiceInstance
import com.homelab.app.util.ServiceType
import dagger.hilt.android.lifecycle.HiltViewModel
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.launch
import javax.inject.Inject

@HiltViewModel
class MediaServiceDashboardViewModel
    @Inject
    constructor(
        savedStateHandle: SavedStateHandle,
        private val mediaArrRepository: MediaArrRepository,
        private val serviceInstancesRepository: ServiceInstancesRepository,
    ) : ViewModel() {
        internal suspend fun bazarrPage(
            instance: ServiceInstance,
            route: String,
        ) = mediaArrRepository.bazarrPage(instance, route)

        internal suspend fun bazarrAction(
            instance: ServiceInstance,
            action: com.homelab.app.data.repository.BazarrAction,
        ) = mediaArrRepository.bazarrAction(instance, action)

        data class PendingRequestConfiguration(
            val item: MediaArrSearchResultItem,
            val configuration: MediaArrRequestConfiguration,
        )

        private val instanceId: String =
            savedStateHandle.get<String>("instanceId")
                ?: throw IllegalStateException("Missing instanceId")

        val serviceType: ServiceType =
            savedStateHandle
                .get<String>("serviceType")
                ?.let(ServiceType::valueOf)
                ?: ServiceType.UNKNOWN

        private val _snapshot = MutableStateFlow<MediaArrSnapshot?>(null)
        val snapshot: StateFlow<MediaArrSnapshot?> = _snapshot

        private val _instance = MutableStateFlow<ServiceInstance?>(null)
        val instance: StateFlow<ServiceInstance?> = _instance

        private val _isLoading = MutableStateFlow(false)
        val isLoading: StateFlow<Boolean> = _isLoading

        private val _error = MutableStateFlow<String?>(null)
        val error: StateFlow<String?> = _error

        private val _lastActionMessage = MutableStateFlow<MediaArrActionResult?>(null)
        val lastActionMessage: StateFlow<MediaArrActionResult?> = _lastActionMessage

        private val _searchResults = MutableStateFlow<List<MediaArrSearchResultItem>>(emptyList())
        val searchResults: StateFlow<List<MediaArrSearchResultItem>> = _searchResults

        private val _isSearching = MutableStateFlow(false)
        val isSearching: StateFlow<Boolean> = _isSearching

        private val _searchError = MutableStateFlow<String?>(null)
        val searchError: StateFlow<String?> = _searchError

        private val _lastSearchQuery = MutableStateFlow("")
        val lastSearchQuery: StateFlow<String> = _lastSearchQuery

        private val _pendingRequestConfiguration = MutableStateFlow<PendingRequestConfiguration?>(null)
        val pendingRequestConfiguration: StateFlow<PendingRequestConfiguration?> = _pendingRequestConfiguration

        fun load() {
            if (_isLoading.value) return
            viewModelScope.launch {
                _isLoading.value = true
                _error.value = null
                try {
                    _instance.value = serviceInstancesRepository.getInstance(instanceId)
                    _snapshot.value = mediaArrRepository.loadSnapshot(instanceId)
                } catch (error: Exception) {
                    _error.value = error.message ?: "Failed to load media snapshot"
                } finally {
                    _isLoading.value = false
                }
            }
        }

        fun runAction(action: MediaArrAction) {
            if (_isLoading.value) return
            viewModelScope.launch {
                _isLoading.value = true
                _error.value = null
                _lastActionMessage.value = null
                try {
                    _lastActionMessage.value = mediaArrRepository.runAction(instanceId, action)
                    _snapshot.value = mediaArrRepository.loadSnapshot(instanceId)
                } catch (error: Exception) {
                    _error.value = error.message ?: "Action failed"
                } finally {
                    _isLoading.value = false
                }
            }
        }

        fun runQbTorrentAction(
            hash: String,
            name: String?,
            action: MediaArrAction,
        ) {
            if (_isLoading.value) return
            viewModelScope.launch {
                _isLoading.value = true
                _error.value = null
                _lastActionMessage.value = null
                try {
                    _lastActionMessage.value =
                        mediaArrRepository.runQbittorrentTorrentAction(
                            instanceId = instanceId,
                            torrentHash = hash,
                            torrentName = name,
                            action = action,
                        )
                    _snapshot.value = mediaArrRepository.loadSnapshot(instanceId)
                } catch (error: Exception) {
                    _error.value = error.message ?: "Action failed"
                } finally {
                    _isLoading.value = false
                }
            }
        }

        fun runJellyseerrRequestAction(
            requestId: Int,
            title: String?,
            approve: Boolean,
        ) {
            if (_isLoading.value) return
            viewModelScope.launch {
                _isLoading.value = true
                _error.value = null
                _lastActionMessage.value = null
                try {
                    _lastActionMessage.value =
                        mediaArrRepository.runJellyseerrRequestAction(
                            instanceId = instanceId,
                            requestId = requestId,
                            title = title,
                            approve = approve,
                        )
                    _snapshot.value = mediaArrRepository.loadSnapshot(instanceId)
                } catch (error: Exception) {
                    _error.value = error.message ?: "Action failed"
                } finally {
                    _isLoading.value = false
                }
            }
        }

        fun destroyFlaresolverrSession(sessionId: String) {
            if (_isLoading.value) return
            viewModelScope.launch {
                _isLoading.value = true
                _error.value = null
                _lastActionMessage.value = null
                try {
                    _lastActionMessage.value = mediaArrRepository.destroyFlaresolverrSession(instanceId, sessionId)
                    _snapshot.value = mediaArrRepository.loadSnapshot(instanceId)
                } catch (error: Exception) {
                    _error.value = error.message ?: "Action failed"
                } finally {
                    _isLoading.value = false
                }
            }
        }

        fun consumeActionMessage() {
            _lastActionMessage.value = null
        }

        fun clearError() {
            _error.value = null
        }

        fun search(query: String) {
            val normalized = query.trim()
            _lastSearchQuery.value = normalized
            if (normalized.length < 2) {
                _searchResults.value = emptyList()
                _searchError.value = null
                _isSearching.value = false
                return
            }
            if (_isSearching.value) return

            viewModelScope.launch {
                _isSearching.value = true
                _searchError.value = null
                try {
                    _searchResults.value = mediaArrRepository.searchContent(instanceId, normalized)
                } catch (error: Exception) {
                    _searchError.value = error.message ?: "Search failed"
                    _searchResults.value = emptyList()
                } finally {
                    _isSearching.value = false
                }
            }
        }

        fun clearSearch() {
            _lastSearchQuery.value = ""
            _searchResults.value = emptyList()
            _searchError.value = null
            _isSearching.value = false
        }

        fun requestSearchResult(item: MediaArrSearchResultItem) {
            if (_isLoading.value) return
            viewModelScope.launch {
                _isLoading.value = true
                _error.value = null
                _lastActionMessage.value = null
                try {
                    _lastActionMessage.value = mediaArrRepository.requestSearchResult(instanceId, item)
                    _snapshot.value = mediaArrRepository.loadSnapshot(instanceId)
                    _pendingRequestConfiguration.value = null
                } catch (error: MediaArrRequestConfigurationRequiredException) {
                    _pendingRequestConfiguration.value =
                        PendingRequestConfiguration(
                            item = item,
                            configuration = error.configuration,
                        )
                } catch (error: Exception) {
                    _error.value = error.message ?: "Request failed"
                } finally {
                    _isLoading.value = false
                }
            }
        }

        fun confirmRequestConfiguration(selection: MediaArrRequestSelection) {
            val pending = _pendingRequestConfiguration.value ?: return
            if (_isLoading.value) return
            viewModelScope.launch {
                _isLoading.value = true
                _error.value = null
                _lastActionMessage.value = null
                try {
                    _lastActionMessage.value =
                        mediaArrRepository.requestSearchResult(
                            instanceId = instanceId,
                            item = pending.item,
                            selection = selection,
                        )
                    _snapshot.value = mediaArrRepository.loadSnapshot(instanceId)
                    _pendingRequestConfiguration.value = null
                } catch (error: MediaArrRequestConfigurationRequiredException) {
                    _pendingRequestConfiguration.value = pending.copy(configuration = error.configuration)
                } catch (error: Exception) {
                    _error.value = error.message ?: "Request failed"
                } finally {
                    _isLoading.value = false
                }
            }
        }

        fun dismissPendingRequestConfiguration() {
            _pendingRequestConfiguration.value = null
        }
    }

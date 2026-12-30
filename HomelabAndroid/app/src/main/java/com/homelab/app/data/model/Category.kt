package com.homelab.app.data.model

import kotlinx.serialization.Serializable
import java.util.UUID

@Serializable
data class Category(
    val id: String = UUID.randomUUID().toString(),
    val name: String,
    val icon: String = "",
    val color: String? = null,
    val sortOrder: Int = 0,
)

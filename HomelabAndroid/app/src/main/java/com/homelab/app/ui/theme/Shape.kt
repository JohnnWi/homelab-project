package com.homelab.app.ui.theme

import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Shapes
import androidx.compose.ui.unit.dp

/** The corner scale. A shape nested in another one always uses a smaller step. */
object Radius {
    /** Bars and chart marks. */
    val mark = 4.dp

    /** Chips, badges, small thumbnails. */
    val chip = 8.dp

    /** Icon tiles, metric tiles, rows inside a panel. */
    val tile = 12.dp

    /** Text fields, buttons, secondary cards. */
    val field = 16.dp

    /** Panels: the main container of every screen. */
    val panel = 20.dp

    /** Dialogs and bottom sheets. */
    val sheet = 28.dp
}

val ChipShape = RoundedCornerShape(Radius.chip)
val TileShape = RoundedCornerShape(Radius.tile)
val FieldShape = RoundedCornerShape(Radius.field)
val PanelShape = RoundedCornerShape(Radius.panel)

val Shapes =
    Shapes(
        extraSmall = ChipShape,
        small = TileShape,
        medium = FieldShape,
        large = PanelShape,
        extraLarge = RoundedCornerShape(Radius.sheet),
    )

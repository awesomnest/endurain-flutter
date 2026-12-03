package com.endurain.endurain.wear

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.wear.compose.material3.MaterialTheme
import androidx.wear.compose.material3.Text
import kotlin.math.cos
import kotlin.math.roundToInt

/**
 * Extra pager page in [ActiveScreen] when a synced GPX breadcrumb route is
 * active: renders the route polyline, live user dot, remaining distance, and
 * an off-route (> 40m) warning banner.
 */
@Composable
internal fun BreadcrumbPage(
    route: WatchRoute,
    status: BreadcrumbStatus?,
    contentPadding: PaddingValues,
) {
    val resources = LocalResources.current
    val routeColor = MaterialTheme.colorScheme.primary
    val completedColor = Color(0xFF66BB6A)
    val offRouteColor = Color(0xFFEF5350)
    val dotColor = if (status?.isOffRoute == true) offRouteColor else Color.White

    CenteredColumn(contentPadding, Arrangement.spacedBy(4.dp, Alignment.CenterVertically)) {
        Text(
            text = route.name,
            style = MaterialTheme.typography.labelSmall,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            maxLines = 1,
        )
        Canvas(
            modifier = Modifier.fillMaxWidth().height(104.dp),
        ) {
            val points = route.points
            if (points.size < 2) return@Canvas
            val meanLat = points.map { it.latitude }.average()
            val cosLat = cos(Math.toRadians(meanLat)).coerceAtLeast(0.01)

            val projected =
                points.map { pt ->
                    (pt.longitude * cosLat) to pt.latitude
                }
            val minX = projected.minOf { it.first }
            val maxX = projected.maxOf { it.first }
            val minY = projected.minOf { it.second }
            val maxY = projected.maxOf { it.second }
            val spanX = maxOf(maxX - minX, 1e-6)
            val spanY = maxOf(maxY - minY, 1e-6)

            val pad = 12f
            val drawWidth = (size.width - pad * 2f).coerceAtLeast(1f)
            val drawHeight = (size.height - pad * 2f).coerceAtLeast(1f)
            val scale = minOf(drawWidth / spanX.toFloat(), drawHeight / spanY.toFloat())
            val offsetX = (size.width - spanX.toFloat() * scale) / 2f
            val offsetY = (size.height - spanY.toFloat() * scale) / 2f

            fun toCanvas(lat: Double, lon: Double): Offset {
                val x = offsetX + ((lon * cosLat - minX).toFloat() * scale)
                val y = offsetY + ((maxY - lat).toFloat() * scale)
                return Offset(x, y)
            }

            val fullPath = Path()
            points.forEachIndexed { idx, pt ->
                val p = toCanvas(pt.latitude, pt.longitude)
                if (idx == 0) fullPath.moveTo(p.x, p.y) else fullPath.lineTo(p.x, p.y)
            }
            drawPath(
                path = fullPath,
                color = routeColor.copy(alpha = 0.55f),
                style = Stroke(width = 4f, cap = StrokeCap.Round, join = StrokeJoin.Round),
            )

            if (status != null && status.nearestPointIndex > 0) {
                val donePath = Path()
                val endIdx = status.nearestPointIndex.coerceAtMost(points.lastIndex)
                for (i in 0..endIdx) {
                    val p = toCanvas(points[i].latitude, points[i].longitude)
                    if (i == 0) donePath.moveTo(p.x, p.y) else donePath.lineTo(p.x, p.y)
                }
                drawPath(
                    path = donePath,
                    color = completedColor,
                    style = Stroke(width = 5f, cap = StrokeCap.Round, join = StrokeJoin.Round),
                )
            }

            if (status != null) {
                val live = toCanvas(status.currentLatitude, status.currentLongitude)
                drawCircle(color = dotColor.copy(alpha = 0.3f), radius = 11f, center = live)
                drawCircle(color = dotColor, radius = 6f, center = live)
            }
        }
        when {
            status == null -> FootnoteText(stringResource(R.string.route_waiting_gps), maxLines = 1)
            status.isOffRoute ->
                Text(
                    text = stringResource(R.string.route_off_route, status.distanceFromRouteMeters.roundToInt()),
                    style = MaterialTheme.typography.labelMedium,
                    color = offRouteColor,
                    maxLines = 1,
                )
            else ->
                FootnoteText(
                    stringResource(R.string.route_remaining, resources.distanceText(status.remainingDistanceMeters)),
                    maxLines = 1,
                )
        }
    }
}

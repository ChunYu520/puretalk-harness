package io.github.yukiykchen.dsh.ui

import com.tencent.kuikly.core.reactive.handler.observable
import io.github.yukiykchen.dsh.model.DshSessionUsage

/** Session token/turn stats rendered in the composer status strip. */

object DshUsageStats {
    var turns by observable(0)
        private set
    var steps by observable(0)
        private set
    var tokensPerSecond by observable(0.0)
        private set
    var totalTokens by observable(0.0)
        private set
    var cacheHitPercent by observable(0.0)
        private set
    var contextPercent by observable(0.0)
        private set

    fun update(sessionId: String, usage: DshSessionUsage?) {
        if (usage == null) {
            turns = 0
            steps = 0
            tokensPerSecond = 0.0
            totalTokens = 0.0
            cacheHitPercent = 0.0
            contextPercent = 0.0
            return
        }
        turns = usage.turns
        steps = usage.steps
        tokensPerSecond = usage.tokensPerSecond
        totalTokens = usage.totalTokens.toDouble()
        cacheHitPercent = usage.cacheHitPercent
        contextPercent = usage.contextPercent
    }
}

fun dshCompactTokens(value: Long): String = when {
    value >= 1_000_000_000L -> "${value / 1_000_000_000L}B"
    value >= 1_000_000L -> "${value / 1_000_000L}M"
    value >= 1_000L -> "${value / 1_000L}K"
    else -> value.toString()
}

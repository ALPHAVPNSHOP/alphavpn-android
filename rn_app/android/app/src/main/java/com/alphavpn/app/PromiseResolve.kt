package com.alphavpn.app

import com.facebook.react.bridge.Arguments
import com.facebook.react.bridge.Promise

/**
 * Promise.resolve принимает только примитивы и нативные структуры: Kotlin Map/List
 * роняют процесс с «Cannot convert argument of type class java.util.LinkedHashMap».
 */
@Suppress("UNCHECKED_CAST")
internal fun Promise.resolveAny(value: Any?) {
    resolve(
        when (value) {
            is Map<*, *> -> Arguments.makeNativeMap(value as Map<String, Any?>)
            is List<*> -> Arguments.makeNativeArray(value)
            is Array<*> -> Arguments.makeNativeArray(value.toList())
            else -> value
        },
    )
}

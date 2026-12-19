/*
 * SPDX-FileCopyrightText: 2026 mtorn <https://github.com/mtorn>
 * SPDX-License-Identifier: MIT
 *
 * HueApiClient.qml - Bridge API client and request helpers.
 *
 * Uses Hue v1 endpoints over HTTP to avoid self-signed cert prompts.
 */

import QtQuick
import QtQml

import "HueConversions.js" as HueConv

QtObject {
    id: hueApi

    property string bridgeIp: ""

    property string username: ""

    property string status: "Disconnected"

    property bool discoveryInFlight: false

    property int discoveryCooldownUntil: 0

    property int discoveryMinIntervalSeconds: 10

    property int discoveryCooldownSeconds: 60

    property int requestTimeoutMs: 10000

    property var lightsModel: null

    property var roomsModel: null

    property var scenesModel: null

    property bool allLightsOn: false

    signal bridgeDiscovered(string ip)

    signal pairingSuccess(string username)

    signal pairingError(string message)

    signal discoveryError(string message)

    signal requestError(string endpoint, string message)

    signal dataRefreshed()
    signal roomsRefreshed()
    signal scenesRefreshed()

    function _findModelIndexById(model, itemId) {
        if (!model) {
            return -1
        }

        for (var i = 0; i < model.count; i++) {
            if (model.get(i).id === itemId) {
                return i
            }
        }

        return -1
    }

    function scheduleRefresh() {
        if (!bridgeIp || !username) {
            return
        }

        refreshTimer.restart()
    }

    function discoverBridge() {
        var now = _nowSeconds()
        if (discoveryInFlight) {
            discoveryError("Discovery already in progress.")
            return
        }
        if (now < discoveryCooldownUntil) {
            var remaining = discoveryCooldownUntil - now
            status = "Discovery Rate Limited"
            discoveryError("Discovery is rate-limited. Try again in " + remaining + "s or enter the bridge IP manually.")
            return
        }

        discoveryInFlight = true
        discoveryCooldownUntil = now + discoveryMinIntervalSeconds
        status = "Discovering..."
        var xhr = new XMLHttpRequest()
        var finished = false

        function finishDiscovery() {
            if (finished) return false
                finished = true
                discoveryInFlight = false
                return true
        }

        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE) {
                if (!finishDiscovery()) return
                    if (xhr.status === 200) {
                        try {
                            var response = JSON.parse(xhr.responseText)
                            if (response.length > 0) {
                                var ip = response[0].internalipaddress
                                bridgeDiscovered(ip)
                                status = "Bridge Found"
                            } else {
                                discoveryError("No Hue Bridge found on network.")
                                status = "Discovery Failed"
                            }
                        } catch (e) {
                            discoveryError("Failed to parse discovery response.")
                            status = "Discovery Failed"
                        }
                    } else if (xhr.status === 429) {
                        var retryAfter = _parseRetryAfter(xhr.getResponseHeader("Retry-After"))
                        var nowRate = _nowSeconds()
                        discoveryCooldownUntil = Math.max(discoveryCooldownUntil, nowRate + retryAfter)
                        status = "Discovery Rate Limited"
                        discoveryError("Discovery rate-limited by Hue service. Try again in " + retryAfter + "s or enter the bridge IP manually.")
                    } else if (xhr.status === 0) {
                        discoveryError("Discovery failed due to a network error.")
                        status = "Discovery Failed"
                    } else {
                        discoveryError("Discovery failed with status: " + xhr.status)
                        status = "Discovery Failed"
                    }
            }
        }

        xhr.onerror = function() {
            if (!finishDiscovery()) return
                discoveryError("Discovery failed due to a network error.")
                status = "Discovery Failed"
        }

        xhr.open("GET", "https://discovery.meethue.com/")
        xhr.send()
    }

    function _nowSeconds() {
        return Math.floor(Date.now() / 1000)
    }

    function _parseRetryAfter(header) {
        if (!header) return discoveryCooldownSeconds

            var asInt = parseInt(header, 10)
            if (!isNaN(asInt) && asInt > 0) return asInt

                var asDate = Date.parse(header)
                if (!isNaN(asDate)) {
                    var diff = Math.ceil((asDate - Date.now()) / 1000)
                    if (diff > 0) return diff
                }

                return discoveryCooldownSeconds
    }

    function _extractHueError(response) {
        if (!response || !Array.isArray(response)) {
            return null
        }

        for (var i = 0; i < response.length; i++) {
            var entry = response[i]
            if (entry && entry.error) {
                return entry.error
            }
        }

        return null
    }

    function _handleRequestFailure(endpoint, message, errorCallback, newStatus) {
        if (newStatus) {
            status = newStatus
        }

        requestError(endpoint, message)
        if (errorCallback) {
            errorCallback(message)
        }
    }

    function createUser(appName, deviceName) {
        if (!bridgeIp) {
            pairingError("Bridge IP not set.")
            return
        }

        status = "Pairing..."

        var xhr = new XMLHttpRequest()
        // Use the legacy /api endpoint to avoid TLS errors on the bridge.
        var url = "http://" + bridgeIp + "/api"

        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE) {
                if (xhr.status === 200) {
                    try {
                        var response = JSON.parse(xhr.responseText)
                        if (response.length > 0) {
                            if (response[0].success) {
                                var newUsername = response[0].success.username
                                pairingSuccess(newUsername)
                                status = "Paired"
                            } else if (response[0].error) {
                                var errType = response[0].error.type
                                if (errType === 101) {
                                    pairingError("Link button not pressed.")
                                    status = "Press Link Button"
                                } else {
                                    pairingError(response[0].error.description)
                                    status = "Pairing Error"
                                }
                            }
                        }
                    } catch (e) {
                        pairingError("Failed to parse pairing response.")
                        status = "Pairing Error"
                    }
                } else {
                    if (xhr.status === 0) {
                        pairingError("Network error - check bridge IP.")
                    } else {
                        pairingError("Request failed: " + xhr.status)
                    }
                    status = "Connection Failed"
                }
            }
        }

        xhr.open("POST", url)
        xhr.setRequestHeader("Content-Type", "application/json")
        var body = JSON.stringify({
            "devicetype": appName + "#" + deviceName
        })
        xhr.send(body)
    }

    function request(method, endpoint, body, callback, errorCallback) {
        if (!bridgeIp || !username) {
            return
        }

        var xhr = new XMLHttpRequest()
        // Stick to v1 HTTP endpoints for now; they work reliably on local bridges.
        var url = "http://" + bridgeIp + "/api/" + username + "/" + endpoint
        var finished = false
        function finishOnce() {
            if (finished) return false
                finished = true
                return true
        }

        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE) {
                if (!finishOnce()) return
                if (xhr.status === 200 || xhr.status === 201 || xhr.status === 204) {
                    var response = null
                    var responseText = xhr.responseText ? xhr.responseText.trim() : ""

                    if (responseText.length > 0) {
                        try {
                            response = JSON.parse(responseText)
                        } catch (e) {
                            _handleRequestFailure(endpoint, "Failed to parse response.", errorCallback)
                            return
                        }
                    }

                    var hueError = _extractHueError(response)
                    if (hueError) {
                        var hueMessage = hueError.description || ("Hue error " + hueError.type)
                        var nextStatus = hueError.type === 1 ? "Auth Failed" : ""
                        _handleRequestFailure(endpoint, hueMessage, errorCallback, nextStatus)
                        return
                    }

                    if (callback) {
                        callback(response)
                    }
                } else if (xhr.status === 403) {
                    _handleRequestFailure(endpoint, "Authentication failed.", errorCallback, "Auth Failed")
                } else if (xhr.status === 0) {
                    _handleRequestFailure(endpoint, "Network error.", errorCallback, "Connection Failed")
                } else {
                    _handleRequestFailure(endpoint, "Request failed: " + xhr.status, errorCallback)
                }
            }
        }

        xhr.onerror = function() {
            if (!finishOnce()) return
            _handleRequestFailure(endpoint, "Network error.", errorCallback, "Connection Failed")
        }

        xhr.ontimeout = function() {
            if (!finishOnce()) return
            _handleRequestFailure(endpoint, "Request timed out.", errorCallback, "Connection Failed")
        }

        xhr.open(method, url)
        xhr.timeout = requestTimeoutMs

        if (body) {
            xhr.setRequestHeader("Content-Type", "application/json")
            xhr.send(JSON.stringify(body))
        } else {
            xhr.send()
        }
    }

    function refreshData() {
        if (!bridgeIp || !username) return

        getLights()
        getRooms()
        getScenes()
    }

    function getLights() {
        request("GET", "lights", null, parseLights)
    }

    function parseLights(response) {
        if (!response) return
            if (!lightsModel) return

                var seen = Object.create(null)
                // Hue v1 returns an object keyed by light id.
                for (var id in response) {
                    if (response.hasOwnProperty(id)) {
                        seen[id] = true
                        var item = response[id]
                        var state = item.state || {}
                        var capabilities = item.capabilities && item.capabilities.control ? item.capabilities.control : {}
                        var name = item.name || "Unknown"
                        var onState = !!state.on
                        var brightness = state.bri !== undefined ? HueConv.briToPercent(state.bri) : 100
                        var supportsColor = !!capabilities.colorgamut || !!capabilities.colorgamuttype || ((state.hue !== undefined && state.sat !== undefined) || (state.xy && state.xy.length === 2))
                        var supportsTemperature = !!capabilities.ct || state.ct !== undefined
                        var defaultCt = HueConv.kelvinToMired(4000)

                        var currentColor = "#FFFF00"
                        var colorMode = state.colormode || (supportsTemperature ? "ct" : "hs")
                        var hue = state.hue !== undefined ? state.hue / 65535 : 0.1667
                        var sat = state.sat !== undefined ? state.sat / 254 : 1.0
                        var ct = state.ct !== undefined ? state.ct : defaultCt
                        if (colorMode === "hs" && state.hue !== undefined && state.sat !== undefined) {
                            currentColor = Qt.hsva(hue, sat, 1.0, 1.0)
                        } else if (colorMode === "ct" && supportsTemperature) {
                            currentColor = HueConv.ctToRgb(ct)
                        } else if (colorMode === "xy" && state.xy && state.xy.length === 2) {
                            var xy = state.xy
                            currentColor = HueConv.xyToRgb(xy[0], xy[1], brightness / 100)
                        }

                        updateModel(lightsModel, id, {
                            "id": id,
                            "name": name,
                            "on": onState,
                            "brightness": brightness,
                            "type": "light",
                            "color": (function(){
                                var cStr = String(currentColor).toUpperCase();
                                return cStr.length === 9 ? "#" + cStr.substring(3) : cStr;
                            })(),
                            "colorMode": colorMode,
                            "hue": hue,
                            "sat": sat,
                            "ct": ct,
                            "supportsColor": supportsColor,
                            "supportsTemperature": supportsTemperature
                        })
                    }
                }

                // Remove lights that no longer exist on the bridge.
                for (var i = lightsModel.count - 1; i >= 0; i--) {
                    var existingId = lightsModel.get(i).id
                    if (!seen[existingId]) {
                        lightsModel.remove(i)
                    }
                }

                _recomputeAllLightsOn()
                status = "Ready"
                dataRefreshed()
    }

    // Rooms are exposed as "groups" in the v1 API.

    function getRooms() {
        request("GET", "groups", null, parseRooms)
    }

    function parseRooms(response) {
        if (!response) return
            if (!roomsModel) return

                var seen = Object.create(null)
                // Hue v1 returns an object keyed by group id.
                for (var id in response) {
                    if (response.hasOwnProperty(id)) {
                        var item = response[id]
                        var name = item.name || "Unknown Room"
                        var lightIds = item.lights || []
                        var onState = item.state ? item.state.any_on : false
                        var brightness = item.action && item.action.bri ? HueConv.briToPercent(item.action.bri) : 0

                        var type = item.type || "Room"

                        seen[id] = true
                        updateModel(roomsModel, id, {
                            "id": id,
                            "name": name,
                            "lightIds": lightIds.join(","),
                            "lightCount": lightIds.length,
                            "type": type,
                            "on": onState,
                            "brightness": brightness
                        })
                    }
                }

                // Remove rooms that no longer exist on the bridge.
                for (var i = roomsModel.count - 1; i >= 0; i--) {
                    var existingId = roomsModel.get(i).id
                    if (!seen[existingId]) {
                        roomsModel.remove(i)
                    }
                }

                roomsRefreshed()
    }

    function getScenes() {
        request("GET", "scenes", null, parseScenes)
    }

    function parseScenes(response) {
        if (scenesModel) {
            var seen = Object.create(null)

            for (var id in response) {
                if (response.hasOwnProperty(id)) {
                    var scene = response[id]
                    var lightsArray = scene.lights || []
                    seen[id] = true

                    var sceneData = {
                        sceneId: id,
                        name: scene.name || "Unnamed Scene",
                        lightIds: lightsArray.join(","),
                        lightCount: lightsArray.length,
                        groupId: scene.group || "0"
                    }

                    var existingIndex = -1
                    for (var i = 0; i < scenesModel.count; i++) {
                        if (scenesModel.get(i).sceneId === id) {
                            existingIndex = i
                            break
                        }
                    }

                    if (existingIndex >= 0) {
                        scenesModel.set(existingIndex, sceneData)
                    } else {
                        scenesModel.append(sceneData)
                    }
                }
            }

            for (var j = scenesModel.count - 1; j >= 0; j--) {
                var existingSceneId = scenesModel.get(j).sceneId
                if (!seen[existingSceneId]) {
                    scenesModel.remove(j)
                }
            }

            scenesRefreshed()
        }
    }

    function recallScene(groupId, sceneId, callback, errorCallback) {
        putGroup(groupId, { "scene": sceneId }, function(response) {
            scheduleRefresh()
            if (callback) {
                callback(response)
            }
        }, function(message) {
            scheduleRefresh()
            if (errorCallback) {
                errorCallback(message)
            }
        })
    }

    function putGroup(id, params, callback, errorCallback) {
        request("PUT", "groups/" + id + "/action", params, callback, errorCallback)
    }

    function updateModel(model, id, newData) {
        for (var i = 0; i < model.count; i++) {
            if (model.get(i).id === id) {
                model.set(i, newData)
                return
            }
        }
        model.append(newData)
    }

    function putLight(id, params, callback, errorCallback) {
        // Convert the v2-style payload to v1 fields.
        var v1Params = {}
        if (params.on !== undefined) {
            v1Params.on = params.on.on !== undefined ? params.on.on : params.on
        }
        if (params.dimming !== undefined) {
            v1Params.bri = HueConv.percentToBri(params.dimming.brightness)
        }

        request("PUT", "lights/" + id + "/state", v1Params, callback, errorCallback)
    }

    function setLightColor(id, hue, sat, callback, errorCallback) {
        // Hue v1 expects hue 0-65535 and sat 0-254.
        var hueValue = HueConv.hue01ToV1(hue)
        var satValue = HueConv.sat01ToV1(sat)

        request("PUT", "lights/" + id + "/state", {
            "hue": hueValue,
            "sat": satValue
        }, callback, errorCallback)
    }

    function setLightTemperature(id, kelvin, callback, errorCallback) {
        // Hue expects mireds, clamped to the bridge's supported range.
        var mired = HueConv.kelvinToMired(kelvin)

        request("PUT", "lights/" + id + "/state", {
            "ct": mired
        }, callback, errorCallback)
    }

    function toggleAll(state) {
        if (!bridgeIp || !username) {
            return
        }

        var previousLightStates = []
        var previousRoomStates = []

        if (lightsModel) {
            for (var i = 0; i < lightsModel.count; i++) {
                previousLightStates.push({
                    "id": lightsModel.get(i).id,
                    "on": lightsModel.get(i).on
                })
                lightsModel.setProperty(i, "on", state)
            }
        }

        if (roomsModel) {
            for (var j = 0; j < roomsModel.count; j++) {
                previousRoomStates.push({
                    "id": roomsModel.get(j).id,
                    "on": roomsModel.get(j).on
                })
                roomsModel.setProperty(j, "on", state)
            }
        }

        allLightsOn = state

        // Hue exposes group 0 as the canonical "all lights" target.
        putGroup("0", { "on": state }, function() {
            scheduleRefresh()
        }, function() {
            if (lightsModel) {
                for (var lightIndex = 0; lightIndex < previousLightStates.length; lightIndex++) {
                    var lightState = previousLightStates[lightIndex]
                    var restoredLightIndex = _findModelIndexById(lightsModel, lightState.id)
                    if (restoredLightIndex >= 0) {
                        lightsModel.setProperty(restoredLightIndex, "on", lightState.on)
                    }
                }
            }

            if (roomsModel) {
                for (var roomIndex = 0; roomIndex < previousRoomStates.length; roomIndex++) {
                    var roomState = previousRoomStates[roomIndex]
                    var restoredRoomIndex = _findModelIndexById(roomsModel, roomState.id)
                    if (restoredRoomIndex >= 0) {
                        roomsModel.setProperty(restoredRoomIndex, "on", roomState.on)
                    }
                }
            }

            _recomputeAllLightsOn()
            scheduleRefresh()
        })
    }

    function _recomputeAllLightsOn() {
        if (!lightsModel || lightsModel.count === 0) {
            allLightsOn = false
            return
        }

        var allOn = true
        for (var i = 0; i < lightsModel.count; i++) {
            if (!lightsModel.get(i).on) {
                allOn = false
                break
            }
        }
        allLightsOn = allOn
    }

    property Timer refreshTimer: Timer {
        id: refreshTimer
        interval: 150
        repeat: false
        onTriggered: hueApi.refreshData()
    }

}

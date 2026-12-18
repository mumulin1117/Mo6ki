'use strict'

// 呼叫控制复用登录后的信令连接。只有接听之后才开始交换媒体描述与候选地址。
let currentCall = null

function handleCallEvent(event) {
    if (event.type === 'call.invite') {
        if (currentCall || document.hidden || modals.childElementCount) {
            chatState.socket.send(JSON.stringify({type:'call.decline', callId:event.callId}))
            return
        }
        videoCall(event.user, event)
        return
    }
    const call = currentCall
    if (!call || call.id !== event.callId) return
    if (event.type === 'call.end') return call.close(event.reason, false)
    // 同一通话顺序处理异步描述，防止候选地址先于远端描述生效。
    call.queue = call.queue.then(() => call.receive(event)).catch(() => call.close('unavailable'))
}

function videoCall(user, incoming = null) {
    if (currentCall || backgrounded || !activePage()) return
    if (!chatState?.ready) return notify(words.disconnected)
    const id = incoming?.callId || messageID().toLowerCase()
    const socket = chatState.socket
    cancelTouches()
    const panel = box('overlay videoCall')
    const local = node('video','selfVideo')
    const other = node('video','peerVideo')
    for (const video of [local,other]) {
        video.playsInline = true
        video.disablePictureInPicture = true
        video.disableRemotePlayback = true
        video.autoplay = true
        video.hidden = true
    }
    local.muted = true
    const status = label(incoming ? words.callIncoming : words.preparingCall)
    const portrait = avatar(user, 124)
    const title = box('stack center callTitle', portrait, heading(user.name), status)
    const controls = box('spread callButtons')
    const sound = button(words.resumeSound, async () => {
        await other.play()
        sound.hidden = true
    }, 'outline')
    sound.hidden = true
    const call = {id, close, receive, queue:Promise.resolve()}
    currentCall = call
    let stream, peer, clock, interrupted, started, facing = 'user'
    let waiting = setTimeout(() => close('timeout'), 60000)
    const pending = []
    const stillHere = () => currentCall === call
    function send(type, data = {}) {
        if (stillHere() && socket.readyState === WebSocket.OPEN) {
            socket.send(JSON.stringify({type:'call.' + type, callId:id, ...data}))
        }
    }
    function close(reason = 'ended', signal = true) {
        if (!stillHere()) return
        if (signal) send(reason === 'decline' ? 'decline' : 'end')
        currentCall = null
        clearTimeout(waiting)
        clearTimeout(interrupted)
        clearInterval(clock)
        if (peer) {
            peer.onicecandidate = peer.ontrack = peer.onconnectionstatechange = null
            peer.close()
        }
        local.pause()
        other.pause()
        stream?.getTracks().forEach(track => track.stop())
        local.srcObject = other.srcObject = null
        work.removeEventListener('abort', panel.destroy)
        panel.remove()
        lockBackground(modals.childElementCount > 0)
        const messages = {timeout:words.callTimedOut, unavailable:words.callUnavailable,
            declined:words.callRefused, ended:words.callEnded, permission:words.rtcUnavailable}
        if (messages[reason]) notify(messages[reason])
    }
    panel.destroy = () => close('dismiss')
    const work = activePage().workSignal
    work.addEventListener('abort', panel.destroy, {once:true})
    panel.append(remote(user.avatarUrl,'portrait'),other,title,sound,local,controls)
    lockBackground(true)
    modals.append(panel)
    panel.setAttribute('role','dialog')
    panel.setAttribute('aria-label',words.videoCall)
    panel.classList.toggle('incoming', Boolean(incoming))
    const hangup = iconButton('hangup',words.hangUp, () => close())
    if (incoming) {
        const decline = iconButton('hangup',words.callDecline, () => close('decline'))
        const answer = iconButton('video',words.callAnswer, prepare)
        controls.append(box('stack',decline,label(words.callDecline)),box('stack',answer,label(words.callAnswer)))
    } else {
        controls.append(hangup)
        prepare()
    }

    async function prepare() {
        status.textContent = words.preparingCall
        panel.classList.remove('incoming')
        portrait.hidden = true
        controls.replaceChildren(hangup)
        try {
            if (!navigator.mediaDevices?.getUserMedia || !window.RTCPeerConnection) return close('permission')
            if (!await api('videoAccess')) return close('permission')
            if (!stillHere()) return
            const media = await navigator.mediaDevices.getUserMedia({audio:true, video:{facingMode:facing}})
            if (!stillHere()) return media.getTracks().forEach(track => track.stop())
            stream = media
            local.srcObject = stream
            local.hidden = false
            const mic = iconButton('mic',words.mute, () => {
                const track = stream.getAudioTracks()[0]
                track.enabled = !track.enabled
                mic.replaceChildren(icon(track.enabled ? 'mic' : 'micOff'))
                mic.setAttribute('aria-label', track.enabled ? words.mute : words.unmute)
            })
            const camera = iconButton('video',words.cameraOff, () => {
                const track = stream.getVideoTracks()[0]
                track.enabled = !track.enabled
                local.hidden = !track.enabled
                camera.replaceChildren(icon(track.enabled ? 'video' : 'videoOff'))
                camera.setAttribute('aria-label',track.enabled ? words.cameraOff : words.cameraOn)
                send('camera', {enabled:track.enabled})
            })
            const flip = iconButton('rotateCamera',words.switchCamera, async () => {
                const next = facing === 'user' ? 'environment' : 'user'
                const old = stream.getVideoTracks()[0]
                const capture = await navigator.mediaDevices.getUserMedia({video:{facingMode:{exact:next}}})
                const replacement = capture.getVideoTracks()[0]
                if (!stillHere()) return replacement.stop()
                replacement.enabled = old.enabled
                try {
                    const sender = peer?.getSenders().find(item => item.track === old)
                    if (sender) await sender.replaceTrack(replacement)
                    if (!stillHere()) return replacement.stop()
                    stream.removeTrack(old)
                    stream.addTrack(replacement)
                    old.stop()
                    facing = next
                    local.classList.toggle('rear', next === 'environment')
                } catch {
                    replacement.stop()
                    notify(words.enableMedia)
                }
            })
            controls.replaceChildren(mic,camera,flip,hangup)
            if (incoming) {
                connect(incoming.iceServers)
                status.textContent = words.reconnectCall
                send('accept')
            } else {
                status.textContent = words.calling
                send('invite', {recipientBusinessId:user.businessId})
            }
        } catch { close('permission') }
    }

    function connect(iceServers) {
        peer = new RTCPeerConnection({iceServers:iceServers || []})
        for (const track of stream.getTracks()) peer.addTrack(track, stream)
        peer.onicecandidate = ({candidate}) => {
            if (candidate) send('ice', {candidate:candidate.toJSON()})
        }
        peer.ontrack = event => {
            if (!stillHere()) return
            other.srcObject = event.streams[0]
            other.hidden = false
            other.play().catch(() => sound.hidden = false)
        }
        peer.onconnectionstatechange = () => {
            if (!stillHere()) return
            clearTimeout(interrupted)
            if (peer.connectionState === 'failed') return close('unavailable')
            if (peer.connectionState === 'disconnected') {
                interrupted = setTimeout(() => close('unavailable'), 12000)
            }
            if (peer.connectionState !== 'connected' || started) return
            clearTimeout(waiting)
            send('camera', {enabled:stream.getVideoTracks()[0].enabled})
            started = Date.now()
            function tick() {
                const seconds = Math.floor((Date.now() - started) / 1000)
                status.textContent = String(Math.floor(seconds / 60)).padStart(2,'0') + ':' + String(seconds % 60).padStart(2,'0')
            }
            tick()
            clock = setInterval(tick,1000)
        }
    }

    async function receive(event) {
        if (!stillHere()) return
        if (event.type === 'call.camera') {
            other.style.opacity = event.enabled ? '1' : '0'
            return
        }
        if (event.type === 'call.accept') {
            status.textContent = words.reconnectCall
            connect(event.iceServers)
            await peer.setLocalDescription(await peer.createOffer())
            send('offer',{sdp:peer.localDescription.sdp})
        } else if (event.type === 'call.ice') {
            if (!peer?.remoteDescription) pending.push(event.candidate)
            else await peer.addIceCandidate(event.candidate)
        } else if (event.type === 'call.offer' || event.type === 'call.answer') {
            const offer = event.type === 'call.offer'
            await peer.setRemoteDescription({type:offer ? 'offer' : 'answer', sdp:event.sdp})
            if (offer) {
                await peer.setLocalDescription(await peer.createAnswer())
                send('answer',{sdp:peer.localDescription.sdp})
            }
            for (const candidate of pending.splice(0)) await peer.addIceCandidate(candidate)
        }
    }
}

events.addEventListener('background', () => currentCall?.close())

'use strict'

// 旧客户端通过固定消息内容识别视频邀请，界面按当前语言显示。
const videoRequestBody = 'Solicitud de videollamada'

let chatState = null

function startChat(account) {
    if (chatState?.account === account) return
    stopChat()
    const chat = {
        account, socket:null, ready:false, attempts:0, waiting:new Map(), hidden:new Set(),
        messages:new Map(), readThrough:new Map(), items:[], revision:0, unavailable:new Set(),
        photos:new Map(), sendingPhotos:new Map(),
        refreshedAt:0, refreshing:null, connectedBefore:false
    }
    // 离线期间权限可能已改变。先等服务器确认可见会话，再使用缓存的消息。
    try {
        const saved = JSON.parse(localStorage.getItem(userStorage + 'chat') || '{}')
        for (const id of saved.hiddenConversationIDs || []) chat.hidden.add(id.toLowerCase())
        for (const group of saved.messageBuckets || []) {
            chat.messages.set(group.conversationID.toLowerCase(), group.messages.map(chatMessage))
        }
    } catch {
        chat.messages.clear()
    }
    chatState = chat
    session.conversations = []
    connectChat(chat)
}

function stopChat() {
    const chat = chatState
    if (!chat) return
    currentCall?.close('ended')
    chatState = null
    chat.photos.clear()
    chat.sendingPhotos.clear()
    clearTimeout(chat.retry)
    clearTimeout(chat.handshake)
    for (const pending of chat.waiting.values()) pending.reject(Error('cancelled'))
    chat.socket?.close()
}

function publishChats(chat) {
    if (chat !== chatState) return
    receiveMoKiEvent({event:'conversations', data:chat.items})
    saveChatCache(chat)
}

function saveChatCache(chat) {
    if (chat !== chatState) return
    const messageBuckets = []
    for (const [conversationID, messages] of chat.messages) {
        messageBuckets.push({conversationID, messages:messages.slice(-200)})
    }
    const snapshot = {hiddenConversationIDs:[...chat.hidden], messageBuckets}
    // 存储空间不足时逐步丢弃最久未使用的消息副本，不影响收发和本地隐藏记录。
    for (;;) {
        try {
            localStorage.setItem(userStorage + 'chat', JSON.stringify(snapshot))
            return
        } catch {
            if (!messageBuckets.length) {
                localStorage.removeItem(userStorage + 'chat')
                return
            }
            messageBuckets.shift()
        }
    }
}

function chatMessage(raw) {
    const gift = raw.gift
    if (gift) gift.imageURL = gift.imageUrl || gift.imageURL?.relative || gift.imageURL
    return {
        id:raw.id?.toLowerCase(), clientMessageID:(raw.clientMessageId || raw.clientMessageID).toUpperCase(),
        senderBusinessID:raw.senderBusinessId ?? raw.senderBusinessID,
        sequence:raw.sequence, type:raw.type, body:raw.body, gift, createdAt:raw.createdAt
    }
}

// 私聊图片仅在当前账号的内存中短暂复用，不写入消息存档或系统图片缓存。
function rememberChatPhoto(chat, conversationId, messageId, blob, original = false) {
    if (chat !== chatState || chat.hidden.has(conversationId) || chat.unavailable.has(conversationId)) {
        throw Error('cancelled')
    }
    const now = Date.now()
    const photo = {conversationId, blob, original, expires:now + 120000}
    chat.photos.delete(messageId)
    chat.photos.set(messageId, photo)
    let bytes = 0
    for (const [key, item] of chat.photos) {
        if (item.expires <= now) chat.photos.delete(key)
        else bytes += item.blob.size
    }
    while (chat.photos.size > 36 || bytes > 8 * 1024 * 1024) {
        const oldest = chat.photos.keys().next().value
        bytes -= chat.photos.get(oldest).blob.size
        chat.photos.delete(oldest)
    }
    return photo
}

function forgetChatPhotos(chat, conversationId) {
    for (const [key, photo] of chat.photos) {
        if (photo.conversationId === conversationId) chat.photos.delete(key)
    }
}

function mergeMessages(chat, id, incoming, earlier = false) {
    if (chat !== chatState || chat.unavailable.has(id)) return false
    const previous = chat.messages.get(id)
    const results = new Map()
    for (const item of previous || []) results.set(item.senderBusinessID + ':' + item.clientMessageID, item)
    // HTTP 和推送会返回同一条消息。保留未变化的对象，详情页可直接复用对应气泡。
    for (const item of incoming) {
        const key = item.senderBusinessID + ':' + item.clientMessageID
        if (item.type === 'image' && item.senderBusinessID === chat.account) {
            const sent = chat.sendingPhotos.get(item.clientMessageID)
            if (sent && !chat.hidden.has(id)) rememberChatPhoto(chat, id, item.id, sent, true)
        }
        const existing = results.get(key)
        if (existing && JSON.stringify(existing) === JSON.stringify(item)) continue
        results.set(key, item)
    }
    const messages = [...results.values()].sort((a,b) => a.sequence - b.sequence)
    if (!earlier && messages.length > 200 && (previous?.length || 0) <= 200) {
        messages.splice(0, messages.length - 200)
    }
    if (previous?.length === messages.length && messages.every((item, index) => item === previous[index])) return false
    chat.messages.delete(id)
    chat.messages.set(id, messages)
    receiveMoKiEvent({event:'messages',id,data:messages})
    return true
}

function chatListExpired() {
    return !chatState?.refreshedAt || Date.now() - chatState.refreshedAt >= listFreshnessMs
}

// 拉黑与左滑删除是两种操作。解除后只由服务端的可见列表恢复会话。
function revokeConversation(chat, id, businessId) {
    const item = chat.items.find(value => value.id === id || value.businessID === businessId)
    id = id || item?.id
    businessId = businessId || item?.businessID
    if (id) {
        chat.unavailable.add(id)
        forgetChatPhotos(chat, id)
        chat.messages.delete(id)
        chat.readThrough.delete(id)
        chat.items = chat.items.filter(value => value.id !== id)
    }
    events.dispatchEvent(new CustomEvent('conversationUnavailable', {detail:{id, businessId}}))
}

async function refreshChats(chat) {
    if (chat.refreshing) return chat.refreshing
    // 列表由实时连接和多个页面共享，跟随登录会话取消，切页不会中断其他调用方的同步。
    async function synchronize() {
        while (chat === chatState) {
            const revision = chat.revision
            const list = await http('chats')
            if (chat !== chatState) throw Error('cancelled')
            // 请求期间可能有新消息、已读回执或好友变更，旧快照不能覆盖它们。
            if (revision !== chat.revision) continue
            const visible = new Set(list.map(item => item.id))
            const previous = new Set([...chat.messages.keys(), ...chat.items.map(item => item.id)])
            let removed = false
            for (const id of previous) {
                if (visible.has(id)) continue
                revokeConversation(chat, id)
                removed = true
            }
            for (const id of visible) chat.unavailable.delete(id)
            const items = list.filter(item => !chat.hidden.has(item.id)).map(item => ({
                id:item.id, name:item.name, businessID:item.businessId, avatarURL:item.avatarUrl,
                isFriend:item.isFriend, lastMessage:item.lastMessage, lastMessageType:item.lastMessageType,
                lastImageId:item.lastImageId || null,
                lastMessageSeq:item.lastMessageSeq, unreadCount:item.unreadCount,
                updatedAt:item.updatedAt, peerReadSeq:item.peerReadSeq || 0
            }))
            chat.refreshedAt = Date.now()
            if (removed || JSON.stringify(items) !== JSON.stringify(chat.items)) {
                chat.items = items
                publishChats(chat)
            }
            return chat.items
        }
        throw Error('cancelled')
    }
    chat.refreshing = synchronize()
    try {
        return await chat.refreshing
    } finally {
        chat.refreshing = null
    }
}

// 好友操作也可能来自资料页或饭局。即使消息页在栈底，聊天对象的身份也要同步更新。
function refreshChatPeople(event) {
    const chat = chatState
    if (!chat || event.detail?.reloadChats === false) return
    if (event.type === 'profileChanged' && !chat.items.some(item => item.businessID === event.detail)) return
    chat.revision++
    chat.refreshedAt = 0
    const {unavailableConversationId, unavailableBusinessId} = event.detail || {}
    if (unavailableConversationId || unavailableBusinessId) {
        revokeConversation(chat, unavailableConversationId, unavailableBusinessId)
        publishChats(chat)
    }
    refreshChats(chat).catch(() => {})
}
events.addEventListener('friendsChanged', refreshChatPeople)
events.addEventListener('profileChanged', refreshChatPeople)

function socketEvent(chat, event) {
    if (event.type === 'auth.ready') {
        clearTimeout(chat.handshake)
        chat.ready = true
        chat.attempts = 0
        const reconnected = chat.connectedBefore
        chat.connectedBefore = true
        if (reconnected || chatListExpired()) refreshChats(chat).catch(() => {})
        events.dispatchEvent(new CustomEvent('chatConnected', {detail:{reconnected}}))
        return
    }
    if (event.type === 'error') {
        if (event.code === 'CONVERSATION_NOT_FOUND' || event.code === 'RECIPIENT_NOT_FOUND') {
            refreshChatPeople(new Event('friendsChanged'))
        }
        const errors = {
            INSUFFICIENT_COINS:words.insufficientCoins,
            GIFT_NOT_FOUND:words.giftUnavailable,
            CONVERSATION_NOT_FOUND:words.conversationUnavailable,
            RECIPIENT_NOT_FOUND:words.conversationUnavailable
        }
        const error = Error(errors[event.code] || words.sendFailed)
        const key = event.clientMessageId?.toUpperCase()
        if (key) chat.waiting.get(key)?.reject(error)
        else for (const pending of chat.waiting.values()) pending.reject(error)
        return
    }
    if (event.type?.startsWith('call.')) {
        handleCallEvent(event)
        return
    }
    if (event.type === 'support.replied') {
        events.dispatchEvent(new Event('supportReplied'))
        return
    }
    if (event.type === 'profile.changed') {
        events.dispatchEvent(new CustomEvent('profileChanged', {detail:event.businessId}))
        return
    }
    if (event.type === 'friends.changed') {
        const id = event.unavailableConversationId
        const peer = id && chat.items.find(item => item.id === id)
        events.dispatchEvent(new CustomEvent('friendsChanged', {
            detail:{unavailableConversationId:id, unavailableBusinessId:peer?.businessID}
        }))
        return
    }
    if (event.type === 'plan.changed') {
        events.dispatchEvent(new CustomEvent('remotePlanChange', {detail:event}))
        if (session.user?.dinnerNotifications !== false) {
            if (event.action === 'cancelled') notify(words.mealCancelled)
            if (event.action === 'invited') notify(words.dinnerInviteNotice)
            if (event.action === 'edited') notify(words.mealChanged)
        }
        return
    }
    if (event.type === 'conversation.read') {
        const item = chat.items.find(value => value.id === event.conversationId)
        if (item && event.sequence > (item.peerReadSeq || 0)) {
            chat.revision++
            item.peerReadSeq = event.sequence
            publishChats(chat)
        }
        return
    }
    if (!chat.ready || event.type !== 'message.created') return
    const id = event.conversationId
    if (chat.unavailable.has(id)) {
        refreshChats(chat).catch(() => {})
        return
    }
    const message = chatMessage(event.payload)
    const clientID = message.clientMessageID
    const sender = message.senderBusinessID
    const mine = sender === chat.account
    const current = chat.items.find(item => item.id === id)
    const duplicate = chat.messages.get(id)?.some(item => item.id === message.id)
    if (!duplicate) {
        chat.revision++
        chat.hidden.delete(id)
        mergeMessages(chat, id, [message])
        if (!current) {
            chat.refreshedAt = 0
            refreshChats(chat).catch(() => {})
        }
        if (current && (!current.lastMessageSeq || message.sequence > current.lastMessageSeq)) {
            current.lastMessage = message.body
            current.lastMessageType = message.type || (message.gift ? 'gift' : 'text')
            current.lastImageId = message.type === 'image' ? message.id : null
            current.updatedAt = message.createdAt
            current.lastMessageSeq = message.sequence
            if (!mine) current.unreadCount++
            chat.items = [current, ...chat.items.filter(item => item !== current)]
            publishChats(chat)
        } else saveChatCache(chat)
    }
    if (mine) chat.waiting.get(clientID)?.resolve(id)
    receiveMoKiEvent({event:'chatEvent', id, clientID, sender})
}

function connectChat(chat) {
    if (chat !== chatState || chat.socket || !accessToken || document.hidden) return
    clearTimeout(chat.retry)
    let socket
    try {
        socket = new WebSocket(apiBase.replace(/^http/, 'ws') + 'chats/ws', 'moki.auth.v1')
    } catch {
        chat.retry = setTimeout(() => connectChat(chat), 10000)
        return
    }
    chat.socket = socket
    chat.handshake = setTimeout(() => socket.close(), 12000)
    socket.onopen = () => {
        if (chat !== chatState || socket.protocol !== 'moki.auth.v1') return socket.close()
        socket.send(JSON.stringify({type:'auth', token:accessToken}))
    }
    socket.onmessage = frame => {
        if (chat === chatState && socket === chat.socket) socketEvent(chat, JSON.parse(frame.data))
    }
    socket.onclose = event => {
        if (chat !== chatState || socket !== chat.socket) return
        clearTimeout(chat.handshake)
        chat.socket = null
        chat.ready = false
        currentCall?.close('unavailable',false)
        for (const pending of chat.waiting.values()) pending.reject(Error(words.disconnected))
        if (event.code === 4401) {
            endSession().catch(error => notify(errorText(error)))
            return
        }
        chat.retry = setTimeout(() => connectChat(chat), Math.min(30000, 1000 * 2 ** chat.attempts++))
    }
}

function resumeChat() {
    if (!chatState || document.hidden) return
    connectChat(chatState)
    if (chatState.ready) {
        refreshChats(chatState).catch(() => {})
        // 原连接一直可用时只补齐业务数据，图片无需跟随每次前后台切换重新下载。
        events.dispatchEvent(new CustomEvent('chatConnected', {detail:{reconnected:true, resumed:true}}))
    }
}
window.addEventListener('online', resumeChat)
events.addEventListener('active', resumeChat)

async function sendChat(chat, method, p, owner) {
    const work = owner?.workSignal
    // 重连只恢复订阅，不自动重发文字或扣费礼物。
    connectChat(chat)
    const deadline = Date.now() + 12000
    while (!chat.ready) {
        if (chat !== chatState || owner?.signal.aborted || work?.aborted) throw Error('cancelled')
        if (Date.now() >= deadline) throw Error(words.chatFailed)
        await new Promise(resolve => setTimeout(resolve, 100))
    }
    if (chat !== chatState || owner?.signal.aborted || work?.aborted) throw Error('cancelled')
    const payload = {clientMessageId:p.clientID}
    if (p.id) payload.conversationId = p.id
    else payload.recipientBusinessId = p.recipient
    const gift = method === 'sendGift'
    if (gift) payload.giftId = p.giftID
    else payload.body = p.body
    let timeout
    const cancel = () => chat.waiting.get(p.clientID)?.reject(Error('cancelled'))
    try {
        return await new Promise((resolve, reject) => {
            work?.addEventListener('abort', cancel, {once:true})
            timeout = setTimeout(() => reject(Error(words.missingConfirmation)), 12000)
            chat.waiting.set(p.clientID, {resolve,reject})
            chat.socket.send(JSON.stringify({type:gift ? 'gift.send' : 'message.send', payload}))
        })
    } finally {
        clearTimeout(timeout)
        work?.removeEventListener('abort', cancel)
        chat.waiting.delete(p.clientID)
    }
}

async function chatAction(method, p, owner) {
    if (!chatState) startChat(session.user.businessId)
    const chat = chatState
    const id = p.id
    if (method === 'conversations' || method === 'conversationList') {
        if (method === 'conversationList' && !chat.refreshing && !chatListExpired()) return chat.items
        return refreshChats(chat)
    }
    if (method === 'messages') {
        const before = p.before ? '&beforeSeq=' + p.before : ''
        const list = await http(`chats/${encodeURIComponent(id)}/messages?limit=50${before}`, 'GET', undefined, owner)
        if (chat !== chatState || chat.hidden.has(id) || chat.unavailable.has(id)) throw Error('cancelled')
        if (mergeMessages(chat, id, list.map(chatMessage), Boolean(p.before))) saveChatCache(chat)
        return list.length
    }
    if (method === 'read') {
        const through = chat.messages.get(id)?.at(-1)?.sequence
        if (!through || through <= (chat.readThrough.get(id) || 0)) return
        await http(`chats/${encodeURIComponent(id)}/read?through=${through}`, 'PUT', undefined, owner)
        if (chat !== chatState || chat.unavailable.has(id)) return
        chat.readThrough.set(id, Math.max(through, chat.readThrough.get(id) || 0))
        const current = chat.items.find(item => item.id === id)
        // 会话尚未出现在列表时，正在拉取的快照仍可能包含本次刚读完的消息。
        if (!current || current.unreadCount) chat.revision++
        if (!current?.unreadCount || current.lastMessageSeq > through) return
        current.unreadCount = 0
        publishChats(chat)
        return
    }
    if (method === 'hide') {
        chat.hidden.add(id)
        forgetChatPhotos(chat, id)
        chat.items = chat.items.filter(item => item.id !== id)
        chat.messages.delete(id)
        chat.revision++
        publishChats(chat)
        return
    }
    if (method === 'sendPhoto') {
        const form = new FormData()
        form.append('clientMessageId', p.clientID)
        if (p.id) form.append('conversationId', p.id)
        else form.append('recipientBusinessId', String(p.recipient))
        form.append('file', p.photo, 'photo.jpg')
        // 发送回执和实时推送可能先后到达，气泡优先复用本次上传的文件。
        chat.sendingPhotos.set(p.clientID, p.photo)
        try {
            const result = await http('chats/images', 'POST', form, owner)
            if (chat !== chatState || chat.unavailable.has(result.conversationId)) throw Error('cancelled')
            chat.hidden.delete(result.conversationId)
            if (mergeMessages(chat, result.conversationId, [chatMessage(result)])) {
                chat.revision++
                chat.refreshedAt = 0
                saveChatCache(chat)
                refreshChats(chat).catch(() => {})
            }
            return result.conversationId
        } finally {
            chat.sendingPhotos.delete(p.clientID)
        }
    }
    return sendChat(chat, method, p, owner)
}

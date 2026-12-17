'use strict'

function conversations() {
    const p = page('')
    p.bar.classList.add('mainBar')
    p.left.append(label(words.inbox, 'brand'))
    p.body.classList.add('stack','home','inbox')
    const rows = box('stack tight')
    p.body.append(rows)
    const blank = empty(words.sayHello, words.inboxHint)
    blank.prepend(emptyArt('messages'))
    const responding = new Set()
    let requests = []
    let cells = new Map()
    let displayedDay = ''
    let loading = true
    let noticesAt = 0
    let noticeRevision = 0
    let noticeRequest = null

    function incomingRequest(id, portrait, title) {
        const sender = button('', () => personProfile(id), 'requestSender')
        sender.append(portrait)
        const decline = button(words.decline, () => respond('dismissRequest'), 'requestDecline')
        const accept = button(words.accept, () => respond('accept'), 'requestAccept')
        const preview = label(words.receivedFriendRequest, 'muted preview grow')
        if (words.shortFriendRequest) {
            preview.setAttribute('aria-label', words.receivedFriendRequest)
            preview.replaceChildren(label(words.receivedFriendRequest, 'fullRequest'), label(words.shortFriendRequest, 'shortRequest'))
        }
        const actions = box('row requestActions', preview, decline, accept)
        const element = box('row listItem conversation incomingRequest', sender, box('stack grow requestInfo', title, actions))

        function setBusy(busy) {
            if (sender.disabled === busy) return
            element.setAttribute('aria-busy', String(busy))
            sender.disabled = decline.disabled = accept.disabled = busy
        }
        async function respond(method) {
            if (responding.has(id) || !requests.some(request => request.incoming && request.businessID === id)) return
            responding.add(id)
            setBusy(true)
            try {
                await api(method, {id}, p)
                requests = requests.filter(request => !request.incoming || request.businessID !== id)
                const accepted = method === 'accept'
                events.dispatchEvent(new CustomEvent('friendsChanged', {detail:{reloadChats:accepted}}))
                if (activePage() === p) notify(accepted ? words.requestAccepted : words.requestDeclined)
            } catch (error) {
                if (p.signal.aborted || error.message === 'cancelled') return
                showError(error)
                // 对方可能刚撤回申请。重取失败时仍保留原行，允许稍后重试。
                noticesChanged()
            } finally {
                responding.delete(id)
                if (!p.signal.aborted) render()
            }
        }
        return {element, sender, setBusy}
    }

    function makeCell(item) {
        const portrait = avatar(item, 54)
        const name = node('strong')
        const time = label('', 'small muted')
        const title = box('spread', name, time)
        const cell = {item, portrait, name, time}
        if (item.request && item.incoming) {
            return {...cell, ...incomingRequest(item.businessID, portrait, title)}
        }
        // 行节点可能比接口返回的对象存活更久，点击时必须读取最新的好友身份和资料。
        const row = button('', () => {
            const current = cell.item
            if (current.request) return personProfile(current.businessID)
            chatPage({
                businessId:current.businessID, avatarUrl:current.avatarURL, name:current.name,
                relationship:current.isFriend ? 'friend' : 'none'
            }, current.id)
        }, 'row listItem conversation')
        cell.row = row
        cell.preview = label('', 'muted preview')
        row.append(portrait, box('stack tight grow', title, cell.preview))
        if (item.request) {
            row.classList.add('requestNotice')
            cell.element = row
            return cell
        }
        const hide = button(words.delete, () => api('hide', {id:cell.item.id}, p), 'hideChat')
        const wrapper = box('swipeRow', row, hide)
        // 长按与左滑显示同一操作，松手不会直接删除或打开会话。
        row.onHold = () => {
            const left = wrapper.scrollLeft ? 0 : wrapper.scrollWidth - wrapper.clientWidth
            wrapper.scrollTo({left, behavior:matchMedia('(prefers-reduced-motion: reduce)').matches ? 'auto' : 'smooth'})
        }
        cell.badge = label('', 'badge')
        cell.element = wrapper
        return cell
    }

    function updateCell(cell, item) {
        cell.item = item
        if (cell.name.textContent !== item.name) {
            cell.name.textContent = item.name
            if (cell.sender) cell.sender.setAttribute('aria-label', words.viewPerson(item.name))
            else if (!item.request) cell.element.setAttribute('aria-label', item.name)
        }
        updateAvatar(cell.portrait, item)
        if (cell.updatedAt !== item.updatedAt || cell.day !== displayedDay) {
            cell.updatedAt = item.updatedAt
            cell.day = displayedDay
            let when = ''
            if (item.updatedAt) {
                const date = new Date(item.updatedAt)
                if (date.toDateString() === displayedDay) when = chatTime(date)
                else when = formatDate(date, {month:'short', day:'numeric'})
            }
            if (cell.time.textContent !== when) cell.time.textContent = when
        }
        if (cell.sender) {
            cell.setBusy(responding.has(item.businessID))
            return
        }
        let preview = item.request ? words.sentFriendRequest : item.lastMessage
        if (item.lastMessageType === 'gift') preview = giftName(preview)
        if (item.lastMessageType === 'image') preview = words.photoMessage
        if (preview === videoRequestBody) preview = words.videoCall
        if (cell.preview.textContent !== preview) cell.preview.textContent = preview || ''
        if (item.request) return
        cell.row.classList.toggle('unread', Boolean(item.unreadCount))
        if (!item.unreadCount) {
            cell.badge.remove()
            return
        }
        const count = item.unreadCount > 99 ? '99+' : String(item.unreadCount)
        if (cell.badge.textContent !== count) cell.badge.textContent = count
        if (!cell.badge.parentNode) cell.row.append(cell.badge)
    }

    function render() {
        // 申请和私聊各自保留独立节点，二者的时间排序不会改变聊天已读序号。
        displayedDay = new Date().toDateString()
        const items = [...session.conversations, ...requests]
        items.sort((a, b) => Date.parse(b.updatedAt) - Date.parse(a.updatedAt))
        const next = new Map()
        const ordered = []
        for (const item of items) {
            let key = item.id
            if (item.request) key = (item.incoming ? 'incoming:' : 'outgoing:') + item.businessID
            const cell = cells.get(key) || makeCell(item)
            updateCell(cell, item)
            next.set(key, cell)
            ordered.push(cell.element)
        }
        cells = next
        if (!items.length && !loading) ordered.push(blank)
        syncChildren(rows, ordered)
    }

    async function refreshNotices() {
        const work = p.workSignal
        if (noticeRequest?.work === work) return noticeRequest.promise
        // 若申请在读取途中发生变化，丢弃旧结果并补取，避免已处理的申请重新出现。
        async function synchronize() {
            while (!work.aborted) {
                const revision = noticeRevision
                const list = await api('friendNotices', {}, p)
                if (work.aborted) return
                if (revision !== noticeRevision) continue
                requests = list.map(item => ({
                    request:true, incoming:item.incoming, businessID:item.businessId,
                    name:item.name, avatarURL:item.avatarUrl, updatedAt:item.createdAt
                }))
                noticesAt = Date.now()
                render()
                return
            }
        }
        noticeRequest = {work, promise:synchronize()}
        try {
            await noticeRequest.promise
        } finally {
            if (noticeRequest?.work === work) noticeRequest = null
        }
    }

    async function refresh(force = false) {
        if (activePage() !== p || backgrounded) return
        const work = p.workSignal
        const [chats, notices] = await Promise.allSettled([
            force || chatListExpired() ? api('conversations', {}, p) : null,
            force || Date.now() - noticesAt >= listFreshnessMs ? refreshNotices() : null
        ])
        if (work.aborted || p.signal.aborted) return
        if (loading || displayedDay !== new Date().toDateString()) {
            loading = false
            render()
        }
        if (chats.status === 'rejected') throw chats.reason
        if (notices.status === 'rejected') throw notices.reason
    }
    function showError(error) {
        if (activePage() === p && !backgrounded) notify(errorText(error))
    }
    function noticesChanged() {
        noticesAt = 0
        noticeRevision++
        if (!backgrounded) refreshNotices().catch(showError)
    }
    p.listen('conversations', render)
    p.listen('friendsChanged', noticesChanged)
    p.listen('profileChanged', event => {
        if (requests.some(item => item.businessID === event.detail)) noticesChanged()
    })
    p.listen('chatConnected', event => {
        if (event.detail?.reconnected) noticesChanged()
    })
    p.resume = () => refresh().catch(showError)
    p.listen('active', p.resume)
    bindPullToRefresh(p, () => refresh(true))
    render()
    p.resume()
}

function messageID() {
    const bytes = crypto.getRandomValues(new Uint8Array(16))
    bytes[6] = (bytes[6] & 15) | 64
    bytes[8] = (bytes[8] & 63) | 128
    return Array.from(bytes, (byte,i) => ([4,6,8,10].includes(i) ? '-' : '') + byte.toString(16).padStart(2,'0')).join('').toUpperCase()
}
function chatTime(value) {
    return formatDate(value, {hour:'2-digit', minute:'2-digit', hourCycle:'h23'})
}

function chatPage(user, id) {
    // 聊天期间更新对方资料，避免改写来源页持有的用户对象。
    user = {...user}
    const p = page(user.name)
    let draftMessage = null
    let sending = false
    const input = field(words.message,'','textarea',2000)
    input.rows = 1
    const send = iconButton('send',words.sendMessage,sendText)
    const gift = iconButton('gift',words.sendGift, () => giftPicker(user,sendGift))
    const attach = iconButton('image', words.chooseImage, chooseImage)
    const composer = box('row composer', gift, input, attach, send)
    p.bar.classList.add('chatBar')
    const title = p.bar.querySelector('h1')
    const profileLink = button('', () => personProfile(user.businessId), 'row chatTitle')
    const profileAvatar = avatar(user, 34)
    const profileName = label(user.name)
    profileLink.append(profileAvatar, profileName)
    title.replaceChildren(profileLink)
    p.right.append(iconButton('video',words.startVideo, () => videoCall(user)),iconButton('more',words.moreOptions, () => userActions(user,() => pop())))
    p.body.classList.add('chatLog')
    p.body.setAttribute('role','log')
    p.element.append(composer)
    let ready = false
    let suspended = false
    let pinned = true
    let reading = false
    let unread = false
    const errors = error => notify(errorText(error))
    async function markRead() {
        if (suspended || !id || !pinned || activePage() !== p || document.hidden || modals.childElementCount) return
        if (reading) { unread = true; return }
        reading = true
        try { await api('read', {id}, p) } catch (error) { errors(error) }
        finally {
            reading = false
            if (unread) { unread = false; markRead() }
        }
    }
    function resize() {
        input.style.height = 'auto'
        input.style.height = Math.min(input.scrollHeight, 120) + 'px'
        send.disabled = !ready || sending || !input.value.trim()
        gift.disabled = attach.disabled = !ready || sending
    }
    function bottom() { if (pinned) p.body.scrollTop = p.body.scrollHeight }
    p.body.onscroll = () => {
        const atEnd = p.body.scrollHeight - p.body.clientHeight - p.body.scrollTop < 36
        const reachedEnd = !pinned && atEnd
        pinned = atEnd
        if (reachedEnd) markRead()
    }
    const observer = new ResizeObserver(bottom)
    observer.observe(p.body)
    p.signal.addEventListener('abort', () => observer.disconnect())
    input.oninput = () => {
        if (draftMessage && input.value.trim() !== draftMessage.body) draftMessage = null
        resize()
    }
    resize()
    // 图片仅在进入可视区域后读取，不将私聊内容写入公共图片目录或本地缓存。
    const photoURLs = new Map()
    const photos = new IntersectionObserver(entries => {
        for (const entry of entries) {
            if (!entry.isIntersecting) continue
            photos.unobserve(entry.target)
            loadPhoto(entry.target)
        }
    }, {root:p.body, rootMargin:'200px'})
    function releaseChat() {
        if (suspended) return
        suspended = true
        ready = false
        resize()
        observer.disconnect()
        photos.disconnect()
        for (const url of photoURLs.values()) URL.revokeObjectURL(url)
        photoURLs.clear()
        for (const slot of p.body.querySelectorAll('.chatPhoto')) {
            slot.onclick = null
            slot.replaceChildren(box('spinner'))
        }
    }
    p.onInterrupt = releaseChat
    p.signal.addEventListener('abort', releaseChat)
    async function loadPhoto(slot) {
        const messageId = slot.dataset.id
        try {
            if (!photoURLs.has(messageId)) {
                const blob = await api('chatPhoto', {id:messageId}, p)
                if (!slot.isConnected || suspended || p.signal.aborted) return
                photoURLs.set(messageId, URL.createObjectURL(blob))
            }
            const image = node('img')
            image.alt = words.photoMessage
            image.src = photoURLs.get(messageId)
            image.onerror = () => slot.replaceChildren(label(words.imageFailed))
            slot.replaceChildren(image)
            slot.onclick = () => runAction(slot, () => {
                const s = sheet(words.photoMessage)
                const full = image.cloneNode()
                full.className = 'fullPhoto'
                s.body.append(full)
            })
        } catch (error) {
            if (p.signal.aborted || suspended || error.message === 'cancelled') return
            slot.replaceChildren(label(words.retry))
            slot.onclick = () => runAction(slot, () => loadPhoto(slot))
        }
    }
    let messageCells = new Map()
    let dayStamps = new Map()
    let displayedMessages = null
    let displayedDay = ''
    let refreshedAt = 0
    let loadError = null
    const noMessages = emptyArt('messages')
    const firstConversation = hint(words.firstConversation)

    function updateConversation() {
        const conversation = session.conversations.find(item => item.id === id)
        if (conversation) {
            user.relationship = conversation.isFriend ? 'friend' : 'none'
            if (user.name !== conversation.name || user.avatarUrl !== conversation.avatarURL) {
                user.name = conversation.name
                user.avatarUrl = conversation.avatarURL
                profileName.textContent = user.name
                updateAvatar(profileAvatar, user)
                for (const cell of messageCells.values()) {
                    if (!cell.outgoing) updateAvatar(cell.portrait, user)
                }
            }
        }
        const seen = conversation?.peerReadSeq || 0
        for (const cell of messageCells.values()) {
            if (!cell.receipt) continue
            const hidden = cell.message.sequence > seen
            if (cell.receipt.hidden !== hidden) cell.receipt.hidden = hidden
        }
    }

    function makeMessageCell(message, date) {
        const outgoing = message.senderBusinessID === session.user.businessId
        const portrait = avatar(outgoing ? session.user : user, 28)
        const bubble = box('bubble')
        let slot
        if (message.type === 'image') {
            slot = button('', () => {}, 'chatPhoto')
            slot.setAttribute('aria-label', words.viewImage)
            slot.dataset.id = message.id
            slot.append(box('spinner'))
            photos.observe(slot)
            bubble.classList.add('photoBubble')
            bubble.append(slot)
        } else if (message.gift) {
            bubble.append(remote(message.gift.imageURL, 'giftImage'), node('strong','',giftName(message.gift.name)),
                label(outgoing ? words.sentGiftCaption : words.giftCaption,'small'))
        } else if (message.body === videoRequestBody) {
            const status = outgoing ? words.outgoingCall : words.incomingCall
            bubble.append(box('row',icon('video'),box('stack tight',node('strong','',words.videoCall),label(status,'small'))))
        } else bubble.append(label(message.body))
        const stamp = label(chatTime(date), 'messageTime')
        let receipt
        if (outgoing) {
            receipt = label(' · ' + words.readReceipt, 'readReceipt')
            receipt.dataset.seq = message.sequence
            stamp.append(receipt)
        }
        const element = box('row messageRow' + (outgoing ? ' outgoing' : ''), portrait, box('stack messageBody', bubble, stamp))
        return {message, outgoing, portrait, element, slot, receipt}
    }

    function renderMessages(messages) {
        const today = new Date().toDateString()
        if (messages === displayedMessages && today === displayedDay) return
        const oldHeight = p.body.scrollHeight
        const oldOffset = p.body.scrollTop
        const ordered = []
        const nextCells = new Map()
        const nextDays = new Map()
        let lastDay = ''
        for (const message of messages) {
            const date = new Date(message.createdAt)
            const day = date.toDateString()
            if (lastDay !== day) {
                lastDay = day
                const title = day === today ? words.today : formatDate(date, {dateStyle:'medium'})
                const stamp = dayStamps.get(day) || label(title, 'dayStamp')
                if (stamp.textContent !== title) stamp.textContent = title
                nextDays.set(day, stamp)
                ordered.push(stamp)
            }
            const key = message.id || message.senderBusinessID + ':' + message.clientMessageID
            let cell = messageCells.get(key)
            if (cell?.message !== message) cell = makeMessageCell(message, date)
            nextCells.set(key, cell)
            ordered.push(cell.element)
        }
        // 只释放已移出消息窗口的图片，新增消息不会打断其他图片的加载。
        for (const [key, cell] of messageCells) {
            if (!cell.slot || nextCells.get(key) === cell) continue
            photos.unobserve(cell.slot)
            if (!photoURLs.has(key)) continue
            URL.revokeObjectURL(photoURLs.get(key))
            photoURLs.delete(key)
        }
        messageCells = nextCells
        dayStamps = nextDays
        displayedMessages = messages
        displayedDay = today
        if (!ordered.length) ordered.push(noMessages)
        if (loadError?.isConnected) ordered.unshift(loadError)
        syncChildren(p.body, ordered)
        updateConversation()
        if (pinned) bottom()
        else p.body.scrollTop = oldOffset + Math.min(0, p.body.scrollHeight - oldHeight)
    }
    p.listen('conversations', updateConversation)
    p.listen('messages', ({detail}) => {
        if (!suspended && detail.id === id) renderMessages(detail.data)
    })
    async function openConversation(value) {
        id = value
        if (!id) return
        const work = p.workSignal
        const cached = chatState?.messages.get(id)
        if (cached) renderMessages(cached)
        const latest = session.conversations.find(item => item.id === id)?.lastMessageSeq || 0
        const missing = latest > (cached?.at(-1)?.sequence || 0)
        if (!cached || missing || Date.now() - refreshedAt >= listFreshnessMs) {
            await api('messages', {id}, p)
            if (work.aborted) return
            refreshedAt = Date.now()
        }
        await markRead()
    }
    async function initialize() {
        const work = p.workSignal
        try {
            if (!id) {
                const list = await api('conversationList', {}, p)
                if (work.aborted) return
                if (!id) id = list.find(c => c.businessID === user.businessId)?.id
            }
            await openConversation(id)
            if (work.aborted) return
            loadError?.remove()
            if (!id) syncChildren(p.body, [noMessages, firstConversation])
            ready = true
            resize()
        } catch (error) {
            if (work.aborted || p.signal.aborted || suspended || error.message === 'cancelled') return
            loadError?.remove()
            loadError = empty(words.loadFailed, errorText(error), initialize)
            p.body.prepend(loadError)
        }
    }
    async function acceptConversation(value) {
        if (id || !value) return
        const work = p.workSignal
        await openConversation(value)
        if (work.aborted || session.conversations.some(item => item.id === value)) return
        await api('conversations', {}, p)
    }
    p.listen('chatEvent', ({detail}) => {
        if (detail.sender === session.user.businessId && draftMessage?.id === detail.clientID) {
            draftMessage = null
            input.value = ''
            resize()
            if (!suspended) acceptConversation(detail.id).catch(errors)
        }
        if (suspended || detail.sender !== user.businessId) return
        if (!id) acceptConversation(detail.id).catch(errors)
        else if (detail.id === id) markRead()
    })
    p.resume = () => {
        if (!suspended || p.signal.aborted || activePage() !== p || backgrounded) return
        suspended = false
        observer.observe(p.body)
        for (const cell of messageCells.values()) {
            if (cell.slot) photos.observe(cell.slot)
            if (cell.outgoing) updateAvatar(cell.portrait, session.user)
        }
        initialize()
    }
    p.listen('active', p.resume)
    p.listen('modalClosed', markRead)
    p.listen('chatConnected', event => {
        if (!event.detail?.reconnected) return
        refreshedAt = 0
        if (ready && id && !suspended && activePage() === p) openConversation(id).catch(errors)
    })
    function destination() { return id ? {id} : {recipient:user.businessId} }
    function chooseImage() {
        if (!ready) return
        const s = sheet(words.photoOptions)
        const camera = node('input')
        camera.type = 'file'
        camera.accept = 'image/*'
        camera.setAttribute('capture','environment')
        camera.hidden = true
        camera.onchange = async () => {
            const file = camera.files?.[0]
            if (!file || p.signal.aborted) return
            const url = URL.createObjectURL(file)
            try {
                const preview = await resizedJPEG(url,1920,s.workSignal)
                if (s.signal.aborted) return
                s.onClose = () => previewImage(preview)
                s.close()
            } catch (error) {
                if (!s.signal.aborted && error.message !== 'cancelled') notify(words.imageFailed)
            } finally {
                camera.value = ''
                URL.revokeObjectURL(url)
            }
        }
        s.body.append(camera, listButton(words.takePhoto, () => camera.click(), 'camera'),
            listButton(words.pickPhoto, async () => {
                const work = s.workSignal
                const preview = await nativeCall('pickPhoto', {original:false})
                if (work.aborted) return
                s.onClose = () => previewImage(preview)
                s.close()
            }, 'image'))
    }
    function previewImage(preview) {
        if (p.signal.aborted || !preview) return
        const s = sheet(words.chooseImage, user.name)
        const image = node('img','fullPhoto')
        image.src = preview
        image.alt = words.photoMessage
        s.body.append(image)
        const clientID = messageID()
        s.signal.addEventListener('abort', () => image.removeAttribute('src'))
        s.footer.append(button(words.sendMessage, async () => {
            s.submitting = true
            try {
                const data = atob(preview.split(',')[1])
                if (data.length > 5 * 1024 * 1024) throw Error(words.photoTooBig)
                const bytes = new Uint8Array(data.length)
                for (let i = 0; i < data.length; i++) bytes[i] = data.charCodeAt(i)
                const photo = new Blob([bytes], {type:'image/jpeg'})
                pinned = true
                const conversation = await api('sendPhoto', {...destination(), clientID, photo}, p)
                await acceptConversation(conversation)
            } finally { s.submitting = false }
            s.close()
        }, 'primary', 'send'))
    }
    async function sendText() {
        const body = input.value.trim()
        if (!ready || sending || !body || suspended) return
        sending = true
        resize()
        // 同一草稿在断网重试时沿用服务端幂等键，直到收到回执或用户修改内容。
        if (!draftMessage || draftMessage.body !== body) draftMessage = {body, id:messageID()}
        const clientID = draftMessage.id
        pinned = true
        try {
            const conversation = await api('send', {...destination(),clientID,body},p)
            if (draftMessage?.id === clientID) {
                input.value = ''
                draftMessage = null
            }
            await acceptConversation(conversation)
            if (!suspended && activePage() === p && !modals.childElementCount) input.focus()
        } finally {
            sending = false
            resize()
        }
    }
    async function sendGift(item, clientID) {
        pinned = true
        const conversation = await api('sendGift', {...destination(),clientID,giftID:item.id},p)
        await acceptConversation(conversation)
    }
    initialize()
}
function giftPicker(user, sendGift) {
    const s = sheet(words.thankYou, words.forRecipient + user.name)
    s.panel.classList.add('giftSheet')
    let selectedID
    function refresh(continueSend = false) {
        return load(s, async () => {
            const catalog = await api('gifts', {}, s)
            const previous = catalog.gifts.find(item => item.id === selectedID)
            let chosen = previous || catalog.gifts[0]
            session.user.balanceCoins = catalog.balanceCoins
            const grid = box('giftGrid')
            const next = nextButton(words.sendGift, () => {
                if (!chosen) return
                if (chosen.priceCoins > catalog.balanceCoins) return lowBalance(s, refresh)
                giftConfirmation(user, chosen, catalog.balanceCoins, sendGift, s, refresh)
            })
            function select(item) {
                chosen = item
                selectedID = item.id
                for (const cell of grid.children) {
                    const active = cell.dataset.gift === String(item.id)
                    cell.classList.toggle('selected', active)
                    cell.setAttribute('aria-pressed', String(active))
                }
                next.firstChild.textContent = words.sendGift + ' · ' + words.coinCount(item.priceCoins)
            }
            for (const item of catalog.gifts) {
                const cell = button('', () => select(item), 'stack giftCell')
                cell.dataset.gift = item.id
                cell.append(remote(item.imageURL, 'giftImage'), node('strong','',item.name),
                    box('row small', icon('coin',18), label(words.coinCount(item.priceCoins))), icon('checked', 22))
                grid.append(cell)
            }
            next.disabled = !chosen
            if (chosen) select(chosen)
            const balance = box('spread giftBalance',
                box('row',icon('coin',24),label(words.coinCount(catalog.balanceCoins))),
                button(words.getCoins, () => openPackages(s, refresh), 'plain small'))
            return () => {
                s.body.replaceChildren(grid, hint(words.giftTerms))
                s.footer.replaceChildren(balance, next)
                if (previous) {
                    grid.querySelector('[aria-pressed=true]')?.scrollIntoView({block:'nearest'})
                    if (continueSend && previous.priceCoins <= catalog.balanceCoins) {
                        giftConfirmation(user, previous, catalog.balanceCoins, sendGift, s, refresh)
                    }
                }
            }
        })
    }
    refresh()
}

function lowBalance(owner, refresh) {
    const dialog = sheet(words.lowBalance, words.insufficientCoins, 'lowCoins')
    dialog.footer.append(nextButton(words.getCoins, () => {
        dialog.onClose = () => openPackages(owner, () => refresh(true)).catch(error => notify(errorText(error)))
        dialog.close()
    }), button(words.cancel, () => dialog.close(), 'plain'))
}

function giftConfirmation(user, item, balance, sendGift, picker, refresh) {
    const s = sheet(words.sendGiftPrompt, words.forRecipient + user.name)
    const clientID = messageID()
    s.body.append(box('profileHero stack',remote(item.imageURL,'giftImage'),heading(item.name)),
        box('spread',label(words.cost),label(words.coinCount(item.priceCoins))),
        box('spread',label(words.balanceAfter),label(words.coinCount(balance - item.priceCoins))))
    const send = button(words.confirmSend, async () => {
        s.submitting = true
        try {
            await sendGift(item,clientID)
            events.dispatchEvent(new CustomEvent('profileChanged', {detail:user.businessId}))
            // 发送已获确认，刷新余额失败时也不能重新扣款。
            s.onClose = () => picker.close()
            const userAtSend = session.user
            api('coins').then(data => {
                if (session.user !== userAtSend) return
                userAtSend.balanceCoins = data.balance
                events.dispatchEvent(new Event('balanceChanged'))
            }).catch(() => {})
        } catch (error) {
            if (error.message !== words.insufficientCoins) throw error
            s.onClose = () => lowBalance(picker, refresh)
        } finally { s.submitting = false }
        s.close()
    }, 'primary', 'gift')
    s.footer.append(send,button(words.chooseGift, () => s.close(), 'plain'))
}

async function openPackages(owner, onCredit) {
    const work = owner.workSignal
    const data = await api('coins', {}, owner)
    if (work.aborted || owner.element.closest('[inert]') || backgrounded) return
    packages(data.purchaseOptions, data.balance, onCredit)
}

function coins() {
    const p = page(words.yourCoins)
    p.body.classList.add('stack','wallet')
    const refresh = () => load(p, async () => {
        const data = await api('coins',{},p)
        return () => {
            const buy = button(words.getCoins, () => openPackages(p), 'primary','coin')
            p.footer.replaceChildren(buy)
            buy.disabled = !data.purchaseOptions.length || session.buying
            p.body.replaceChildren(label(words.smallGestures,'eyebrow'),heading(words.smallGesture),
                box('profileHero stack',emptyArt('presents'),box('row',icon('coin',40),heading(data.balance.toLocaleString(appLocale)),label(words.coinUnit(data.balance),'muted'))),
                hint(words.thankSomeone),
                hint(words.coinTerms))
        }
    })
    p.resume = refresh
    p.listen('purchaseEnded',refresh)
    p.listen('balanceChanged',refresh)
    refresh()
}
function packages(options, balance, onCredit) {
    const s = sheet(words.getCoins)
    let selected = options[0]
    const list = box('packageGrid')
    s.panel.classList.add('coinSheet')
    const pay = nextButton(words.getCoins, async () => {
        if (!selected || session.buying || backgrounded) return
        s.submitting = true
        try {
            // 仅在原生完成付款且服务端确认入账后展示成功结果。
            const purchase = api('purchase', {product:selected.code, amountCoins:selected.amountCoins}, s)
            draw()
            const result = await purchase
            session.user.balanceCoins = result.balanceCoins
            s.onClose = () => {
                const success = sheet(words.rechargeDone, '', 'coinSuccess')
                success.body.append(heading('+' + words.coinCount(result.creditedCoins)),
                    hint(words.balanceNow + ' · ' + words.coinCount(result.balanceCoins)))
                success.footer.append(nextButton(words.done, () => success.close()))
                if (onCredit) success.onClose = onCredit
                events.dispatchEvent(new Event('balanceChanged'))
            }
        } finally {
            s.submitting = false
            draw()
        }
        s.close()
    })
    function draw() {
        list.replaceChildren()
        for (const [index, option] of options.entries()) {
            const b = button('', () => { selected = option; draw() }, 'package')
            b.setAttribute('aria-pressed', String(selected === option))
            const art = box('coinPile')
            for (let i = 0; i <= Math.min(index, 5); i++) art.append(icon('coin', 30))
            b.append(art, node('strong', '', option.amountCoins.toLocaleString(appLocale)), label(words.coinUnit(option.amountCoins)), label(option.priceDisplay))
            b.disabled = session.buying
            list.append(b)
        }
        pay.disabled = session.buying || !selected
        if (session.buying) pay.firstChild.textContent = words.processing
        else if (selected) pay.firstChild.textContent = words.packageCTA(selected.amountCoins, selected.priceDisplay)
        else pay.firstChild.textContent = words.packageUnavailable
    }
    const banner = box('spread balanceBanner',
        box('stack tight', label(words.balanceNow),
            box('row', node('strong', '', balance.toLocaleString(appLocale)), label(words.coinUnit(balance)))),
        icon('coin', 64))
    s.body.append(banner, node('h3', '', words.selectPackage), list, hint(words.paymentInfo), hint(words.consumableInfo))
    s.footer.append(pay)
    draw()
}

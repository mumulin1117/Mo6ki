'use strict'

const app = document.querySelector('#app')
const pages = document.querySelector('#pages')
const tabBar = document.querySelector('#tabs')
tabBar.setAttribute('aria-label', words.mainNavigation)
const modals = document.querySelector('#modals')
const notices = document.querySelector('#toast')
const events = new EventTarget()
// 普通返回在一分钟内直接使用原列表。业务变更和主动下拉不受该时间限制。
const listFreshnessMs = 60_000
const session = { user: null, filter: null, conversations: [], buying: false }
const tabs = [
    [words.discover, 'home', () => discover()],
    [words.friends, 'friends', () => friends()],
    [words.messages, 'chat', () => conversations()],
    [words.profile, 'user', () => profile()]
]
let stacks = [[]]
let tab = 0
let signedIn = false
let toastTimer
let counter = 0
let generation = 0

// 只通过桥接访问系统能力，网络和页面状态由 H5 管理。
async function nativeCall(method, params = {}) {
    const id = `${Date.now()}-${++counter}`
    const bridge = window.webkit.messageHandlers.moki
    return bridge.postMessage({ version: 1, id, method, params })
}

function receiveMoKiEvent(event) {
    if (event.event === 'interruptTouches') return cancelTouches()
    if (event.event === 'background') return setBackground(true)
    if (event.event === 'active' && backgrounded) return setBackground(false)
    if (event.event === 'signedOut') {
        signOut()
        return
    }
    if (event.event === 'conversations') session.conversations = event.data
    if (event.event === 'purchaseEnded') session.buying = false
    events.dispatchEvent(new CustomEvent(event.event, { detail: event }))
}

// 业务错误和桥接提示已本地化，脚本或解析异常不应把技术细节展示给用户。
function errorText(error) {
    if (error?.message === 'cancelled') return ''
    if (error?.name === 'Error' && error.message) return error.message
    return words.retryRequest
}

function notify(message) {
    if (!message || String(message).includes('cancelled')) return
    clearTimeout(toastTimer)
    notices.hidden = false
    notices.textContent = message
    notices.getAnimations().forEach(animation => animation.cancel())
    if (!matchMedia('(prefers-reduced-motion: reduce)').matches) {
        notices.animate([{ opacity: 0, transform: 'translateY(-14px)' }, { opacity: 1, transform: 'none' }], { duration: 240 })
    }
    toastTimer = setTimeout(() => notices.hidden = true, 3000)
}

function node(tag, cls = '', text) {
    const el = document.createElement(tag)
    if (['img', 'video', 'a', 'button'].includes(tag)) el.draggable = false
    if (cls) el.className = cls
    if (text != null) el.textContent = text
    return el
}
function box(cls, ...children) {
    const el = node('div', cls)
    el.append(...children.filter(item => item != null))
    return el
}
function label(text, cls = '') { return node('span', cls, text) }
function hint(text) { return node('p', 'muted', text) }
function heading(text) { return node('h2', '', text) }

// 保持未变的节点留在原位，尤其不能把已解码的头像和侧滑中的行先移出再插回。
function syncChildren(parent, orderedNodes) {
    const wanted = new Set(orderedNodes)
    for (const child of Array.from(parent.childNodes)) {
        if (!wanted.has(child)) child.remove()
    }
    let cursor = parent.firstChild
    for (const item of orderedNodes) {
        if (item === cursor) cursor = cursor.nextSibling
        else parent.insertBefore(item, cursor)
    }
}

function remote(url, cls, fallback = '', loading = 'lazy') {
    const image = node('img', cls)
    image.remoteURL = url || ''
    image.requestedURL = image.remoteURL
    image.alt = ''
    image.decoding = 'async'
    image.loading = loading
    image.referrerPolicy = 'no-referrer'
    image.onerror = () => {
        image.onerror = null
        if (url) image.remoteURL = null
        if (fallback) image.src = imagePath(fallback)
        else image.hidden = true
    }
    if (!url) {
        image.onerror()
        return image
    }
    try {
        const source = new URL(url)
        if (source.protocol !== 'https:' || source.username || source.password) throw Error()
        image.src = source.href
    } catch {
        image.onerror()
    }
    return image
}

// 同一人的新图先在屏幕外解码，成功后再更新原节点。连续换图时只提交最后一次结果。
function updateRemoteImage(image, url, fallback = '') {
    const requested = url || ''
    image.requestedURL = requested
    if (image.pendingImage?.remoteURL === requested) return
    image.pendingImage = null
    if (image.remoteURL === requested) return
    if (!requested) {
        image.remoteURL = ''
        image.onerror = null
        image.hidden = !fallback
        if (fallback) image.src = imagePath(fallback)
        else image.removeAttribute('src')
        return
    }
    const incoming = remote(requested, image.className, '', 'eager')
    image.pendingImage = incoming
    incoming.decode().then(() => {
        if (image.pendingImage !== incoming || !incoming.naturalWidth) return
        image.remoteURL = requested
        image.onerror = () => {
            image.onerror = null
            image.remoteURL = null
            if (fallback) image.src = imagePath(fallback)
            else image.hidden = true
        }
        image.decoding = 'sync'
        image.src = incoming.src
        image.hidden = false
    }).catch(() => {
        // 弱网时继续展示上一次可用的图，后续刷新仍可重试。
    }).finally(() => {
        if (image.pendingImage === incoming) image.pendingImage = null
    })
}

// 即使列表内容没有变化，网络恢复后也要给之前失败的头像一次重试机会。
function retryPortraits(container) {
    for (const image of container.querySelectorAll('img.portrait')) {
        if (image.requestedURL && image.requestedURL !== image.remoteURL && !image.pendingImage) {
            updateRemoteImage(image, image.requestedURL)
        }
    }
}

function avatar(person, size = 52, photo) {
    const name = person?.name || words.guest
    const image = photo || remote(person?.avatarUrl || person?.avatarURL, 'portrait')
    const el = box('avatar', label(Array.from(name)[0].toUpperCase()), image)
    el.style.setProperty('--size', size + 'px')
    return el
}
function updateAvatar(element, person) {
    const initial = Array.from(person?.name || words.guest)[0].toUpperCase()
    if (element.firstElementChild.textContent !== initial) element.firstElementChild.textContent = initial
    updateRemoteImage(element.querySelector('img'), person?.avatarUrl || person?.avatarURL)
}
function button(title, action, cls = 'primary', symbol) {
    const b = node('button', cls)
    b.type = 'button'
    if (symbol) b.append(icon(symbol))
    if (title) b.append(label(title))
    b.onclick = () => runAction(b, action)
    return b
}
async function runAction(button, action) {
    const footer = button.closest('.pageFooter, .sheetFooter')
    if (button.disabled || button.dataset.busy || button.closest('[inert]') || footer?.hasAttribute('aria-busy')) return
    // 业务校验可能在等待期间改变 disabled，完成后只清除本次操作的锁。
    button.dataset.busy = '1'
    try {
        const task = action(button)
        if (!task?.then) return
        footer?.setAttribute('aria-busy', 'true')
        button.setAttribute('aria-busy', 'true')
        button.setAttribute('aria-disabled', 'true')
        await task
    } catch (error) {
        if (button.isConnected && !button.closest('[inert]')) notify(errorText(error))
    } finally {
        delete button.dataset.busy
        footer?.removeAttribute('aria-busy')
        button.removeAttribute('aria-busy')
        button.removeAttribute('aria-disabled')
    }
}
function iconButton(name, title, action, cls = 'iconButton') {
    const b = button('', action, cls, name)
    b.setAttribute('aria-label', title)
    return b
}
function nextButton(title, action) {
    return button(title, action)
}
function field(placeholder, value = '', type = 'text', limit = 100) {
    const input = node(type === 'textarea' ? 'textarea' : 'input', 'field')
    if (type !== 'textarea') input.type = type
    input.placeholder = placeholder
    input.setAttribute('aria-label', placeholder)
    input.value = value
    input.maxLength = limit
    return input
}
function empty(title, description, action, retry = words.retry) {
    return box('empty stack', heading(title), hint(description), action ? button(retry, action, 'outline') : null)
}
function activePage() { return stacks[tab].at(-1) }
function scope(element) {
    const lifecycle = new AbortController()
    const signal = lifecycle.signal
    let work = new AbortController()
    const owner = {
        element, signal,
        // 页面可返回时保留输入和监听，仅终止这一轮触摸及上传等临时工作。
        get workSignal() { return work.signal },
        interrupt() {
            work.abort()
            work = new AbortController()
            owner.onInterrupt?.()
        },
        cancel() {
            if (signal.aborted) return
            lifecycle.abort()
            work.abort()
        },
        listen(type, callback) { events.addEventListener(type, callback, { signal }) },
        dispose() { owner.cancel(); element.remove() }
    }
    return owner
}

function leavePage(p) {
    cancelTouches()
    if (!p) return
    p.interrupt()
    p.scrollTop = p.body.scrollTop
    if (p.element.contains(document.activeElement)) document.activeElement.blur()
    p.element.inert = true
}

function page(title, hiddenBar = false) {
    const stack = stacks[tab]
    const previous = stack.at(-1)
    leavePage(previous)
    const body = box('scroll')
    const left = box('row')
    const right = box('row')
    if (previous) {
        const back = iconButton('back', words.back, () => pop(), 'back')
        left.append(back)
    }
    const bar = box('bar', left, node('h1', '', title), right)
    bar.hidden = hiddenBar
    const footer = box('stack pageFooter')
    const element = box('page', bar, body, footer)
    const p = scope(element)
    Object.assign(p, {body, bar, left, right, footer})
    if (signedIn && !previous) element.classList.add('tabRoot')
    stack.push(p)
    pages.append(element)
    updateTabs()
    if (previous) {
        move(element, '100%', '0%', 340)
        move(previous.element, '0%', '-25%', 340)
        swipeBack(p, previous)
    }
    return p
}
function move(el, from, to, duration) {
    if (matchMedia('(prefers-reduced-motion: reduce)').matches) duration = 0
    for (const animation of el.getAnimations()) animation.cancel()
    el.style.transform = 'translateX(' + to + ')'
    const animation = el.animate([{ transform: `translateX(${from})` }, { transform: `translateX(${to})` }],
        { duration, easing: 'cubic-bezier(.22,.73,.25,1)' })
    el.transition = animation
    if (el === tabBar.parentElement && to === '-25%') {
        animation.onfinish = () => {
            if (tabBar.parentElement === el && el.inert) tabBar.hidden = true
        }
    }
    return animation
}
function pop(progress = 0) {
    const stack = stacks[tab]
    if (stack.length < 2 || modals.childElementCount || activePage().locked) return
    const current = stack.pop()
    leavePage(current)
    const previous = stack.at(-1)
    current.cancel()
    previous.element.inert = false
    previous.body.scrollTop = previous.scrollTop
    updateTabs()
    const duration = Math.max(100, 300 * (1 - progress))
    move(previous.element, (progress - 1) * 25 + '%', '0%', duration)
    move(current.element, progress * 100 + '%', '100%', duration).onfinish = () => current.dispose()
    previous.resume?.()
}

function swipeBack(current, previous) {
    current.element.classList.add('pushPage')
    bindScrollBack(current, begin)

    current.element.addEventListener('pointerdown', start => {
        // 正文触摸只走一条路径，导航栏、底栏、鼠标和触控笔仍使用指针事件。
        if (start.pointerType === 'touch' && current.body.contains(start.target)) return
        const swipe = begin(start)
        if (!swipe) return
        trackPointer(current.element, start, swipe.follow, swipe.finish, {capture:false})
    }, {signal:current.signal})

    function begin(start, scrollTouch = false) {
        if (current !== activePage() || current.locked || modals.childElementCount) return
        if (current.element.inert || current.element.transition?.playState === 'running') return
        if (editableTarget(start.target) || start.target.closest('.rail, .wheel, .cards, [role="slider"], video, [inert]')) return

        // 横向列表优先回到自己的起点。已在最左侧时才允许从屏幕左缘返回。
        const edge = start.clientX <= 32
        const horizontal = start.target.closest('.dinnerPager, .giftRail, .swipeRow, .recentPeople')
        const startLeft = horizontal?.scrollLeft
        if (horizontal && horizontal.scrollWidth > horizontal.clientWidth + 1 &&
            (!edge || Math.abs(startLeft) > 1)) return
        const width = pages.clientWidth
        if (!width) return
        const vertical = scrollTouch ? start.target.closest('.dinnerPager > .stack, .scroll') : null
        const startTop = vertical?.scrollTop
        const threshold = edge ? 5 : 9
        let dragging = false
        let rejected = false
        let progress = 0
        const samples = [start]

        function follow(event) {
            if (rejected) return 'scroll'
            const dx = event.clientX - start.clientX
            const dy = Math.abs(event.clientY - start.clientY)
            if (!dragging) {
                // 只在起手阶段判定方向。滚动已开始时，即使随后转向也不移动页面。
                if ((vertical && Math.abs(vertical.scrollTop - startTop) > 1) ||
                    (horizontal && Math.abs(horizontal.scrollLeft - startLeft) > 1) ||
                    current.locked || current !== activePage() || modals.childElementCount) {
                    rejected = true
                    return 'scroll'
                }
                if (Math.max(Math.abs(dx), dy) < threshold) return 'pending'
                if (dx <= dy * (edge ? 1.2 : 1.6)) {
                    rejected = true
                    return 'scroll'
                }
                dragging = true
                suppressClick = true
                releasePress()
                if (previous.element === tabBar.parentElement) tabBar.hidden = false
            }
            progress = Math.min(1, Math.max(0, dx / width))
            current.element.style.transform = 'translateX(' + progress * 100 + '%)'
            previous.element.style.transform = 'translateX(' + (progress - 1) * 25 + '%)'
            // 只用松手前的移动估算速度，停顿或向左收回时不能沿用起手速度。
            samples.push(event)
            while (samples.length > 1 && event.timeStamp - samples[0].timeStamp > 100) samples.shift()
            return 'back'
        }

        function finish(up) {
            if (!dragging) return
            if (up) follow(up)
            const elapsed = up ? up.timeStamp - samples[0].timeStamp : 0
            const velocity = elapsed > 0 ? (up.clientX - samples[0].clientX) / elapsed : 0
            const fastSwipe = progress * width >= (edge ? 24 : 36) && velocity > .55
            const passedThreshold = progress >= .45 && velocity > -.35
            if (up && (fastSwipe || passedThreshold) && !current.locked && current === activePage() &&
                !modals.childElementCount && !backgrounded) {
                pop(progress)
                return
            }
            // 取消时不出栈，不触发生命周期，也不清理当前页输入和媒体。
            const duration = backgrounded ? 0 : Math.min(230, 130 + progress * 180)
            move(current.element, progress * 100 + '%', '0%', duration)
            move(previous.element, (progress - 1) * 25 + '%', '-25%', duration)
        }

        return {follow, finish}
    }
}

function switchTab(index) {
    if (index === tab && activePage()) return
    if (!signedIn || !tabs[index] || modals.childElementCount || activePage()?.locked) return
    leavePage(activePage())
    for (const p of stacks[tab]) p.element.hidden = true
    tab = index
    api('selectTab', {index}).catch(error => notify(errorText(error)))
    for (const p of stacks[tab]) p.element.hidden = false
    if (!activePage()) tabs[index][2]()
    else {
        const current = activePage()
        current.element.inert = false
        current.body.scrollTop = current.scrollTop
        current.resume?.()
    }
    updateTabs()
}
function updateTabs() {
    const root = stacks[tab][0]
    if (!signedIn || !root) {
        tabBar.hidden = true
        if (tabBar.parentElement !== app) app.insertBefore(tabBar, modals)
        return
    }
    // 底栏放在当前一级页内，随该页一起移动，在二级页后方不可点击。
    if (root !== activePage()) return
    if (tabBar.parentElement !== root.element) root.element.append(tabBar)
    tabBar.hidden = false
    // 切换时保留按钮本身，避免焦点、点击区域和选中动画被重置。
    if (!tabBar.childElementCount) {
        for (const [index, [title, name]] of tabs.entries()) {
            const item = button('', () => switchTab(index), 'tab')
            item.dataset.tab = name
            item.setAttribute('aria-label', title)
            tabBar.append(item)
        }
    }
    for (const [index, item] of Array.from(tabBar.children).entries()) {
        item.setAttribute('aria-current', index === tab ? 'page' : 'false')
    }
}
function reset(main) {
    cancelTouches()
    generation++
    for (const stack of stacks) for (const p of stack) p.dispose()
    pages.replaceChildren()
    for (const overlay of Array.from(modals.children)) overlay.destroy()
    clearTimeout(toastTimer)
    notices.hidden = true
    tab = 0
    signedIn = main
    stacks = main ? [[], [], [], []] : [[]]
    updateTabs()
}
function signOut() {
    reset(false)
    Object.assign(session, { user: null, filter: null, conversations: [], buying: false })
    welcome()
}
function enter(user, selectedTab = 0) {
    session.user = user
    if (!user.profileCompleted) return beginRegistration({ draftKey: 'legacy-' + user.businessId, suggestedName: user.name })
    reset(true)
    if (accessToken) startChat(user.businessId)
    if (tabs[selectedTab]) tab = selectedTab
    tabs[tab][2]()
}
// 底部面板与居中确认共用遮罩、焦点和关闭生命周期，只有底部面板支持拖拽。
function lockBackground(locked) {
    pages.inert = tabBar.inert = locked
    app.classList.toggle('modalOpen', locked)
}
function sheet(title, subtitle = '', illustration = '') {
    cancelTouches()
    const centered = Boolean(illustration)
    const body = box('stack sheetBody')
    const footer = box('stack sheetFooter')
    const header = box('sheetHead')
    if (centered) {
        const art = box('confirmationArt ' + illustration)
        art.setAttribute('aria-hidden', 'true')
        body.append(art, heading(title))
        if (subtitle) body.append(hint(subtitle))
    } else {
        header.append(box('grabber'), heading(title))
        if (subtitle) header.append(hint(subtitle))
    }
    const panel = box('sheet', centered ? null : header, body, footer)
    const overlay = box(centered ? 'overlay confirmation' : 'overlay', panel)
    const s = scope(overlay)
    Object.assign(s, {body, footer, panel, header})
    overlay.interrupt = s.interrupt
    const previous = document.activeElement
    const originPage = activePage()
    previous?.blur()
    const underlay = modals.lastElementChild
    if (underlay) underlay.inert = true
    lockBackground(true)
    panel.setAttribute('role', centered ? 'alertdialog' : 'dialog')
    panel.setAttribute('aria-modal', 'true')
    panel.setAttribute('aria-label', title)
    overlay.destroy = () => {
        s.dispose()
        if (underlay?.isConnected) underlay.inert = false
        lockBackground(modals.childElementCount > 0)
    }
    modals.append(overlay)
    // 小屏或键盘弹出时，至少为内容预留一次可触摸的高度。
    const sizing = new ResizeObserver(() => {
        if (s.signal.aborted || !panel.clientHeight) return
        const room = panel.clientHeight - header.offsetHeight - footer.offsetHeight
        const needsScroll = body.childElementCount && room < Math.min(body.scrollHeight, 88)
        panel.classList.toggle('wholeScroll', Boolean(needsScroll))
    })
    for (const part of [panel, header, footer, body]) sizing.observe(part)
    s.signal.addEventListener('abort', () => sizing.disconnect())
    const reduced = matchMedia('(prefers-reduced-motion: reduce)').matches
    const duration = reduced ? 0 : (centered ? 210 : 310)
    const timing = { duration, easing: 'cubic-bezier(.2,.75,.2,1)' }
    const hidden = centered ? { transform: 'scale(.94)', opacity: 0 } : { transform: 'translateY(100%)' }
    const shown = { transform: 'translateY(0)', opacity: 1 }
    const backdrop = getComputedStyle(overlay).backgroundColor
    overlay.animate([{ backgroundColor: 'transparent' }, { backgroundColor: backdrop }], timing)
    panel.animate([hidden, shown], timing)
    s.close = () => {
        if (overlay.inert || s.signal.aborted || s.submitting) return
        cancelTouches()
        overlay.inert = true
        const current = getComputedStyle(panel)
        const start = { transform: current.transform, opacity: current.opacity }
        panel.getAnimations().forEach(animation => animation.cancel())
        overlay.animate([{ backgroundColor: backdrop }, { backgroundColor: 'transparent' }], { ...timing, fill: 'forwards' })
        const animation = panel.animate([start, hidden], { ...timing, fill: 'forwards' })
        animation.onfinish = () => {
            if (s.signal.aborted) return
            overlay.destroy()
            if (originPage?.signal.aborted || activePage() !== originPage) return
            if (previous?.isConnected && previous.matches('button')) previous.focus({preventScroll:true})
            s.onClose?.()
            if (!modals.childElementCount) events.dispatchEvent(new Event('modalClosed'))
        }
    }
    const close = iconButton('close', words.close, () => s.close(), 'sheetClose')
    panel.append(close)
    overlay.onclick = event => { if (event.target === overlay) s.close() }
    overlay.onkeydown = event => { if (event.key === 'Escape') s.close() }
    close.focus({preventScroll:true})
    if (centered) return s

    header.onpointerdown = start => {
        if (s.submitting || (panel.classList.contains('wholeScroll') && !start.target.closest('.grabber'))) return
        let distance = 0
        trackPointer(header, start, event => {
            if (!distance) panel.getAnimations().forEach(animation => animation.cancel())
            distance = Math.max(event.clientY - start.clientY, 0)
            panel.style.transform = 'translateY(' + distance + 'px)'
        }, up => {
            if (!distance) return
            if (up && !s.submitting && distance > Math.min(130, panel.clientHeight * .33)) {
                s.close()
                return
            }
            const from = {transform:panel.style.transform}
            panel.style.transform = ''
            panel.animate([from, shown], timing)
        })
    }
    return s
}

function confirmAction(title, message, actionTitle, action, illustration = '') {
    const s = sheet(title, message, illustration)
    let cancelTitle = words.cancel
    if (illustration === 'delete') cancelTitle = words.keepAccount
    if (illustration === 'cancel') cancelTitle = words.keepSeat
    const cancel = button(cancelTitle, () => s.close(), 'plain')
    const submit = button(actionTitle, async () => {
        s.submitting = true
        cancel.disabled = true
        try {
            await action()
        } finally {
            s.submitting = false
            cancel.disabled = false
        }
        s.close()
    }, illustration === 'delete' ? 'primary danger' : 'primary')
    s.footer.append(submit, cancel)
    return s
}

async function load(target, render, {propagateError = false} = {}) {
    const revision = target.revision = (target.revision || 0) + 1
    const spinner = box('spinner')
    if (!target.body.children.length) target.body.append(spinner)
    try {
        const draw = await render()
        if (revision !== target.revision || target.signal.aborted) throw Error('cancelled')
        if (!draw) {
            retryPortraits(target.body)
            return
        }
        if (gesture && target.body.contains(gesture.element)) cancelTouches()
        // 数据刷新会替换子节点，保留滚动列表和横向滑轨的位置。
        const selector = '.dinnerPager > .stack, .recentPeople, .giftRail'
        const offsets = Array.from(target.body.querySelectorAll(selector), el => [el.scrollLeft, el.scrollTop])
        const top = target.body.scrollTop
        draw()
        target.hasContent = true
        retryPortraits(target.body)
        if (top && target.body.scrollTop !== top) target.body.scrollTop = top
        if (offsets.length) {
            target.body.querySelectorAll(selector).forEach((el, i) => {
                if (!offsets[i]) return
                const [left, top] = offsets[i]
                if (el.scrollLeft !== left || el.scrollTop !== top) el.scrollTo(left, top)
            })
        }
    } catch (error) {
        if (target.signal.aborted || revision !== target.revision || error?.message === 'cancelled') {
            if (propagateError) throw Error('cancelled')
            return
        }
        // 后台更新失败时保留可用内容。首次加载和已失去访问权限的页面仍显示重试入口。
        const unavailable = error?.message === words.contentUnavailable || error?.message === words.noAccess
        if (!target.hasContent || !target.body.childElementCount || unavailable) {
            target.hasContent = false
            target.body.replaceChildren(empty(words.loadFailed, errorText(error), () => load(target, render)))
        } else if (!propagateError && !target.element.closest('[inert], [hidden]')) {
            notify(errorText(error))
        }
        if (propagateError) throw error
    } finally { spinner.remove() }
}

// 缩放饭局封面，重编码后不携带拍摄位置。
async function resizedJPEG(url, longestSide, signal) {
    if (signal?.aborted) throw Error('cancelled')
    const source = new Image()
    const canvas = document.createElement('canvas')
    const cancel = () => source.removeAttribute('src')
    signal?.addEventListener('abort', cancel, {once:true})
    try {
        source.src = url
        await source.decode()
        if (signal?.aborted) throw Error('cancelled')
        const scale = Math.min(1, longestSide / Math.max(source.naturalWidth, source.naturalHeight))
        canvas.width = Math.max(1, Math.round(source.naturalWidth * scale))
        canvas.height = Math.max(1, Math.round(source.naturalHeight * scale))
        canvas.getContext('2d').drawImage(source, 0, 0, canvas.width, canvas.height)
        const preview = canvas.toDataURL('image/jpeg', .84)
        if (!preview.startsWith('data:image/jpeg;base64,')) throw Error(words.imageFailed)
        return preview
    } catch {
        throw Error(signal?.aborted ? 'cancelled' : words.imageFailed)
    } finally {
        signal?.removeEventListener('abort', cancel)
        cancel()
        canvas.width = canvas.height = 0
    }
}

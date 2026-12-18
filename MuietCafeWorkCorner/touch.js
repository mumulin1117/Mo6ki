'use strict'

// 点击由浏览器产生，业务手势只在确认方向后接管。输入区始终保留系统行为。
function editableTarget(target) {
    return target instanceof Element && (target.isContentEditable || !!target.closest('input, textarea, select'))
}

for (const type of ['dragstart', 'contextmenu', 'selectstart']) {
    document.addEventListener(type, event => {
        if (!editableTarget(event.target)) event.preventDefault()
    }, true)
}

let press = null
let gesture = null
let suppressClick = false
let backgrounded = false

function releasePress() {
    if (!press) return
    clearTimeout(press.timer)
    press.element.classList.remove('pressed')
    press = null
}

function cancelTouches() {
    if (press || gesture) suppressClick = true
    releasePress()
    gesture?.cancel()
}

document.addEventListener('pointerdown', event => {
    if (!event.isPrimary || event.button !== 0) {
        cancelTouches()
        return
    }
    cancelTouches()
    suppressClick = false
    const target = event.target
    if (editableTarget(target)) return
    if (backgrounded || (!modals.childElementCount && activePage()?.element.transition?.playState === 'running')) {
        suppressClick = true
        return
    }
    const element = target.closest('button, a, [role="checkbox"], [role="button"]')
    if (!element || element.matches(':disabled, [data-busy]') || element.closest('[inert]')) return
    press = {element, id:event.pointerId, x:event.clientX, y:event.clientY}
    element.classList.add('pressed')
    if (element.onHold) {
        press.timer = setTimeout(() => {
            if (press?.element !== element || !element.isConnected || element.closest('[inert]')) return
            suppressClick = true
            releasePress()
            element.onHold()
        }, 520)
    }
}, true)

document.addEventListener('pointermove', event => {
    if (press?.id !== event.pointerId) return
    if (Math.hypot(event.clientX - press.x, event.clientY - press.y) > 10) {
        suppressClick = true
        releasePress()
    }
}, true)

document.addEventListener('pointerup', event => {
    if (press?.id === event.pointerId) releasePress()
}, true)
for (const type of ['pointercancel', 'lostpointercapture']) {
    document.addEventListener(type, event => {
        if (type === 'lostpointercapture' && gesture?.id === event.pointerId && !gesture.element.isConnected) gesture.cancel()
        if (press?.id !== event.pointerId) return
        suppressClick = true
        releasePress()
    }, true)
}
document.addEventListener('click', event => {
    if (editableTarget(event.target)) return
    // 保留键盘、辅助功能及组件内部触发的点击。
    if (((backgrounded || suppressClick) && event.detail > 0) || event.target.closest('[inert], [data-busy]')) {
        event.preventDefault()
        event.stopImmediatePropagation()
    }
}, true)

// 捕获仅存在于一次按住至松开的周期。先注销监听再释放，避免丢失捕获时二次提交。
function trackPointer(element, event, move, finish, {capture = true} = {}) {
    if (!event.isPrimary || event.button !== 0 || suppressClick || backgrounded || gesture || !element.isConnected) return
    const id = event.pointerId
    const listeners = new AbortController()
    const options = {signal:listeners.signal}
    function end(up) {
        if (listeners.signal.aborted) return
        listeners.abort()
        gesture = null
        if (capture && element.hasPointerCapture(id)) element.releasePointerCapture(id)
        if (!up) suppressClick = true
        finish(up)
    }
    if (capture) {
        try {
            element.setPointerCapture(id)
        } catch {
            finish(null)
            return
        }
    }
    // 页面右滑保留 WebKit 原有的触摸目标，手指移出原控件后仍能收到结束事件。
    const source = capture ? element : document
    gesture = {id, element, cancel:() => end(null)}
    source.addEventListener('pointermove', e => {
        if (e.pointerId === id) move(e)
    }, options)
    for (const type of ['pointerup', 'pointercancel', 'lostpointercapture']) {
        source.addEventListener(type, e => {
            if (capture && type === 'lostpointercapture' && e.target !== element) return
            if (e.pointerId === id) end(type === 'pointerup' ? e : null)
        }, options)
    }
}

// 正文先记录起点，等方向确定后才占用手势，避免同一次按下的指针事件取消返回。
function bindScrollBack(page, begin) {
    const {body, signal} = page
    const owner = {element:page.element, cancel:() => end(null)}
    let swipe = null
    let finger
    let work

    function point(touch, event) {
        return {clientX:touch.clientX, clientY:touch.clientY, timeStamp:event.timeStamp, target:event.target}
    }

    function end(up) {
        if (!swipe) return
        const current = swipe
        swipe = null
        if (gesture === owner) gesture = null
        current.finish(up)
    }

    body.addEventListener('touchstart', event => {
        if (swipe) end(null)
        if (event.touches.length !== 1 || gesture || backgrounded || event.defaultPrevented) return
        const touch = event.touches[0]
        swipe = begin(point(touch, event), true)
        if (!swipe) return
        finger = touch.identifier
        work = page.workSignal
    }, {passive:true, signal})

    body.addEventListener('touchmove', event => {
        if (!swipe) return
        const touch = event.touches[0]
        if (event.touches.length !== 1 || touch.identifier !== finger || work.aborted ||
            page !== activePage() || page.locked || modals.childElementCount || backgrounded) return end(null)
        if (gesture !== owner) {
            // WebKit 或其他控件已接管时，不先移动页面再回弹。
            if (gesture || event.defaultPrevented || !event.cancelable) return end(null)
        }
        const direction = swipe.follow(point(touch, event))
        if (direction === 'scroll') return end(null)
        if (direction === 'pending') return
        gesture = owner
        if (event.cancelable) event.preventDefault()
    }, {passive:false, signal})

    body.addEventListener('touchend', event => {
        if (!swipe) return
        const touch = event.changedTouches[0]
        if (gesture !== owner || work.aborted || event.touches.length || touch?.identifier !== finger) return end(null)
        end(point(touch, event))
    }, {passive:true, signal})
    body.addEventListener('touchcancel', () => end(null), {passive:true, signal})
    signal.addEventListener('abort', () => end(null), {once:true})
}

// 仅在列表已经位于顶部且起手方向明确向下时接管。横向头像栏和消息左滑保留系统滚动。
function bindPullToRefresh(page, refresh) {
    const {body, signal} = page
    const viewport = box('refreshViewport')
    const art = document.getElementById('refreshArt').content.cloneNode(true)
    const caption = label('')
    const indicator = box('row refreshHint', art, caption)
    indicator.setAttribute('role', 'status')
    const action = button(words.refreshList, startRefresh, 'refreshAction')
    body.before(viewport)
    viewport.append(indicator, action, body)

    const threshold = 60
    const reduced = matchMedia('(prefers-reduced-motion: reduce)')
    let drag = null
    let phase = ''
    let resetTimer
    let running = false
    function present(next, distance, text) {
        if (next !== phase) {
            phase = next
            viewport.dataset.phase = next
            if (text) caption.textContent = text
        }
        viewport.style.setProperty('--pull', distance + 'px')
        viewport.style.setProperty('--reveal', Math.min(1, distance / 44))
        viewport.style.setProperty('--lift', Math.min(19, distance / 4) + 'deg')
    }
    function resetPull() {
        clearTimeout(resetTimer)
        if (gesture?.element === viewport) gesture = null
        drag = null
        phase = ''
        delete viewport.dataset.phase
        viewport.classList.remove('completed')
        viewport.removeAttribute('style')
        caption.textContent = ''
    }
    function close() {
        clearTimeout(resetTimer)
        if (!phase || reduced.matches) return resetPull()
        present('closing', 0)
        resetTimer = setTimeout(resetPull, 300)
    }
    async function startRefresh() {
        if (running || (phase && phase !== 'ready') || activePage() !== page || backgrounded || modals.childElementCount) return
        clearTimeout(resetTimer)
        const work = page.workSignal
        running = true
        present('loading', threshold, words.refreshing)
        try {
            await refresh()
            if (work.aborted || signal.aborted || phase !== 'loading') return
            viewport.classList.add('completed')
            present('done', threshold, words.refreshed)
            resetTimer = setTimeout(close, 480)
        } catch (error) {
            if (work.aborted || signal.aborted) return
            close()
            notify(errorText(error))
        } finally {
            running = false
        }
    }
    function finish(released) {
        const shouldRefresh = released && phase === 'ready'
        if (gesture?.element === viewport) gesture = null
        drag = null
        if (shouldRefresh) startRefresh()
        else close()
    }

    body.addEventListener('touchstart', event => {
        if (event.touches.length !== 1) {
            if (drag) finish(false)
            return
        }
        if (phase || running || gesture || backgrounded || page !== activePage() || modals.childElementCount ||
            body.scrollTop > 0 || editableTarget(event.target) || page.element.inert) return
        const touch = event.touches[0]
        drag = {identifier:touch.identifier, clientX:touch.clientX, clientY:touch.clientY}
    }, {passive:true, signal})
    body.addEventListener('touchmove', event => {
        if (!drag) return
        const touch = event.touches[0]
        if (event.touches.length !== 1 || touch.identifier !== drag.identifier || backgrounded ||
            modals.childElementCount || page !== activePage() ||
            (gesture && gesture.element !== viewport) || body.scrollTop > 0) return finish(false)
        const dy = touch.clientY - drag.clientY
        if (!phase) {
            const dx = Math.abs(touch.clientX - drag.clientX)
            if (Math.max(dx, Math.abs(dy)) < 5) return
            if (!event.cancelable || dy <= dx * 1.25) {
                drag = null
                return
            }
            gesture = {element:viewport, cancel:() => finish(false)}
            suppressClick = true
            releasePress()
        }
        if (event.cancelable) event.preventDefault()
        // 越过阈值后阻力逐渐增加。松手前拉回阈值内可取消。
        const distance = 104 * (1 - Math.exp(-Math.max(0, dy) / 102))
        if (distance >= threshold) present('ready', distance, words.releaseRefresh)
        else present('pulling', distance, words.pullRefresh)
    }, {passive:false, signal})
    body.addEventListener('touchend', event => {
        if (drag) finish(!event.touches.length && event.changedTouches[0]?.identifier === drag.identifier)
    }, {passive:true, signal})
    body.addEventListener('touchcancel', () => { if (drag) finish(false) }, {passive:true, signal})
    // 刷新较慢时仍允许继续浏览。滚走、切页、切后台都不能留下空隙。
    body.addEventListener('scroll', () => {
        if (body.scrollTop > 0 && (phase === 'loading' || phase === 'done')) close()
    }, {passive:true, signal})
    page.onInterrupt = resetPull
    signal.addEventListener('abort', resetPull, {once:true})
}

function setBackground(hidden) {
    if (backgrounded === hidden) return
    backgrounded = hidden
    cancelTouches()
    if (hidden) {
        activePage()?.interrupt()
        for (const overlay of Array.from(modals.children)) overlay.interrupt?.()
        events.dispatchEvent(new Event('background'))
    } else {
        events.dispatchEvent(new Event('active'))
    }
}
window.addEventListener('blur', cancelTouches)
window.addEventListener('pagehide', () => setBackground(true))
window.addEventListener('pageshow', () => setBackground(document.hidden))
document.addEventListener('visibilitychange', () => setBackground(document.hidden))

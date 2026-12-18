'use strict'

async function start() {
    const startup = page('', true)
    startup.body.append(box('spinner'))
    try {
        const info = await api('ready')
        if (info.version !== 1) throw Error(words.updateApp)
        session.filter = info.filter
        session.appleEnabled = info.appleEnabled === true
        session.buying = info.purchasing
        registration = await readRegistration()
        if (!info.authenticated) {
            if (registration?.registrationToken && registration.expiresAt > Date.now()) {
                reset(false)
                return basics()
            }
            signOut()
            if (registration) notify(words.resumeRegistration)
            return
        }
        startup.body.append(node('p','center muted',words.loadingProfile))
        const user = await api('me', {}, startup)
        if (user.profileCompleted && registration) {
            registration = null
            await saveRegistration()
        }
        enter(user, info.selectedTab)
    } catch (error) {
        if (startup.signal.aborted) return
        startup.body.replaceChildren(empty(words.profileFailed, errorText(error), () => { reset(false); start() }))
    }
}

function fitKeyboard() {
    const viewport = window.visualViewport
    app.style.height = viewport.height + 'px'
    app.style.top = viewport.offsetTop + 'px'
    app.classList.toggle('keyboard', innerHeight - viewport.height > 100)
    const field = document.activeElement
    if (!editableTarget(field)) return
    // 只滚动输入框所在的内容区，不让 WebKit 连带移动顶栏或背后的页面。
    const scroller = field.closest('.wholeScroll') || field.closest('.sheetBody, .scroll')
    if (!scroller) return
    const frame = scroller.getBoundingClientRect()
    const input = field.getBoundingClientRect()
    if (input.height > frame.height) return
    if (input.bottom > frame.bottom) scroller.scrollTop += input.bottom - frame.bottom + 8
    else if (input.top < frame.top) scroller.scrollTop += input.top - frame.top - 8
}
window.visualViewport.addEventListener('resize', fitKeyboard)
window.visualViewport.addEventListener('scroll', fitKeyboard)
fitKeyboard()
window.moKiLoaded = [welcome, discover, friends, conversations, profile, createDinner, planDetails, calendar,
    api, chatAction, walletAction, imagePath]
    .every(entry => typeof entry === 'function') && !!communityGuidelines.sections.length

async function firstFrame() {
    if (!window.moKiLoaded) return false
    let timer
    try {
        // 首屏已就绪时立即交接。网络较慢时先显示现有加载提示，资料请求继续进行。
        const progress = new Promise(resolve => { timer = setTimeout(resolve, 1200) })
        await Promise.race([start(), progress])
    } catch {
        return false
    } finally {
        clearTimeout(timer)
    }
    // 首次回调发生在绘制之前，再等一帧让 WebKit 提交首屏画面。
    await new Promise(resolve => requestAnimationFrame(() => requestAnimationFrame(resolve)))
    return activePage()?.element.isConnected === true
}

window.moKiFirstFrame = firstFrame()

// 与原生启动图的交接时机一致，等待页面资源和首帧就绪，不让动效延长启动时间。
const welcomeAssetsReady = new Promise(resolve => {
    if (document.readyState === 'complete') resolve()
    else window.addEventListener('load', resolve, {once:true})
})
Promise.all([welcomeAssetsReady, window.moKiFirstFrame]).then(() => {
    document.documentElement.classList.add('firstFrameReady')
})

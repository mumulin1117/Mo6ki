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
start()

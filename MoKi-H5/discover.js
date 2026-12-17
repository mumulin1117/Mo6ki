'use strict'

function defaultFilter(cityCode) {
    return { cityCode, areaNames: [], datePreset: 'any', timePreset: 'any', usesCustomPriceRange: false,
        customPriceMinimum: 20, customPriceMaximum: 60, interestCodes: [], dietaryCodes: [], socialCodes: [] }
}
function filterCount(f) {
    const selected = [
        f.datePreset !== 'any', f.timePreset !== 'any', f.areaNames?.length,
        f.mealPriceCode || f.usesCustomPriceRange, f.interestCodes.length,
        f.dietaryCodes.length, f.socialCodes.length
    ]
    return selected.filter(Boolean).length
}
function price(plan) {
    if (plan.priceMin == null || plan.priceMax == null || !plan.currencyCode) return ''
    const sign = { USD: '$', EUR: '€', GBP: '£', CNY: '¥' }[plan.currencyCode] || plan.currencyCode + ' '
    const amount = new Intl.NumberFormat(appLocale, {maximumFractionDigits:2}).format
    return `${sign}${amount(plan.priceMin)}–${amount(plan.priceMax)}`
}
// 使用城市编码匹配时区，区域名称会随语言变化。未知城市沿用手机时区。
function dinnerZone(location) {
    const code = location?.cityCode?.toUpperCase()
    switch (code) {
        case 'MAD': case 'BCN': case 'VLC': case 'SVQ':
        case 'AGP': case 'BIO': case 'ZAZ': case 'GRX':
            return 'Europe/Madrid'
        case 'MEX': case 'GDL': case 'PBC': case 'OAX':
            return 'America/Mexico_City'
        case 'MTY': return 'America/Monterrey'
        case 'TIJ': return 'America/Tijuana'
        case 'CUN': return 'America/Cancun'
        case 'MID': return 'America/Merida'
        case 'NY': case 'NYC': return 'America/New_York'
        case 'LDN': case 'LON': return 'Europe/London'
        case 'LA': case 'LAX': return 'America/Los_Angeles'
    }
    // 手动填写的城市没有固定编码，只匹配明确的城市名称。
    switch (location?.city?.trim().toLowerCase()) {
        case 'new york': case 'nueva york': case '纽约': return 'America/New_York'
        case 'london': case 'londres': case '伦敦': return 'Europe/London'
        case 'los angeles': case 'los ángeles': case '洛杉矶': return 'America/Los_Angeles'
    }
}

// 日期和时间选择器读写当地钟面值，倒计时和请求仍使用真实时间戳。
function dinnerLocalDate(value, zone) {
    const date = new Date(value)
    if (!zone) return date
    const format = new Intl.DateTimeFormat('en-GB', {
        timeZone:zone, year:'numeric', month:'numeric', day:'numeric',
        hour:'2-digit', minute:'2-digit', second:'2-digit', hourCycle:'h23'
    })
    const parts = {}
    for (const part of format.formatToParts(date)) {
        if (part.type !== 'literal') parts[part.type] = Number(part.value)
    }
    return new Date(parts.year, parts.month - 1, parts.day, parts.hour, parts.minute, parts.second, date.getMilliseconds())
}

function dinnerTimestamp(date, zone) {
    const target = date.getTime()
    if (!zone) return target
    let timestamp = target
    // 夏令时切换前后的偏移可能不同。若当地跳过了该时刻，提示用户重新选择。
    for (let i = 0; i < 4; i++) {
        const delta = target - dinnerLocalDate(timestamp, zone).getTime()
        if (!delta) return timestamp
        timestamp += delta
    }
    throw new Error(words.invalidLocalTime)
}
function dinnerTime(value, timeZone) {
    return formatDate(value, { hour: 'numeric', minute: '2-digit', timeZone })
}
function dinnerDate(value, includeYear = false, timeZone) {
    const date = new Date(value)
    if (Number.isNaN(date.getTime())) return ''
    const options = {weekday:'short', month:'short', day:'numeric', timeZone}
    if (includeYear) options.year = 'numeric'
    return formatDate(date, options)
}
function dinnerSchedule(plan, includeYear = false) {
    const zone = dinnerZone(plan)
    return dinnerDate(plan.startsAt, includeYear, zone) + ' · ' + dinnerTime(plan.startsAt, zone)
}
function discover() {
    const p = page('')
    p.bar.classList.add('discoverBar')
    p.left.append(label('Mo6ki', 'brand'))
    p.body.classList.add('discover')
    const myPlans = button(words.myDinners, myDinners, 'row myPlans', 'dinner-my-calendar')
    const invitations = label('', 'badge')
    invitations.hidden = true
    myPlans.append(invitations)
    const header = box('spread discoverHeader', myPlans)
    const area = box('deckArea')
    p.body.append(header, area)
    let locations = []
    let revision = 0
    let currentFetch
    let filterKey
    let snapshot
    let refreshAt = 0
    let participantIDs = new Set()
    const changedCovers = new Set()
    function cityPicker() {
        const s = dinnerSheet(words.yourCity)
        s.panel.classList.add('citySheet')
        for (const item of locations) {
            const active = item.cityCode === session.filter.cityCode
            const pick = button(item.city, () => {
                s.close()
                if (!active) refresh({ ...session.filter, cityCode: item.cityCode, areaNames: [] })
            }, 'field row' + (active ? ' selected' : ''), active ? 'dinner-city-selected' : 'dinner-city')
            pick.setAttribute('aria-pressed', String(active))
            pick.append(box('cityCheck', active ? icon('dinner-tick') : null))
            s.body.append(pick)
        }
        if (locations.length > 3) s.footer.append(hint(words.locationHelp))
    }
    function replaceDeck(content) {
        area.querySelector('.cards')?.release()
        p.footer.replaceChildren()
        area.replaceChildren(content)
        snapshot = undefined
        participantIDs.clear()
    }
    function showEmptyState(hasFilters) {
        const state = hasFilters
            ? empty(words.noMatches, words.removeFilter)
            : empty(words.nextEvening, words.exploreTable)
        state.prepend(emptyArt(hasFilters ? 'searching' : 'dinner'))
        replaceDeck(state)
    }
    async function refresh(filter) {
        const turn = ++revision
        currentFetch?.abort()
        const request = currentFetch = new AbortController()
        if (!area.childElementCount) area.append(box('spinner'))
        try {
            if (!locations.length) locations = await api('locations', {}, request)
            if (p.signal.aborted || turn !== revision) return
            const city = locations.find(c => c.cityCode === filter?.cityCode) || locations[0]
            if (!city) return showEmptyState(false)
            if (filter?.cityCode !== city.cityCode) filter = defaultFilter(city.cityCode)
            if (filter.areaNames?.length && city.areas) {
                const available = new Set(city.areas.map(area => area.code))
                filter.areaNames = filter.areaNames.filter(name => available.has(name))
            }
            filter.timeZone = dinnerZone(city)
            session.filter = filter
            const count = filterCount(filter)
            const key = JSON.stringify(filter)
            if (filterKey !== key) {
                if (filterKey) replaceDeck(box('spinner'))
                filterKey = key
                const cityButton = button(city.city, cityPicker, 'location', 'dinner-city-pin')
                cityButton.append(icon('dinner-down'))
                p.right.replaceChildren(cityButton)
                const filterButton = iconButton('dinner-filters', words.filterDinners, () => filters(city, refresh), 'iconButton filterButton')
                filterButton.setAttribute('aria-pressed', String(count > 0))
                if (count) filterButton.append(label(count, 'badge'))
                header.replaceChildren(myPlans, filterButton)
            }
            const list = await api('plans', filter, request)
            if (p.signal.aborted || turn !== revision) return
            // 兼容尚未更新的服务端，不能用空座数或单个有头像的成员代表整桌。
            const candidates = list.filter(plan => {
                if (!plan.hasUploadedCover && !plan.coverImageUrl?.trim()) return false
                if (!plan.activeUserCount || plan.users?.length !== plan.activeUserCount) return false
                return plan.users.every(person => (person?.avatarUrl || person?.avatarURL)?.trim())
            })
            refreshAt = Date.now() + listFreshnessMs
            for (const plan of candidates) {
                const start = Date.parse(plan.startsAt)
                if (start < refreshAt) refreshAt = start
            }
            const updated = JSON.stringify(candidates)
            const coverChanged = candidates.some(plan => plan.hasUploadedCover && changedCovers.has(plan.id))
            if (snapshot === updated && !coverChanged) {
                changedCovers.clear()
                return
            }
            if (!candidates.length) {
                showEmptyState(count > 0)
            } else {
                // 同一筛选条件下仍从正在看的饭局开始，下一张沿用原有顺序。
                const current = area.querySelector('.dinnerCard:not(.under)')
                let index = candidates.findIndex(plan => plan.id === current?.dataset.plan)
                if (index < 0) {
                    const next = area.querySelector('.dinnerCard.under')
                    index = candidates.findIndex(plan => plan.id === next?.dataset.plan)
                }
                if (index > 0) candidates.push(...candidates.splice(0, index))
                const shown = await deck(area, candidates, p, request, changedCovers)
                if (request.signal.aborted || turn !== revision) return
                if (!shown) {
                    replaceDeck(empty(words.dinnersFailed, words.imageFailed, () => refresh(filter)))
                    return
                }
            }
            snapshot = updated
            participantIDs = new Set(candidates.flatMap(plan => plan.users.map(person => person.businessId)))
            changedCovers.clear()
        } catch (error) {
            if (turn !== revision || p.signal.aborted) return
            refreshAt = 0
            if (snapshot && [words.offline, words.localOffline, words.timeout].includes(error.message)) return
            replaceDeck(empty(words.dinnersFailed, errorText(error), () => refresh(filter)))
        } finally {
            if (turn === revision) currentFetch = null
        }
    }
    // 角标独立更新，邀请接口暂时不可用时仍可浏览发现页。
    let badgeRevision = 0
    let badgeRefreshAt = 0
    async function updateInvitations() {
        if (session.user?.dinnerNotifications === false) {
            invitations.hidden = true
            return
        }
        if (activePage() !== p || backgrounded || Date.now() < badgeRefreshAt) return
        const turn = ++badgeRevision
        badgeRefreshAt = Infinity
        try {
            const dinners = await api('myPlans', {}, p)
            if (turn !== badgeRevision || p.signal.aborted) return
            badgeRefreshAt = Date.now() + listFreshnessMs
            const count = dinners.filter(item => item.category === 'invitations' && !item.viewerIsHost && item.viewerMembershipStatus === 'pending').length
            invitations.textContent = count.toLocaleString(appLocale)
            invitations.hidden = count === 0
        } catch {
            if (turn === badgeRevision) badgeRefreshAt = 0
        }
    }
    p.signal.addEventListener('abort', () => {
        currentFetch?.abort()
        area.querySelector('.cards')?.release?.()
    })
    function badgeChanged() {
        badgeRevision++
        badgeRefreshAt = 0
        updateInvitations()
    }
    function invalidateDeck() {
        refreshAt = 0
        revision++
        currentFetch?.abort()
        currentFetch = null
        if (activePage() === p && !backgrounded) refresh(session.filter)
    }
    function plansChanged(event) {
        const change = event.detail
        if (change?.action === 'edited' && change.coverChanged !== false) changedCovers.add(change.planId)
        badgeChanged()
        invalidateDeck()
    }
    p.listen('plansChanged', plansChanged)
    p.listen('remotePlanChange', plansChanged)
    p.listen('friendsChanged', invalidateDeck)
    p.listen('profileChanged', event => {
        if (participantIDs.has(event.detail)) invalidateDeck()
    })
    p.listen('preferencesChanged', badgeChanged)
    p.resume = () => {
        updateInvitations()
        if (!currentFetch && Date.now() >= refreshAt) refresh(session.filter)
    }
    p.listen('active', p.resume)
    p.listen('chatConnected', event => {
        if (!event.detail?.reconnected) return
        if (badgeRefreshAt !== Infinity) badgeChanged()
        if (event.detail.resumed) return
        // 断线期间可能漏掉编辑通知。只标记已加载的两张卡，其余封面会在轮到时读取。
        for (const card of area.querySelectorAll('.dinnerCard')) {
            if (card.hasUploadedCover) changedCovers.add(card.dataset.plan)
        }
        invalidateDeck()
    })
    p.resume()
}
function filters(city, apply) {
    const s = dinnerSheet(words.findEvening)
    s.panel.classList.add('dinnerFilters')
    let draft = structuredClone(session.filter)
    load(s, async () => {
        const [options, interests] = await Promise.all([api('catalog', {}, s), api('interests', {}, s)])
        function draw() {
            const today = dinnerLocalDate(Date.now(), dinnerZone(city))
            const date = calendar(draft.customDate, value => draft.customDate = value, today)
            expand(date, draft.datePreset === 'custom', false)
            const dates = tags(choices([['any',words.anyDate], ['today',words.today], ['thisWeekend',words.weekend], ['custom',words.selectDate]]), draft.datePreset, key => {
                draft.datePreset = key
                if (key === 'custom') draft.customDate ??= today.getTime()
                expand(date, key === 'custom')
            })
            const times = tags(choices([['any',words.anyTime], ['earlyEvening',words.early], ['primeEvening',words.evening], ['late',words.late]]),
                draft.timePreset, key => draft.timePreset = key)
            const areas = tags(city.areas || [], draft.areaNames || [], values => draft.areaNames = values,
                {multiple:true, any:words.anyArea})
            const range = priceRange(draft.customPriceMinimum, draft.customPriceMaximum, (low, high) => {
                draft.customPriceMinimum = low
                draft.customPriceMaximum = high
            })
            expand(range, draft.usesCustomPriceRange, false)
            // 旧版本保存过固定预算档位时保留当前选择，用户切换后使用新版自定义区间。
            const budgets = [{code:'any', name:words.anyBudget}, {code:'custom', name:words.priceRange}]
            const previous = options.mealPricePreferences?.find(item => item.code === draft.mealPriceCode)
            if (previous) budgets.push(previous)
            else draft.mealPriceCode = null
            const prices = tags(budgets,
                draft.usesCustomPriceRange ? 'custom' : draft.mealPriceCode || 'any', key => {
                    draft.mealPriceCode = ['any','custom'].includes(key) ? null : key
                    draft.usesCustomPriceRange = key === 'custom'
                    expand(range, draft.usesCustomPriceRange)
                })
            function several(key, list, any) {
                return tags(list, draft[key], values => draft[key] = values, { multiple: true, any })
            }
            s.body.replaceChildren(section(words.date, box('stack', dates, date)), section(words.startTime, times),
                section(words.diningArea, areas),
                section(words.budgetPerPerson, box('stack', prices, range)),
                section(words.dietaryOptions, several('dietaryCodes', options.dietaryPreferences.filter(o => o.code !== 'no_preference'), words.anyDiet)),
                section(words.topics, several('interestCodes', interests, words.anyInterest)),
                section(words.vibe, several('socialCodes', options.socialPreferences, words.anyVibe)))
            s.footer.replaceChildren(nextButton(words.applyFilters, () => { s.close(); apply(draft) }),
                button(words.resetFilters, () => { draft = defaultFilter(draft.cityCode); draw() }, 'plain'))
        }
        return draw
    })
}

// 发现列表没有 isViewer，详情页有。两处都用公开编号识别本人，空座和不可见资料保持静态。
function dinnerProfileLink(person, className) {
    const id = person?.businessId
    if (!id || person.isViewer || id === session.user?.businessId || person.relationship === 'unavailable') {
        return box(className)
    }
    return button('', () => personProfile(id), className)
}

// 按卡片可用宽高和实际席位数求解圆环，屏幕变化后重新布局。
function seatRing(plan, portraits = []) {
    const ring = box('ring')
    const count = Math.max(2, Math.min(plan.capacity, 10))
    const unit = words.joined
    const center = box('ringCenter', label(`${plan.activeUserCount}/${plan.capacity} ${unit}`),
        label(words.seatsAvailable(plan.remainingCapacity), 'small accent'))
    ring.append(center)
    for (let i = 0; i < count; i++) {
        const user = plan.users[i]
        const slot = dinnerProfileLink(user, 'seat')
        if (user) {
            const ownSeat = user.isViewer || user.businessId === session.user?.businessId
            const name = ownSeat ? words.you : user.name?.split(' ')[0] || words.guest
            slot.append(avatar(user, 68, portraits[i]), label(name, 'nameTag'))
            if (slot.matches('button')) slot.setAttribute('aria-label', words.viewPerson(user.name || words.guest))
        } else slot.append(box('openSeat', icon('dinner-seat-plus')))
        ring.append(slot)
    }
    const step = 2 * Math.PI / count
    const start = count === 2 ? Math.PI : -Math.PI / 2 - (count % 2 === 0 ? step / 2 : 0)
    const observer = new ResizeObserver(() => {
        if (!ring.isConnected) { observer.disconnect(); return }
        const width = ring.clientWidth
        const height = ring.clientHeight
        if (!width || !height) return
        // 六人桌的上下两排向外展开，长桌名与头像留出间距。
        const angles = count === 6 ? [-125, -55, 0, 55, 125, 180].map(deg => deg * Math.PI / 180)
            : Array.from({length:count}, (_, index) => start + index * step)
        const scale = Math.min(1, width / 300, height / 232, 7 / count)
        // 视觉大小随座位数缩放，实际点击区域最小保留 44pt。
        ring.style.setProperty('--seat-hit-size', Math.max(74, 44 / scale) + 'px')
        const rx = Math.max(0, width / 2 - scale * 37)
        const ry = Math.max(0, (height - scale * 80) / 2)
        const centerScale = Math.min(1, scale + .05, (width - 145 * scale) / center.offsetWidth, height / 182)
        center.style.transform = 'translate(-50%, -50%) scale(' + centerScale + ')'
        for (const [index, angle] of angles.entries()) {
            const x = Math.cos(angle) * rx
            const y = Math.sin(angle) * ry
            ring.children[index + 1].style.transform = `translate(-50%, -50%) translate(${x}px, ${y}px) scale(${scale})`
        }
    })
    observer.observe(ring)
    ring.release = () => observer.disconnect()
    return ring
}
function dinnerCover(plan, owner, previous, edited = false) {
    // 旧外链与新上传的受保护封面共用同一套卡片。无封面时保留设计稿的通用场景图。
    if (previous && previous.dataset.plan === plan.id && plan.hasUploadedCover) {
        if (edited) owner.coverObserver.observe(previous)
        return previous
    }
    if (previous && !previous.dataset.plan && !plan.hasUploadedCover) {
        const photo = previous.firstElementChild
        if (!plan.coverImageUrl) photo?.remove()
        else if (photo) updateRemoteImage(photo, plan.coverImageUrl)
        else previous.append(remote(plan.coverImageUrl, 'portrait'))
        return previous
    }
    if (previous) owner.coverObserver?.unobserve(previous)
    const kind = Array.from(String(plan.id)).reduce((sum, char) => sum + char.charCodeAt(0), 0) % 3
    const cover = box('dinnerCover cover' + kind)
    if (!plan.hasUploadedCover) {
        if (plan.coverImageUrl) cover.append(remote(plan.coverImageUrl, 'portrait'))
        return cover
    }
    if (!owner.coverObserver) {
        owner.coverObserver = new IntersectionObserver(entries => {
            for (const entry of entries) {
                if (!entry.isIntersecting || !entry.target.isConnected) continue
                owner.coverObserver.unobserve(entry.target)
                showUploadedCover(entry.target, owner)
            }
        }, {rootMargin:'200px'})
        // 列表没有上传封面的版本号。实际重连后，等封面进入可视区再补取。
        owner.listen('chatConnected', event => {
            if (!event.detail?.reconnected || event.detail.resumed) return
            for (const item of owner.body.querySelectorAll('.dinnerCover[data-plan]')) {
                owner.coverObserver.observe(item)
            }
        })
        owner.signal.addEventListener('abort', () => owner.coverObserver.disconnect())
    }
    cover.dataset.plan = plan.id
    owner.coverObserver.observe(cover)
    return cover
}
async function showUploadedCover(cover, owner) {
    const revision = cover.revision = (cover.revision || 0) + 1
    let url
    try {
        const bytes = await api('planCover', {id:cover.dataset.plan}, owner)
        if (!cover.isConnected || owner.signal.aborted || revision !== cover.revision) return
        const photo = node('img', 'portrait')
        photo.alt = ''
        url = URL.createObjectURL(bytes)
        photo.src = url
        await photo.decode()
        if (cover.isConnected && !owner.signal.aborted && revision === cover.revision) cover.replaceChildren(photo)
    } catch (error) {
        // 临时断网保留上次已显示的图片，失去访问权限时才清除。
        const unavailable = error.message === words.noAccess || error.message === words.contentUnavailable
        if (unavailable && revision === cover.revision) cover.replaceChildren()
    } finally {
        if (url) URL.revokeObjectURL(url)
    }
}

// 发现卡片用实际能解码的图片。外链失效只在本轮请求中跳过，刷新后可重试。
async function cardPhotos(plan, signal, failedUrls) {
    const urls = plan.users.map(person => person.avatarUrl || person.avatarURL)
    if (!plan.hasUploadedCover) urls.push(plan.coverImageUrl)
    if (signal.aborted || urls.some(url => failedUrls.has(url))) return null

    const request = new AbortController()
    const images = urls.map(url => remote(url, 'portrait', '', 'eager'))
    let objectUrl
    function cancel() {
        request.abort()
        for (const image of images) image.removeAttribute('src')
    }
    signal.addEventListener('abort', cancel, {once:true})
    const timeout = setTimeout(() => {
        for (const [index, url] of urls.entries()) {
            if (!images[index].complete) failedUrls.add(url)
        }
        cancel()
    }, 8000)
    try {
        if (plan.hasUploadedCover) {
            const bytes = await api('planCover', {id:plan.id}, request)
            if (request.signal.aborted) return null
            const cover = node('img', 'portrait')
            cover.alt = ''
            objectUrl = URL.createObjectURL(bytes)
            cover.src = objectUrl
            images.push(cover)
        }
        await Promise.all(images.map(async (image, index) => {
            try {
                await image.decode()
                if (!image.naturalWidth || image.hidden) throw Error(words.imageFailed)
            } catch (error) {
                if (urls[index] && !request.signal.aborted) failedUrls.add(urls[index])
                throw error
            }
        }))
        if (request.signal.aborted) return null
        // 直接把解码完成的节点放进卡片，避免重新请求封面或再次显示首字母。
        const cover = images.pop()
        return {cover, portraits:images}
    } catch {
        cancel()
        return null
    } finally {
        clearTimeout(timeout)
        signal.removeEventListener('abort', cancel)
        request.abort()
        if (objectUrl) URL.revokeObjectURL(objectUrl)
    }
}

function dinnerCard(plan, photos) {
    const timeZone = dinnerZone(plan)
    const date = formatDate(plan.startsAt, {day:'numeric', month:'short', timeZone})
    const weekday = formatDate(plan.startsAt, {weekday:'long', timeZone})
    const location = [plan.city, words.tableFor + plan.capacity].filter(Boolean).join(' · ')
    const cost = price(plan)
    const info = box('cardBottom stack', box('row',
        box('row grow', icon('dinner-card-calendar'), box('stack tight', label(weekday, 'small muted'), node('strong','',date))),
        box('row grow', icon('dinner-card-clock'), box('stack tight', label(words.startsAt,'small muted'), node('strong','',dinnerTime(plan.startsAt, timeZone))))))
    if (cost) info.append(box('spread', label(words.mealEstimate,'small'), box('row cost', node('strong','',cost), label(words.perPerson, 'small'))))
    // 整卡按钮和各头像是独立入口，避免嵌套按钮让一次点击发生两次跳转。
    const details = button('', () => planDetails(plan.id), 'cardDetails')
    details.setAttribute('aria-label', words.viewDinner)
    return box('dinnerCard', box('dinnerCover', photos.cover), box('shade'), details,
        box('stack tight', heading(plan.areaName || plan.title || plan.venueName), box('row small', icon('dinner-card-pin'), label(location))),
        seatRing(plan, photos.portraits), info)
}
async function deck(area, list, owner, request, changedCovers) {
    const signal = request.signal
    const cards = box('cards')
    const dismiss = button(words.nextCard, () => advance(-1, true), 'discard')
    dismiss.setAttribute('aria-label', words.nextDinner)
    dismiss.disabled = true
    const join = nextButton(words.viewDinner, () => { if (!moving) planDetails(front.dataset.plan) })
    let moving = false
    let drag = null
    const reducedMotion = matchMedia('(prefers-reduced-motion: reduce)').matches
    const failedUrls = new Set()
    let queue = list.map(plan => ({plan}))
    let front
    let back

    function recycle(plan) {
        // 本机旧演示数据反复使用同一张外链封面，保留首个图片齐全的饭局。
        if (developmentKey && !plan.hasUploadedCover) {
            queue = queue.filter(other => other.plan.hasUploadedCover || other.plan.coverImageUrl !== plan.coverImageUrl)
        }
        queue.push({plan})
    }

    // 新列表可能只增删了别的饭局，当前卡片与预加载的下一张可以直接接着用。
    let previous = area.querySelector('.cards')
    function takeReadyCard() {
        const plan = queue[0]?.plan
        if (!previous || !plan || plan.id === front?.dataset.plan || changedCovers.has(plan.id)) return
        const card = Array.from(previous.children).find(item => item.dataset.plan === plan.id)
        if (!card || card.signature !== JSON.stringify(plan)) return
        queue.shift()
        recycle(plan)
        return card
    }

    async function nextCard() {
        while (queue.length && !signal.aborted) {
            if (queue[0].plan.id === front?.dataset.plan) return null
            // 按原顺序取卡，只提前准备下一张，避免一次下载整页大图。
            // 替换首页卡片时，等当前卡片就绪后先尝试接用原来的下一张。
            const preloadCount = previous && !front ? 1 : 2
            for (const item of queue.slice(0, preloadCount)) {
                if (item.plan.id === front?.dataset.plan) break
                item.photos ??= cardPhotos(item.plan, signal, failedUrls)
            }
            const item = queue.shift()
            const photos = await item.photos
            if (signal.aborted) return null
            if (!photos) continue
            const plan = item.plan
            recycle(plan)
            const card = dinnerCard(plan, photos)
            card.dataset.plan = plan.id
            card.hasUploadedCover = plan.hasUploadedCover
            card.signature = JSON.stringify(plan)
            return card
        }
        return null
    }

    async function prepareBack() {
        dismiss.disabled = true
        if (!back) back = await nextCard()
        if (!back || signal.aborted) return
        back.inert = true
        back.classList.add('under')
        cards.prepend(back)
        dismiss.disabled = false
    }

    front = takeReadyCard()
    if (!front) front = await nextCard()
    if (!front || signal.aborted) return false
    back = takeReadyCard()
    previous?.release(front, back)
    previous = null
    front.inert = false
    front.classList.remove('under')
    cards.append(front)
    area.replaceChildren(cards)
    owner.footer.replaceChildren(box('row cardActions', dismiss, join))
    function restore() {
        drag = null
        moving = false
        cards.inert = false
        for (const card of [front, back]) {
            if (!card) continue
            card.getAnimations().forEach(animation => animation.cancel())
            card.removeAttribute('style')
        }
    }
    owner.onInterrupt = restore
    cards.release = (...retained) => {
        request.abort()
        if (drag) cancelTouches()
        restore()
        for (const card of [front, back]) {
            if (card && !retained.includes(card)) card.querySelector('.ring').release()
        }
        owner.onInterrupt = null
    }
    prepareBack()
    async function advance(direction, byButton = false, dy = 0) {
        if (moving || drag || !back) return
        moving = true
        cards.inert = true
        const distance = app.clientWidth * (byButton ? 1.1 : 1.15)
        const end = { transform: `translate(${direction * distance}px, ${byButton ? -distance * .32 : dy * .2 - distance * .18}px) rotate(${direction * (byButton ? .32 : .34)}rad) scale(.86)`, opacity: 0 }
        const frames = byButton ? [{transform:'none'}, {transform:'translate(16px,-10px) rotate(.05rad) scale(1.02)', offset: .18}, end] : [end]
        const timing = { duration: reducedMotion ? 0 : (byButton ? 460 : 280), easing: 'ease-in', fill: 'forwards' }
        const out = front.animate(frames, timing)
        const revealed = back.animate([{transform:'none', opacity:1}], timing)
        try {
            await out.finished
        } catch {
            // 切换页面或进入后台已经把两张卡片恢复原位。
            return
        }
        if (!cards.isConnected || owner.signal.aborted) return
        front.querySelector('.ring').release()
        front.remove()
        front = back
        back = null
        revealed.cancel()
        front.classList.remove('under')
        front.inert = false
        front.removeAttribute('style')
        moving = false
        cards.inert = false
        prepareBack()
    }
    cards.onpointerdown = start => {
        if (!back || moving || drag || !start.isPrimary || suppressClick) return
        drag = {last:start.clientX, time:start.timeStamp, velocity:0, horizontal:false}
        // 在起手按钮上捕获指针，轻点仍由该按钮响应，横滑后沿用换卡和取消逻辑。
        const target = start.target.closest('button') || cards
        trackPointer(target, start, event => {
            const dx = event.clientX - start.clientX
            const dy = event.clientY - start.clientY
            if (!drag.horizontal && Math.abs(dx) <= Math.max(8, Math.abs(dy))) return
            drag.horizontal = true
            const elapsed = event.timeStamp - drag.time
            if (elapsed > 0) drag.velocity = 1000 * (event.clientX - drag.last) / elapsed
            drag.time = event.timeStamp
            drag.last = event.clientX
            const progress = Math.min(1, Math.abs(dx) / (cards.clientWidth * .5))
            front.style.opacity = 1 - progress * .18
            front.style.transform = `translate(${dx}px,${dy * .32}px) rotate(${dx / cards.clientWidth * .22}rad)`
            back.style.transform = `translateY(${10 * (1-progress)}px) scale(${.96 + .04 * progress})`
            back.style.opacity = .88 + .12 * progress
        }, up => {
            const motion = drag
            drag = null
            if (!motion?.horizontal) return
            suppressClick = true
            if (up) {
                const dx = up.clientX - start.clientX
                const speed = up.timeStamp - motion.time > 85 ? 0 : motion.velocity
                if (Math.abs(dx) >= cards.clientWidth * .28 || Math.abs(speed) >= 700) {
                    advance(Math.sign(Math.abs(speed) >= 120 ? speed : dx), false, up.clientY - start.clientY)
                    return
                }
            }
            moving = true
            cards.inert = true
            const timing = {duration:reducedMotion ? 0 : 260, easing:'ease-out'}
            back.animate([{transform:'translateY(10px) scale(.96)', opacity:.88}], timing)
            front.animate([{transform:'none', opacity:1}], timing).onfinish = restore
        })
    }
    return true
}

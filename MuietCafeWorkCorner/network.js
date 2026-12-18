'use strict'

const apiBase = location.origin + '/api/v1/'
let accessToken = ''
let avatarDraft = null
let userStorage = ''
let sessionRequests = new AbortController()

// 请求只发给固定服务端。登录失效、页面退出和超时会分别终止对应范围的请求。
async function http(path, method = 'GET', data, owner, authenticated = true) {
    const token = authenticated ? accessToken : ''
    if (authenticated && !token) throw Error(words.invalidSession)
    const jpeg = method === 'GET' && (path.startsWith('chats/images/') || path.startsWith('plans/') && path.endsWith('/cover'))
    const headers = { Accept: jpeg ? 'image/jpeg' : 'application/json', 'Accept-Language': appLanguage }
    if (['me','auth/sessions/current','interests','profile-preferences','me/profile/preferences'].includes(path)) {
        headers['Content-Type'] = 'application/json'
    }
    if (token) headers.Authorization = 'Bearer ' + token
    const controller = new AbortController()
    // 页面切换时终止上传和当前会话的请求。会话恢复与 StoreKit 验单有独立生命周期。
    const transient = path === 'chats' || path.startsWith('chats/') || path === 'friends/requests' ||
        data instanceof FormData ||
        (path.startsWith('plans') && method !== 'GET') || (path === 'me/profile' && method === 'PATCH')
    const signals = [sessionRequests.signal, owner?.signal, transient && owner?.workSignal].filter(Boolean)
    if (signals.some(signal => signal.aborted)) throw Error('cancelled')
    const abort = () => controller.abort()
    for (const signal of signals) signal.addEventListener('abort', abort, { once: true })
    const timer = setTimeout(abort, path.startsWith('auth/') ? 35000 : 65000)
    const options = {
        method, headers, signal: controller.signal, cache: 'no-store',
        redirect: 'error', credentials: 'omit', referrerPolicy: 'no-referrer'
    }
    try {
        if (data instanceof FormData) options.body = data
        else if (data !== undefined) {
            headers['Content-Type'] = 'application/json'
            options.body = JSON.stringify(data)
        }
        let response
        try {
            response = await fetch(apiBase + path, options)
        } catch (error) {
            if (controller.signal.aborted) throw error
            throw Error(words.offline)
        }
        if (response.status === 401 && token && token === accessToken) {
            await endSession()
            throw Error('cancelled')
        }
        // 旧版服务没有双向申请列表，仍可正常读取既有的私聊。
        if (path === 'friends/requests' && [404, 405].includes(response.status)) return []
        if (response.ok && jpeg) {
            if (response.headers.get('Content-Type') !== 'image/jpeg') throw Error(words.imageFailed)
            return await response.blob()
        }
        const text = await response.text()
        if (controller.signal.aborted) throw Error('cancelled')
        let result
        if (text) {
            try { result = JSON.parse(text) }
            catch { throw Error(words.invalidResponse) }
        }
        if (!response.ok) {
            const detail = result?.detail
            if (path.startsWith('auth/') || (path === 'me/profile' && method === 'PUT')) {
                throw authenticationError(detail, response.status, path)
            }
            const code = typeof detail === 'string' ? detail : detail?.code || detail?.message
            if (path.startsWith('chats/images/') && [403, 404].includes(response.status)) {
                const denied = Error(words.imageFailed)
                denied.photoUnavailable = true
                throw denied
            }
            if (code === 'CONVERSATION_NOT_FOUND' && path.startsWith('chats/')) {
                const unavailableConversationId = path.split('/')[1]
                events.dispatchEvent(new CustomEvent('friendsChanged', {detail:{unavailableConversationId}}))
                throw Error('cancelled')
            }
            const message = serviceErrors.get(code)
            if (message) throw Error(message)
            if (response.status === 413) throw Error(words.photoTooBig)
            if (response.status === 422) throw Error(words.checkData)
            if (response.status === 403) throw Error(words.noAccess)
            if (response.status === 404) throw Error(words.contentUnavailable)
            if (response.status === 429) throw Error(words.slowDown)
            throw Error(words.retryRequest)
        }
        return result ?? true
    } catch (error) {
        if (signals.some(signal => signal.aborted)) throw Error('cancelled')
        if (controller.signal.aborted) throw Error(words.timeout)
        if (error instanceof TypeError) throw Error(words.invalidResponse)
        throw error
    } finally {
        clearTimeout(timer)
        for (const signal of signals) signal.removeEventListener('abort', abort)
    }
}

function localRecords(key) {
    return JSON.parse(localStorage.getItem(userStorage + key) || '[]')
}

async function restoreAccount(user) {
    userStorage = 'moki.' + user.businessId + '.'
    if (localStorage.getItem(userStorage + 'imported')) return
    try {
        await importLegacyData(userStorage)
    } catch (error) {
        if (error.message === 'cancelled') throw error
        // 旧缓存异常不能锁住登录入口。保留原始数据供下次启动重试。
        notify(words.restoreFailed)
    }
}

async function importLegacyData(prefix) {
    const previous = await nativeCall('legacyData')
    if (prefix !== userStorage) throw Error('cancelled')
    // 旧版日期以 2001 年为起点，H5 使用 Unix 毫秒。
    if (previous.notes && !localStorage.getItem(prefix + 'notes')) {
        const notes = JSON.parse(previous.notes)
        for (const note of notes) note.createdAt = (note.createdAt + 978307200) * 1000
        localStorage.setItem(prefix + 'notes', JSON.stringify(notes))
    }
    if (previous.blocked && !localStorage.getItem(prefix + 'blocked')) {
        localStorage.setItem(prefix + 'blocked', previous.blocked)
    }
    if (previous.chat && !localStorage.getItem(prefix + 'chat')) {
        localStorage.setItem(prefix + 'chat', JSON.stringify(previous.chat))
    }
    await nativeCall('finishImport')
    localStorage.setItem(prefix + 'imported', '1')
}

async function endSession(deleted = false) {
    if (!accessToken) return
    accessToken = ''
    avatarDraft = null
    availableProducts.clear()
    stopChat()
    sessionRequests.abort()
    sessionRequests = new AbortController()
    if (userStorage) localStorage.removeItem(userStorage + 'chat')
    if (deleted && userStorage) {
        for (const key of ['notes', 'blocked', 'imported', 'dinnerAlerts']) localStorage.removeItem(userStorage + key)
    }
    userStorage = ''
    sessionStorage.removeItem('filter')
    sessionStorage.removeItem('tab')
    try { await nativeCall('clearSession') }
    finally { signOut() }
}

function authenticationError(detail, status, path) {
    const code = typeof detail === 'string' ? detail : detail?.code
    const messages = {
        code_invalid: words.invalidCode,
        code_expired: words.codeExpired,
        code_attempts_exceeded: words.tooManyAttempts,
        code_cooldown: words.waitCode,
        email_unavailable: words.mailFailed,
        apple_invalid: words.appleInvalid,
        apple_unavailable: words.appleUnavailable,
        registration_expired: words.registrationExpired,
        account_unavailable: words.accountUnavailable,
        identity_conflict: words.identityConflict,
        options_unavailable: words.optionsUnavailable
    }
    let message = messages[code]
    if (!message && status === 422) {
        message = words.checkData
        if (path === 'auth/email/code') message = words.invalidEmail
        if (detail?.[0]?.loc?.includes('rulesVersion')) message = words.rulesChanged
    }
    if (status === 404 || status === 405) message = words.authVersion
    const error = Error(message || words.retryRequest)
    error.code = code
    error.retryAfterSeconds = Number(detail?.retryAfterSeconds) || 0
    error.expiresInSeconds = Number(detail?.expiresInSeconds) || 0
    return error
}

async function appleCredentials(owner) {
    const challenge = await http('auth/apple/challenge', 'POST', {}, owner, false)
    const nonce = challenge.nonce
    if (!/^[a-f0-9]{64}$/.test(nonce)) throw Error(words.appleFailed)
    const input = await nativeCall('appleCredential', { nonce })
    if (owner.signal.aborted) throw Error('cancelled')
    return {
        identityToken: input.identityToken,
        authorizationCode: input.authorizationCode,
        fullName: input.fullName?.trim().slice(0, 50) || null,
        nonce
    }
}

async function authenticate(method, params, owner) {
    if (accessToken) throw Error(words.alreadySignedIn)
    if (method === 'emailCode') {
        const delivery = await http('auth/email/code', 'POST', params, owner, false)
        if (!delivery.sent) throw authenticationError('email_unavailable')
        if (!(delivery.expiresInSeconds > 0)) throw Error(words.authVersion)
        return delivery
    }

    let path = 'auth/verify/email'
    let body = params
    if (method === 'appleLogin') {
        path = 'auth/sessions/apple'
        body = await appleCredentials(owner)
    } else if (method === 'register') {
        path = 'auth/registrations/complete'
        body = { registrationToken: params.registrationToken, profile: setupRequest(params.model) }
    }
    const result = await http(path, 'POST', body, owner, false)
    if (owner.signal.aborted || accessToken) throw Error('cancelled')
    if (method !== 'register' && result.registrationToken && result.draftKey && result.expiresInSeconds > 0) {
        return result
    }
    if (!result.token || !result.user?.profileCompleted) throw Error(words.sessionFailed)
    await nativeCall('saveSession', { token: result.token })
    accessToken = result.token
    await restoreAccount(result.user)
    return { user: result.user }
}

function setupRequest(p) {
    return {
        name: p.basics.name.trim(), birth_date: p.basics.birthDate, interest_codes: p.basics.interestCodes,
        meal_price_code: p.mealPriceCode, dietary_code: p.dietaryCode, food_restriction_codes: p.foodRestrictionCodes,
        food_restriction_notes: p.foodRestrictionNotes?.trim() || null, language_codes: p.languageCodes, social_code: p.socialCode,
        rulesAccepted: p.rulesAccepted, rulesVersion: p.rulesVersion
    }
}

// 日期按当地日历推进，跨夏令时时仍以次日零点为上界。多选字段沿用重复键。
function planQuery(filter) {
    const zone = filter.timeZone
    const query = new URLSearchParams({cityCode: filter.cityCode, timeZone: zone || Intl.DateTimeFormat().resolvedOptions().timeZone})
    for (const area of filter.areaNames || []) query.append('areaName', area)
    if (filter.datePreset !== 'any') {
        const start = filter.datePreset === 'custom' ? new Date(filter.customDate) : dinnerLocalDate(Date.now(), zone)
        start.setHours(0, 0, 0, 0)
        query.set('startsAtFrom', new Date(dinnerTimestamp(start, zone)).toISOString().replace('.000Z', 'Z'))
        const weekend = filter.datePreset === 'thisWeekend'
        // 本周末以紧接着的周一零点为上界，避免跨到下一个周末。
        const days = weekend ? 7 - (start.getDay() + 6) % 7 : 1
        start.setDate(start.getDate() + days)
        query.set('startsAtBefore', new Date(dinnerTimestamp(start, zone)).toISOString().replace('.000Z', 'Z'))
        if (weekend) for (const day of [5, 6, 7]) query.append('weekday', day)
    }
    const hours = { earlyEvening: [17,19], primeEvening: [19,21], late: [21] }[filter.timePreset]
    if (hours) {
        query.set('startHourFrom', hours[0])
        if (hours[1]) query.set('startHourBefore', hours[1])
    }
    if (filter.usesCustomPriceRange) {
        query.set('priceMin', filter.customPriceMinimum)
        query.set('priceMax', filter.customPriceMaximum)
        query.set('priceMode', 'contained')
        query.set('currencyCode', 'USD')
    } else if (filter.mealPriceCode) {
        const parts = filter.mealPriceCode.split('_')
        if (parts.length >= 3 && parts.slice(-2).every(part => /^\d+$/.test(part))) {
            query.set('priceMin', parts.at(-2))
            query.set('priceMax', parts.at(-1))
            query.set('priceMode', 'overlap')
            query.set('currencyCode', parts[0].toUpperCase())
        }
    }
    for (const key of ['interestCode', 'dietaryCode', 'socialCode']) {
        for (const value of [...filter[key + 's']].sort()) query.append(key, value)
    }
    return query.toString()
}

function createPlanBody(p) {
    const data = {
        accessMode: p.accessMode, capacity: p.capacity, invitedBusinessIds: p.invitedBusinessIDs,
        startsAt: new Date(p.startsAt).toISOString(), priceMin: String(p.priceMinimum),
        priceMax: String(p.priceMaximum), currencyCode: p.currencyCode
    }
    for (const key of ['title', 'cityCode', 'cityName', 'areaName', 'venueName', 'address', 'coverJpegBase64']) if (p[key]) data[key] = p[key]
    return data
}

async function api(method, params = {}, owner) {
    if (owner?.signal.aborted) throw Error('cancelled')
    const epoch = generation
    const temporary = ['selectAvatar', 'cover', 'sendPhoto', 'send', 'sendGift', 'chatPhoto', 'create', 'editMeal']
    const work = temporary.includes(method) ? owner?.workSignal : null
    const value = await performAction(method, params, owner)
    if (epoch !== generation || owner?.signal.aborted || work?.aborted) throw Error('cancelled')
    return value
}

async function performAction(method, p, owner) {
    if (method === 'ready') {
        const info = await nativeCall('loadSession')
        accessToken = info.token || ''
        return {
            version: 1, authenticated: !!accessToken, appleEnabled: info.appleEnabled, purchasing: false,
            filter: JSON.parse(sessionStorage.getItem('filter') || 'null'), selectedTab: Number(sessionStorage.getItem('tab'))
        }
    }
    if (['emailCode','emailLogin','appleLogin','register'].includes(method)) return authenticate(method, p, owner)
    if (method === 'interests') return http('interests', 'GET', undefined, owner, false)
    if (method === 'catalog') return http('profile-preferences', 'GET', undefined, owner, false)
    if (!accessToken) throw Error(words.invalidSession)
    const request = (path, verb, body) => http(path, verb, body, owner)
    const id = encodeURIComponent(p.id)
    switch (method) {
    case 'selectTab':
        sessionStorage.setItem('tab', p.index)
        return true
    case 'me': {
        const user = await request('me')
        await restoreAccount(user)
        return user
    }
    case 'logout':
    case 'delete':
        if (session.buying) throw Error(words.busy)
        if (method === 'delete') await request('me', 'DELETE')
        else await request('auth/sessions/current', 'DELETE').catch(() => {})
        return endSession(method === 'delete')
    case 'updateProfile': return request('me/profile', 'PATCH', p)
    case 'dinnerPrivacy': return request('me/profile/dinner-privacy', 'PATCH', p)
    case 'chatPhoto': return request(`chats/images/${id}${p.thumbnail ? '?thumbnail=true' : ''}`)
    case 'selectAvatar': {
        const work = owner?.workSignal
        const preview = await nativeCall('pickPhoto', {original: false})
        if (owner?.signal.aborted || work?.aborted) throw Error('cancelled')
        avatarDraft = { id: messageID(), preview }
        return avatarDraft
    }
    case 'discardAvatar':
        if (avatarDraft?.id === p.draft) avatarDraft = null
        return true
    case 'avatar': {
        if (!avatarDraft || avatarDraft.id !== p.draft) throw Error(words.choosePhoto)
        const raw = atob(avatarDraft.preview.split(',')[1])
        const bytes = new Uint8Array(raw.length)
        for (let i = 0; i < raw.length; i++) bytes[i] = raw.charCodeAt(i)
        const form = new FormData()
        form.append('file', new Blob([bytes], {type: 'image/jpeg'}), 'avatar.jpg')
        return request('me/profile/avatar', 'PUT', form)
    }
    case 'cover': return nativeCall('pickPhoto', {original: true})
    case 'videoAccess': return nativeCall('videoAccess')
    case 'completeProfile': return request('me/profile', 'PUT', setupRequest(p))
    case 'preferences': return request('me/profile/preferences')
    case 'updatePreferences': return request('me/profile/preferences', 'PATCH', p)
    case 'locations': return request('locations')
    case 'invitees': return request('plans/invitees')
    case 'plans':
        sessionStorage.setItem('filter', JSON.stringify(p))
        return request('plans?' + planQuery(p))
    case 'create': return request('plans', 'POST', createPlanBody(p))
    case 'editMeal': return request(`plans/${id}`, 'PATCH', p.data)
    case 'inviteMore': return request(`plans/${id}/invitations`, 'POST', {invitedBusinessIds:p.invitees})
    case 'cancelMeal': return request(`plans/${id}/cancel`, 'POST')
    case 'mealFeedback': return request(`plans/${id}/feedback`, 'PUT', {topic:p.topic, text:p.text})
    case 'myPlans': return request('me/plans')
    case 'plan': return request(`plans/${id}`)
    case 'planCover': return request(`plans/${id}/cover`)
    case 'sent': return request(`plans/${id}/sent-invitation`)
    case 'join': return request(`plans/${id}/membership`, 'POST')
    case 'leave': return request(`plans/${id}/membership`, 'DELETE')
    case 'attendance': return request(`plans/${id}/attendance-confirmation`, 'POST')
    case 'checkIn': return request(`plans/${id}/check-in`, 'POST')
    case 'finish': return request(`plans/${id}/finish`, 'POST')
    case 'book': return request(`plans/${id}/restaurant-booking`, 'POST')
    case 'reportPlan': return request(`plans/${id}/reports`, 'POST', {category:p.category, details:p.details ?? undefined})
    case 'friends': return request('friends')
    case 'friendNotices': return request('friends/requests')
    case 'person': return request(`friends/profiles/${id}`)
    case 'add': return request(`friends/requests/${id}`, 'POST')
    case 'accept': return request(`friends/requests/${id}/accept`, 'POST')
    case 'dismissRequest': return request(`friends/requests/${id}`, 'DELETE')
    case 'cancelRequest': return request(`friends/requests/${id}/cancel`, 'DELETE')
    case 'removeFriend': return request(`friends/${id}`, 'DELETE')
    case 'reportUser': return request(`friends/reports/${id}`, 'POST', {category:p.category, details:p.details ?? null})
    case 'block': return request(`friends/blocks/${id}`, 'POST')
    case 'unblock': return request(`friends/blocks/${id}`, 'DELETE')
    case 'blocked': return request('friends/blocks')
    case 'dinnerNotifications': return request('me/profile/dinner-notifications', 'PATCH', p)
    case 'sendTicket': return request('moderation/support', 'POST', {message:p.message})
    case 'tickets': return request('moderation/support')
    case 'notes': return localRecords('notes')
    case 'gifts':
    case 'coins':
    case 'purchase': return walletAction(method, p, owner)
    case 'conversationList':
    case 'conversations':
    case 'messages':
    case 'read':
    case 'hide':
    case 'send':
    case 'sendGift':
    case 'sendPhoto': return chatAction(method, p, owner)
    default: throw Error(words.invalidRequest)
    }
}

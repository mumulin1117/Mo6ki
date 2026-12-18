'use strict'

function listButton(title, action, image, detail) {
    const item = button('', action, 'row listItem')
    if (image) item.append(icon(image, 26))
    item.append(box('stack tight grow',node('strong','',title), detail ? label(detail,'small muted') : null),icon('next',17))
    return item
}
function personRow(person, action) {
    const item = button('', action, 'row listItem')
    item.append(avatar(person))
    const text = box('stack tight grow',node('strong','',person.name))
    if (person.interestName) text.append(box('row small muted',remote(person.interestIconUrl,'interest'),label(person.interestName)))
    item.append(text, icon('next',16))
    return item
}
// 页面被覆盖时只记录变化。恢复时复用已有内容，等最新请求完成后再更新。
function bindSocialRefresh(p, request, draw, initialData) {
    let displayed
    let loadedAt = 0
    let revision = 0
    let pending

    function show(data, key = JSON.stringify(data)) {
        if (!p.hasContent || displayed !== key) {
            draw(data)
            displayed = key
            p.hasContent = true
        }
        loadedAt = Date.now()
    }

    async function prepare() {
        const version = revision
        let data
        try {
            data = await request()
        } catch (error) {
            if (version === revision) throw error
            return
        }
        if (version !== revision || p.signal.aborted) return
        const key = JSON.stringify(data)
        if (p.hasContent && displayed === key) {
            loadedAt = Date.now()
            return
        }
        return () => {
            if (version === revision) show(data, key)
        }
    }

    async function refresh(manual = false) {
        if (backgrounded || activePage() !== p || p.signal.aborted) return
        if (!pending) {
            if (!manual && p.hasContent && loadedAt && Date.now() - loadedAt < listFreshnessMs) return
            // 推送和用户操作可能同时到达。丢弃变更前的结果，合并为一次补拉。
            const version = revision
            pending = load(p, prepare, {propagateError:true}).finally(() => {
                pending = null
                if (version !== revision && !loadedAt) return refresh(true)
            })
        }
        try {
            await pending
        } catch (error) {
            // 首屏错误由 load 提供重试，静默同步失败保留内容，下拉失败交给刷新控件提示。
            if (manual) throw error
        }
    }

    function invalidate() {
        revision++
        loadedAt = 0
        return refresh()
    }

    // 已经拿到写入结果时直接展示，避免较早发出的读取覆盖本次修改。
    function update(data) {
        revision++
        show(data)
    }

    if (initialData !== undefined) show(initialData)
    p.resume = () => refresh()
    p.listen('active', p.resume)
    p.listen('chatConnected', event => {
        if (event.detail?.reconnected && !pending) invalidate()
    })
    refresh()
    return { refresh, invalidate, update }
}

function notifyFriendsChanged(unavailableBusinessId) {
    events.dispatchEvent(new CustomEvent('friendsChanged', {detail:{reloadChats:true, unavailableBusinessId}}))
}

// 同一个人可以同时出现在同桌和好友中，只在各自容器内复用相同业务编号的节点。
function syncPeople(container, people, render, blank) {
    const previous = new Map()
    for (const item of container.children) previous.set(item.businessId, item)
    const rows = []
    for (const person of people) {
        const key = JSON.stringify(person)
        let item = previous.get(person.businessId)
        if (item?.personKey !== key) {
            item = render(person, item)
            item.businessId = person.businessId
            item.personKey = key
        }
        rows.push(item)
    }
    if (!rows.length && blank) rows.push(blank)
    syncChildren(container, rows)
}

function friends() {
    const p = page('')
    p.bar.classList.add('mainBar')
    p.left.append(label(words.yourPeople, 'brand'))
    p.body.classList.add('stack', 'peoplePage')
    const openRequests = iconButton('friends', words.friendRequests, friendRequests)
    const badge = label('', 'badge')
    badge.hidden = true
    openRequests.append(badge)
    p.right.append(openRequests)

    const recentTitle = heading(words.lastTable)
    const strip = box('row recentPeople')
    const friendsTitle = heading(words.yourFriends)
    const grid = box('friendsGrid')
    const blank = box('empty stack', emptyArt('people'), hint(words.friendsAtDinner))
    let overview

    function tablemate(person, item) {
        if (!item) {
            item = button('', () => personProfile(person.businessId), 'tablemate')
            item.append(box('portraitRing', avatar(person, 80), label('', 'presence')), label(''))
        } else {
            updateAvatar(item.querySelector('.avatar'), person)
        }
        item.querySelector('.presence').hidden = !person.online
        item.lastElementChild.textContent = person.name.split(' ')[0]
        return item
    }

    function friendCard(person, card) {
        if (!card) {
            card = button('', () => personProfile(person.businessId), 'friendCard')
            card.append(label('', 'portraitInitial'), remote(person.avatarUrl, 'portrait'), box('shade'),
                label(words.onlineNow, 'statusBadge online'),
                box('stack friendCaption', node('strong'), label('', 'age')))
        } else {
            updateRemoteImage(card.querySelector('.portrait'), person.avatarUrl)
        }
        card.querySelector('.portraitInitial').textContent = Array.from(person.name)[0] || ''
        card.querySelector('.online').hidden = !person.online
        card.querySelector('strong').textContent = person.name
        const age = card.querySelector('.age')
        let detail = person.interestName || ''
        if (person.age != null) detail = '🎂 ' + words.friendAge(person.age)
        age.textContent = detail
        age.hidden = !detail
        return card
    }

    function draw(data) {
        overview = data
        const {recentTablemates, friends, incomingRequests} = data
        badge.hidden = !incomingRequests.length
        badge.textContent = incomingRequests.length
        syncPeople(strip, recentTablemates, tablemate)
        syncPeople(grid, friends, friendCard)
        const sections = []
        if (recentTablemates.length) sections.push(recentTitle, strip)
        sections.push(friendsTitle, friends.length ? grid : blank)
        syncChildren(p.body, sections)
    }

    const {refresh, invalidate, update} = bindSocialRefresh(p, () => api('friends', {}, p), draw)
    p.listen('friendsChanged', event => {
        const id = event.detail?.unavailableBusinessId
        if (overview && id) {
            update({
                friends:overview.friends.filter(person => person.businessId !== id),
                recentTablemates:overview.recentTablemates.filter(person => person.businessId !== id),
                incomingRequests:overview.incomingRequests.filter(item => item.requester.businessId !== id)
            })
        }
        invalidate()
    })
    p.listen('profileChanged', event => {
        if (event.detail !== session.user.businessId) invalidate()
    })
    p.listen('plansChanged', invalidate)
    p.listen('remotePlanChange', invalidate)
    bindPullToRefresh(p, () => refresh(true))
}

function friendRequests() {
    const p = page(words.friendRequests)
    p.body.classList.add('stack', 'requestList')
    const blank = empty(words.noRequests, words.requestsHelp)
    blank.prepend(emptyArt('invitation'))
    let requests = []

    function requestCard(requester, card) {
        if (card) {
            updateAvatar(card.querySelector('.avatar'), requester)
            card.querySelector('strong').textContent = requester.name
            return card
        }
        const id = requester.businessId
        const actions = box('row')
        async function respond(method) {
            actions.inert = true
            try {
                await api(method, {id}, p)
                // 操作已成功，即使随后断网也不能允许再次处理该申请。
                update(requests.filter(person => person.businessId !== id))
                notifyFriendsChanged()
            } finally { actions.inert = false }
        }
        const person = button('', () => personProfile(id), 'row requestPerson')
        person.append(avatar(requester), node('strong', '', requester.name))
        actions.append(button(words.accept, () => respond('accept'), 'primary grow','check'),
            button(words.ignore, () => respond('dismissRequest'), 'outline grow', 'close'))
        return box('stack requestCard', person, actions)
    }

    async function fetchRequests() {
        const {incomingRequests} = await api('friends', {}, p)
        return incomingRequests.map(item => item.requester)
    }
    function draw(people) {
        requests = people
        syncPeople(p.body, requests, requestCard, blank)
    }

    const {invalidate, update} = bindSocialRefresh(p, fetchRequests, draw)
    p.listen('friendsChanged', event => {
        const id = event.detail?.unavailableBusinessId
        if (id) update(requests.filter(person => person.businessId !== id))
        invalidate()
    })
    p.listen('profileChanged', event => {
        if (event.detail !== session.user.businessId) invalidate()
    })
}

function personProfile(id) {
    const p = page('')
    p.element.classList.add('personPage')
    p.body.classList.add('personScroll')
    const initial = label('', 'portraitInitial')
    const cover = box('personCover', initial)
    let portrait
    let user

    async function update(method) {
        await api(method, {id}, p)
        notifyFriendsChanged()
        await refresh()
    }

    function draw(current) {
        user = current
        p.right.hidden = false
        const relation = user.relationship
        if (!portrait) {
            portrait = remote(user.avatarUrl, 'portrait')
            p.right.append(iconButton('more', words.moreOptions, () => userActions(user)))
        } else {
            updateRemoteImage(portrait, user.avatarUrl)
        }
        initial.textContent = Array.from(user.name)[0] || ''
        const actions = box('row personActions')
        const copy = box('stack personCopy', heading(user.name))
        if (user.age) copy.append(label(user.age, 'muted'))
        if (user.interests?.length) copy.append(interestList(user.interests).lastElementChild)
        if (user.bio) copy.append(box('row bioQuote', label('“'), hint(user.bio)))
        if (relation === 'friend') {
            const give = () => giftPicker(user, (item, clientID) =>
                api('sendGift', {recipient:id, clientID, giftID:item.id}, p))
            actions.append(iconButton('chat',words.message, () => chatPage(user), 'iconButton messageAction'),
                iconButton('gift',words.sendGift,give,'iconButton giftAction'),
                iconButton('video',words.video, () => videoCall(user),'iconButton videoAction'))
            const history = listButton(words.sharedDinners(user.dinnersTogether), () => sharedDinners(user), 'food')
            if (!user.sharedDinners?.length) {
                history.disabled = true
                history.lastElementChild.remove()
            }
            copy.append(box('personLinks', history, listButton(words.invitePerson, () => createDinner(user), 'calendar')))
        } else if (relation === 'blocked') {
            copy.append(hint(words.blockedHelp))
            actions.append(button(words.unblock, () => update('unblock'),'outline'))
        } else if (relation === 'incoming_request') {
            actions.append(button(words.accept, () => update('accept'),'primary'), button(words.ignore, () => update('dismissRequest'),'outline'))
        } else {
            const pending = relation === 'outgoing_request'
            actions.append(button(pending ? words.withdrawRequest : words.addFriend, () => update(pending ? 'cancelRequest' : 'add'), 'primary'))
        }
        if (relation !== 'blocked' && user.receivedGifts) {
            const total = user.receivedGifts.reduce((sum, gift) => sum + gift.quantity, 0)
            const rail = box('row giftRail')
            for (const gift of user.receivedGifts) {
                rail.append(box('stack', box('giftTile', remote(gift.imageUrl,'giftImage'), label('×' + gift.quantity)),
                    label(giftName(gift.name))))
            }
            copy.append(box('stack receivedGifts', box('spread', heading(words.receivedGifts), label(total,'accent')),
                total ? rail : hint(words.noReceivedGifts)))
        }
        syncChildren(cover, [initial, portrait, actions])
        syncChildren(p.body, [cover, copy])
    }

    const {refresh, invalidate} = bindSocialRefresh(p, () => api('person', {id}, p), draw)
    p.listen('friendsChanged', event => {
        if (event.detail?.unavailableBusinessId === id && user?.relationship !== 'blocked') {
            p.hasContent = false
            p.right.hidden = true
            p.body.replaceChildren()
        }
        invalidate()
    })
    p.listen('plansChanged', invalidate)
    p.listen('remotePlanChange', invalidate)
    p.listen('profileChanged', event => {
        if (event.detail === id) invalidate()
    })
}

function sharedDinners(user) {
    const p = dinnerPage(words.sharedTables)
    p.body.classList.add('stack')
    const blank = hint(words.historyUnavailable)
    const cards = new Map()

    function draw(meals) {
        const rows = []
        for (const meal of meals) {
            const id = meal.id
            let card = cards.get(id)
            if (!card) {
                const details = button('', () => planDetails(id), 'stack sharedDetails')
                details.append(heading(''), label(''))
                card = box('planHero stack sharedDinner', dinnerCover(meal, p), box('shade'), box('row sharedGuests'),
                    details, button(words.getTogetherAgain, () => createDinner(user), 'meetAgain'))
                cards.set(id, card)
            } else {
                const previous = card.firstElementChild
                const cover = dinnerCover(meal, p, previous)
                if (previous !== cover) previous.replaceWith(cover)
            }
            const portraits = card.querySelector('.sharedGuests')
            syncPeople(portraits, (meal.users || [user]).slice(0, 5), (guest, link) => {
                if (!link) {
                    link = dinnerProfileLink(guest, 'sharedGuest')
                    link.append(avatar(guest, 44))
                } else {
                    updateAvatar(link.querySelector('.avatar'), guest)
                }
                link.setAttribute('aria-label', words.viewPerson(guest.name || words.guest))
                return link
            })
            const date = formatDate(meal.startsAt, {month:'short', day:'numeric', year:'numeric', timeZone:dinnerZone(meal)})
            const details = card.querySelector('.sharedDetails')
            details.firstElementChild.textContent = meal.title
            details.lastElementChild.textContent = [date, meal.areaName].filter(Boolean).join(' · ')
            rows.push(card)
        }
        syncChildren(p.body, rows.length ? rows : [blank])
        for (const [id, card] of cards) {
            if (card.parentNode) continue
            p.coverObserver?.unobserve(card.querySelector('.dinnerCover'))
            cards.delete(id)
        }
    }

    async function request() {
        const current = await api('person', {id:user.businessId}, p)
        return current.sharedDinners || []
    }
    const {invalidate} = bindSocialRefresh(p, request, draw, user.sharedDinners || [])
    p.listen('profileChanged', invalidate)
    p.listen('friendsChanged', invalidate)
    p.listen('plansChanged', invalidate)
    p.listen('remotePlanChange', invalidate)
}
function interestList(items) {
    const list = box('chips')
    for (const interest of items) list.append(box('chip',remote(interest.iconUrl,'icon'),label(interest.name)))
    return section(words.interests, list)
}
function userActions(user, onChange) {
    const s = sheet(user.name)
    const id = user.businessId
    const change = (type, title) => {
        const blocking = type === 'block'
        const prompt = blocking ? words.blockPrompt : words.unfriendPrompt
        const question = prompt + user.name + (appLanguage === 'zh-Hans' ? '？' : '?')
        const message = blocking
            ? words.blockExplanation
            : words.removeExplanation
        s.onClose = () => {
            const confirmation = confirmAction(question, message, title, async () => {
                await api(type, {id, name:user.name, avatarURL:user.avatarUrl || null})
                notifyFriendsChanged(blocking ? id : undefined)
                confirmation.onClose = onChange
            }, blocking ? 'block' : 'remove')
        }
        s.close()
    }
    if (user.relationship === 'friend') s.body.append(listButton(words.removeFriend, () => change('removeFriend',words.removeFriend),'friends'))
    s.body.append(listButton(words.report, () => { s.onClose = () => report('reportUser',id,user.name); s.close() }, 'flag'))
    if (user.relationship !== 'blocked') s.body.append(listButton(words.block, () => change('block',words.block), 'block'))
}
const reportCategories = choices([
    ['inappropriate', words.inappropriate], ['harassment', words.harassment],
    ['scam', words.fakeProfile], ['other', words.otherProblem]
])

function report(method, id, name) {
    const s = sheet(words.reportProblem, name + ' · ' + words.reportHelp)
    let category = 'inappropriate'
    const details = field(words.detailsOptional, '', 'textarea', 1000)
    const options = tags(reportCategories,category,value => category = value)
    options.classList.add('reportChoices')
    s.body.append(options, section(words.detailsOptional, details))
    s.footer.append(nextButton(words.submitReport, async () => {
        s.submitting = true
        try {
            await api(method, {id, category, details:details.value.trim() || null}, s)
        } finally { s.submitting = false }
        s.close()
        notify(words.reportSent)
    }))
}

function chooseReportTarget() {
    const s = sheet(words.pickReport)
    load(s, async () => {
        const [people, plans, blocked] = await Promise.all([api('friends',{},s), api('myPlans',{},s), api('blocked',{},s)])
        const targets = new Map()
        for (const person of [...people.friends,...people.recentTablemates,...people.incomingRequests.map(item => item.requester)]) {
            targets.set(person.businessId, person.name)
        }
        for (const chat of session.conversations) targets.set(chat.businessID, chat.name)
        for (const person of blocked) targets.set(person.id, person.name)
        function open(method, id, title) {
            s.onClose = () => report(method, id, title)
            s.close()
        }
        return () => {
            s.body.replaceChildren(heading(words.peopleToReport))
            for (const [id,name] of targets) {
                if (name && id) s.body.append(listButton(name, () => open('reportUser',id,name),'user'))
            }
            s.body.append(heading(words.mealsToReport))
            for (const meal of plans) {
                if (!meal.viewerIsHost) s.body.append(listButton(meal.title,
                    () => open('reportPlan',meal.id,meal.title),'calendar',dinnerDate(meal.startsAt, true, dinnerZone(meal))))
            }
            s.body.append(hint(words.noTargets))
        }
    })
}
function profile() {
    const p = page('')
    p.element.classList.add('profilePage')
    p.bar.classList.add('profileBar')
    p.right.append(iconButton('settings', words.settings, settings))
    p.body.classList.add('stack')

    const edit = button('', editProfile, 'avatarEdit')
    edit.setAttribute('aria-label', words.editProfile)
    const portrait = avatar(session.user, 88)
    edit.append(portrait, icon('edit', 22))
    const name = heading('')
    const bio = hint('')
    const card = box('profileHero stack myProfile', edit, name, bio)
    let interestKey
    const coins = listButton(words.getCoins, () => openPackages(p), null, words.coinCount(session.user.balanceCoins))
    coins.prepend(box('icon profileCoin', icon('coin', 28)))
    const balance = coins.querySelector('.small')
    const menu = box('profileMenu', listButton(words.myDinners, myDinners, 'calendar'), coins,
        listButton(words.diningPreferences, () => preferences(), 'sliders'))
    const help = box('profileMenu', listButton(words.safetyHelp, safety, 'shield'))

    function draw(user) {
        session.user = user
        updateAvatar(portrait, user)
        name.textContent = user.name || 'Mo6ki'
        bio.hidden = !user.bio
        bio.textContent = user.bio || ''
        balance.textContent = words.coinCount(user.balanceCoins)
        const key = JSON.stringify(user.interests)
        if (interestKey !== key) {
            card.querySelector('.section')?.remove()
            if (user.interests.length) card.append(interestList(user.interests))
            interestKey = key
        }
        syncChildren(p.body, [card, menu, help])
    }

    // 登录时已有个人资料，切换到此页可立即显示。编辑完成后直接使用服务端返回值。
    const {invalidate, update} = bindSocialRefresh(p, () => api('me', {}, p), draw, session.user)
    p.listen('profileChanged', event => {
        if (event.detail === session.user.businessId) update(session.user)
    })
    p.listen('balanceChanged', () => {
        balance.textContent = words.coinCount(session.user.balanceCoins)
        invalidate()
    })
    p.listen('purchaseEnded', invalidate)
    p.listen('preferencesChanged', invalidate)
    invalidate()
}
function editProfile() {
    const p = page(words.editProfile)
    p.body.classList.add('stack')
    load(p, async () => {
        const [user, interests] = await Promise.all([api('me',{},p), api('interests',{},p)])
        return () => {
            const name = field(words.enterName,user.name || '','text',50)
            const bio = field(words.bioHint,user.bio || '','textarea',500)
            let interestCodes = user.interests.map(i => i.code)
            const count = label(interestCodes.length + '/5','accent')
            let draft
            p.signal.addEventListener('abort', () => {
                if (draft) api('discardAvatar',{draft}).catch(() => {})
            })
            const portrait = avatar(user, 96)
            const photo = button('', async () => {
                const selected = await api('selectAvatar',{},p)
                draft = selected.id
                const preview = node('img','portrait')
                preview.src = selected.preview
                portrait.replaceChildren(preview)
            }, 'avatarEdit changePhoto')
            photo.setAttribute('aria-label', words.changeAvatar)
            photo.append(portrait, icon('camera', 22))
            const submit = button(words.saveChanges, async () => {
                if (!name.value.trim()) return notify(words.nameRequired)
                // 文字和头像分两次保存，头像上传失败时仍同步已生效的文字。
                session.user = await api('updateProfile',{name:name.value.trim(),bio:bio.value.trim() || null,interestCodes},p)
                events.dispatchEvent(new CustomEvent('profileChanged', {detail:session.user.businessId}))
                if (draft) {
                    session.user = await api('avatar', {draft}, p)
                    events.dispatchEvent(new CustomEvent('profileChanged', {detail:session.user.businessId}))
                }
                pop()
            },'primary','check')
            const validate = () => { submit.disabled = !name.value.trim() || !interests.length }
            name.oninput = validate
            validate()
            p.body.replaceChildren(photo,section(words.displayName,name),section(words.yourBio,bio),
                box('spread',heading(words.interests),count),hint(words.interestHelp),
                tags(interests, interestCodes, codes => {
                    interestCodes = codes
                    count.textContent = codes.length + '/5'
                },{multiple:true,maximum:5}), hint(words.bioSafety))
            p.footer.replaceChildren(submit)
        }
    })
}
function settings() {
    const p = page(words.settings)
    p.body.classList.add('stack')
    p.body.classList.add('settings')
    function confirmAccount(deleting) {
        const title = deleting ? words.deletePrompt : words.logoutPrompt
        const message = deleting ? words.deleteExplanation :
            words.logoutExplanation
        confirmAction(title, message, deleting ? words.deleteAccount : words.logout, () => api(deleting ? 'delete' : 'logout'), deleting ? 'delete' : 'logout')
    }
    const blocked = listButton(words.blockedPeople, () => blockedPeople(updateCount), 'block')
    const count = label('', 'muted small')
    blocked.children[1].append(count)
    function updateCount() {
        api('blocked',{},p).then(list => count.textContent = list.length + words.blockedSuffix).catch(error => notify(errorText(error)))
    }
    updateCount()
    function preferenceSwitch(name, description, enabled, save) {
        const toggle = button('', async () => {
            const next = toggle.getAttribute('aria-checked') !== 'true'
            await save(next)
            toggle.setAttribute('aria-checked', String(next))
        }, 'spread toggleRow')
        toggle.setAttribute('role', 'switch')
        toggle.setAttribute('aria-checked', String(enabled))
        toggle.append(box('stack tight', label(name), hint(description)), box('switchTrack'))
        return toggle
    }
    const alerts = preferenceSwitch(words.dinnerAlerts, words.alertDetails, session.user.dinnerNotifications, async enabled => {
        await api('dinnerNotifications', {enabled}, p)
        session.user.dinnerNotifications = enabled
        events.dispatchEvent(new Event('preferencesChanged'))
    })
    alerts.hidden = typeof session.user.dinnerNotifications !== 'boolean'
    const privacy = preferenceSwitch(words.privateHistory, words.historyHint, session.user.privateDinnerHistory, async enabled => {
        await api('dinnerPrivacy', {privateDinnerHistory: enabled}, p)
        session.user.privateDinnerHistory = enabled
        events.dispatchEvent(new Event('preferencesChanged'))
    })
    // 旧版服务没有可见性接口，不能用本机开关假装已经改变好友能看到的内容。
    privacy.hidden = typeof session.user.privateDinnerHistory !== 'boolean'
    p.body.append(alerts, privacy, blocked,
        listButton(words.privacy,() => documentPage('privacy'),'shield'),listButton(words.terms,() => documentPage('terms'),'shield'),
        listButton(words.guidelines,() => documentPage('community'),'shield'),listButton(words.reportProblem,chooseReportTarget,'flag'),
        listButton(words.helpDesk,() => supportNote(),'email'), listButton(words.ticketHistory,tickets,'chat'),
        listButton(words.aboutApp, about, 'spark'), listButton(words.myCoins, coins, 'coin'),
        listButton(words.logout,() => confirmAccount(false),'logout'),listButton(words.deleteAccount,() => confirmAccount(true),'deleteAccount'),
        hint(words.versionInfo))
}
function blockedPeople(updateCount) {
    const s = sheet(words.blockedPeople)
    const refresh = () => load(s, async () => {
        const people = await api('blocked',{},s)
        return () => {
            s.body.replaceChildren()
            if (!people.length) s.body.append(emptyArt('blocked'), hint(words.noBlocked))
            for (const person of people) {
                s.body.append(box('row',avatar(person,40),label(person.name,'grow'),button(words.unblock,async () => {
                    await api('unblock',{id:person.id},s)
                    notifyFriendsChanged()
                    updateCount()
                    await refresh()
                },'outline small')))
            }
        }
    })
    refresh()
}
function supportNote(refresh) {
    const s = sheet(words.helpDesk, words.ticketHelp)
    const fieldText = field(words.whatHappened,'','textarea',2000)
    s.body.append(section(words.whatHappened,fieldText))
    const save = button(words.sendTicket,async () => {
        s.submitting = true
        try {
            await api('sendTicket',{message:fieldText.value.trim()},s)
        } finally { s.submitting = false }
        if (refresh) s.onClose = refresh
        s.close()
        notify(words.ticketSent)
    })
    save.disabled = true
    fieldText.oninput = () => save.disabled = !fieldText.value.trim()
    s.footer.append(save)
}

function tickets() {
    const p = page(words.ticketHistory)
    p.body.classList.add('stack')
    function refresh() {
        return load(p, async () => {
            const items = await api('tickets',{},p)
            return () => {
                p.body.replaceChildren(button(words.helpDesk, () => supportNote(refresh),'primary','email'))
                if (!items.length) p.body.append(hint(words.noTickets))
                for (const item of items) {
                    const card = box('panel stack', hint(formatDate(item.createdAt, {dateStyle:'medium',timeStyle:'short'})),
                        label(item.message),label(item.reply ? words.ticketReply : words.ticketPending,'accent'))
                    if (item.reply) card.append(label(item.reply))
                    p.body.append(card)
                }
            }
        })
    }
    p.listen('supportReplied', refresh)
    p.listen('chatConnected', refresh)
    p.listen('active', refresh)
    refresh()
}

function savedNotes() {
    const p = page(words.savedNotes)
    p.body.classList.add('stack')
    load(p,async () => {
        const items = await api('notes',{},p)
        return () => {
            p.body.replaceChildren(heading(words.savedNotesTitle),hint(words.savedNotesHelp))
            if (!items.length) p.body.append(empty(words.noNotes,words.savedNotesIntro))
            for (const item of items) {
                const title = item.kind === 'Support note' ? words.supportNote : words.reportNote
                let message = item.message
                if (item.kind === 'Concern note' && message === item.category) {
                    const category = reportCategories.find(option => option.code === item.category)
                    if (category) message = category.name
                }
                p.body.append(box('panel stack', label(title, 'accent'),
                    hint(formatDate(item.createdAt, {dateStyle:'short', timeStyle:'medium'})), label(message)))
            }
        }
    })
}
function safety() {
    const p = page(words.safetyHelp)
    p.body.classList.add('stack', 'safety')
    p.body.append(icon('shield',40),heading(words.boundaries),
        section(words.meetPublic,hint(words.meetPublicHelp)),
        section(words.inControl,hint(words.inControlHelp)),
        section(words.urgentHelp,hint(words.urgentHelpDetails)),
        button(words.helpDesk,() => supportNote(),'primary','email'),
        listButton(words.ticketHistory,tickets,'chat'),listButton(words.reportProblem,chooseReportTarget,'flag'))
    // 升级前的本机笔记继续保留，不自动上传私密内容。
    if (localRecords('notes').length) p.body.append(listButton(words.savedNotes,savedNotes,'clock'))
}
function about() {
    const p = page(words.aboutApp)
    p.body.classList.add('stack', 'about')
    p.body.append(heading(words.explore),hint(words.aboutText))
    for (const [image,title,subtitle] of [
        ['food',words.dinnerPlans,words.discoverAndManage],
        ['friends',words.friends,words.stayConnected],
        ['chat',words.messages,words.privateChat],
        ['gift',words.virtualGifts,words.sendGiftHelp]
    ]) p.body.append(box('row listItem',icon(image,28),box('stack tight',heading(title),hint(subtitle))))
    p.body.append(heading(words.safetyFirst),hint(words.safetyFirstHelp))
}

'use strict'

function dinnerPage(title) {
    const p = page(title)
    p.element.classList.add('dinnerPage')
    p.left.querySelector('.back')?.replaceChildren(icon('dinner-back'))
    return p
}

function dinnerSheet(title) {
    const s = sheet(title)
    s.panel.classList.add('dinnerSheet')
    s.panel.querySelector('.sheetClose').replaceChildren(icon('dinner-close'))
    return s
}

function dinnerField(title, value, symbol, action, note = '') {
    const row = button('', action, 'field row dinnerField')
    const copy = box('stack tight grow', value)
    if (note) copy.append(label(note, 'muted small'))
    row.append(icon(symbol), copy, icon('dinner-next'))
    row.setAttribute('aria-haspopup', 'dialog')
    return section(title, row)
}

function createDinner(invitedFriend = null, editing = null) {
    const p = dinnerPage(editing ? words.editMeal : words.planDinner)
    p.body.classList.add('stack','creation')
    load(p, async () => {
        const [cities, people] = editing ? [[], []] : await Promise.all([api('locations', {}, p), api('invitees', {}, p)])
        return () => {
            const initialCity = editing || cities.find(c => c.cityCode === session.filter?.cityCode) || cities[0]
            let zone = dinnerZone(initialCity)
            const start = dinnerLocalDate(editing?.startsAt || Date.now(), zone)
            if (!editing) {
                const now = start.getTime()
                start.setHours(19,0,0,0)
                start.setDate(start.getDate() + (5 - start.getDay() + 7) % 7)
                if (start.getTime() <= now) start.setDate(start.getDate() + 7)
            }
            const initialStart = start.getTime()
            const guests = Array.isArray(invitedFriend) ? invitedFriend : [invitedFriend]
            const selected = people.filter(person => guests.some(guest => guest?.businessId === person.businessId))
            const model = {
                priceMinimum: Number(editing?.priceMin ?? 25), priceMaximum: Number(editing?.priceMax ?? 40),
                currencyCode: editing?.currencyCode || 'USD', cityCode: initialCity?.cityCode,
                accessMode: 'invitation', capacity: Math.max(2, selected.length + 1),
                invitedBusinessIDs: selected.slice(0, 9).map(person => person.businessId)
            }
            model.capacity = Math.min(10, model.capacity)
            const title = field(words.enterDetails, editing?.title || '', 'text', 120)
            title.setAttribute('aria-label', words.dinnerName)
            let venueName = editing?.venueName || ''
            let address = editing?.address || ''
            let cityName = ''
            if (!editing && session.filter?.areaNames?.length === 1 && initialCity?.cityCode === session.filter.cityCode) {
                model.areaName = session.filter.areaNames[0]
            }
            const previousCover = editing ? dinnerCover(editing, p) : null
            const photo = node('img', 'cover')
            photo.alt = words.coverPhoto
            photo.hidden = true
            p.signal.addEventListener('abort', () => photo.removeAttribute('src'))
            const submit = nextButton(editing ? words.saveMeal : words.sendInvitations, async () => {
                // 未修改时间时保留原时间戳，避免夏令时回拨时的两个同名时刻混淆。
                const unchanged = editing && initialStart === start.getTime()
                const startsAt = unchanged ? new Date(editing.startsAt).getTime() : dinnerTimestamp(start, zone)
                if (startsAt <= Date.now()) return notify(words.futureMeal)
                const coverJpegBase64 = photo.hidden ? undefined : photo.src.split(',')[1]
                p.body.inert = true
                try {
                    if (editing) {
                        const data = {
                            version:editing.version, title:title.value.trim(), venueName,
                            address, startsAt:unchanged ? editing.startsAt : new Date(startsAt).toISOString(), coverJpegBase64,
                            priceMin:String(model.priceMinimum), priceMax:String(model.priceMaximum)
                        }
                        await api('editMeal', {id:editing.id, data}, p)
                        events.dispatchEvent(new CustomEvent('plansChanged', {
                            detail:{planId:editing.id, action:'edited', coverChanged:Boolean(coverJpegBase64)}
                        }))
                        if (activePage() === p) pop()
                        return
                    }
                    const payload = {
                        ...model, venueName:venueName || null, address:address || null,
                        startsAt, title:title.value.trim() || null,
                        cityName:cityName || null, coverJpegBase64
                    }
                    if (model.accessMode === 'public') payload.invitedBusinessIDs = []
                    const created = await api('create', payload, p)
                    events.dispatchEvent(new CustomEvent('plansChanged', {detail:{planId:created.id}}))
                    if (activePage() !== p) return
                    pop()
                    planDetails(created.id)
                    if (payload.accessMode === 'invitation') notify(words.invitationSent)
                } finally { p.body.inert = false }
            })
            const limitHint = hint('')
            const guestValue = label('')
            const capacityBox = box('stack tight')
            let manualCapacity = false
            function validate() {
                if (remove.disabled) {
                    submit.disabled = true
                    return
                }
                const hasCover = !photo.hidden || (previousCover && !previousCover.hidden)
                if (editing) {
                    submit.disabled = !hasCover || !title.value.trim()
                    return
                }
                const count = model.invitedBusinessIDs.length
                const privateDinner = model.accessMode === 'invitation'
                guestValue.textContent = count ? words.selectedGuests(count) : words.selectGuests
                limitHint.hidden = !privateDinner || count < model.capacity
                if (!limitHint.hidden) limitHint.textContent = words.seatLimit(count + 1)
                submit.disabled = !hasCover || !title.value.trim() || !(model.cityCode || cityName) ||
                    (privateDinner && (!count || count >= model.capacity))
            }
            function drawCapacity() {
                const sizes = Array.from({length:9}, (_, i) => ({code:i+2, name:words.partySize(i + 2)}))
                capacityBox.replaceChildren(tags(sizes, model.capacity, n => {
                    manualCapacity = true
                    model.capacity = n
                    validate()
                }), limitHint)
            }
            function selectGuests() {
                const s = dinnerSheet(words.inviteFriends)
                const draft = new Set(model.invitedBusinessIDs)
                const apply = nextButton('', () => {
                    model.invitedBusinessIDs = Array.from(draft)
                    if (!manualCapacity) {
                        model.capacity = Math.max(2, draft.size + 1)
                        drawCapacity()
                    }
                    validate()
                    s.close()
                })
                const updateTitle = () => { apply.textContent = words.applyGuests + ' · ' + draft.size }
                if (!people.length) s.body.append(hint(words.addBeforeInvite))
                for (const person of people) {
                    const id = person.businessId
                    const item = button('', () => {
                        if (draft.has(id)) draft.delete(id)
                        else if (draft.size >= 9) return notify(words.noSeats)
                        else draft.add(id)
                        item.setAttribute('aria-pressed',String(draft.has(id)))
                        updateTitle()
                    }, 'row guestOption')
                    item.append(avatar(person,44), label(person.name || words.member,'grow'), box('guestCheck',icon('dinner-check')))
                    item.setAttribute('aria-pressed',String(draft.has(id)))
                    s.body.append(item)
                }
                updateTitle()
                if (people.length) s.footer.append(apply)
            }
            const invites = dinnerField(words.inviteFriends, guestValue, 'dinner-guests', selectGuests)
            const access = tags(choices([['invitation',words.inviteOnly], ['public',words.publicDinner]]), model.accessMode, key => {
                model.accessMode = key
                if (!manualCapacity) {
                    model.capacity = key === 'public' ? 6 : Math.max(2, model.invitedBusinessIDs.length + 1)
                    drawCapacity()
                }
                submit.textContent = key === 'public' ? words.publishDinner : words.sendInvitations
                expand(invites, key === 'invitation')
                validate()
            })
            async function chooseCover() {
                const work = p.workSignal
                const selectedPhoto = await api('cover', {}, p)
                const preview = await resizedJPEG(selectedPhoto, 1440, work)
                if (work.aborted || p.signal.aborted) return
                if (preview.split(',')[1].length > 2097152) throw Error(words.photoTooBig)
                if (previousCover) previousCover.hidden = true
                photo.src = preview
                photo.hidden = false
            }
            const choosePhoto = button('', async () => {
                submit.disabled = true
                remove.disabled = true
                try {
                    await chooseCover()
                } finally {
                    remove.disabled = false
                    showPhoto()
                }
            }, 'photoPrompt stack')
            const remove = iconButton('dinner-delete', words.removePhoto, () => {
                if (previousCover) previousCover.hidden = photo.hidden
                photo.removeAttribute('src')
                photo.hidden = true
                showPhoto()
            }, 'iconButton deleteCover')
            function showPhoto() {
                const filled = !photo.hidden || (previousCover && !previousCover.hidden)
                remove.hidden = !filled
                choosePhoto.classList.toggle('filled', Boolean(filled))
                choosePhoto.setAttribute('aria-label', filled ? words.replacePhoto : words.addCover)
                choosePhoto.replaceChildren()
                if (!filled) choosePhoto.append(icon('dinner-image'), node('strong','',words.addCover))
                validate()
            }
            const cover = section(words.coverPhoto, box('coverPicker', previousCover, photo, choosePhoto, remove))
            cover.firstChild.append(label(' *','accent'))
            const dateValue = label(dinnerDate(start, true))
            const timeValue = label(dinnerTime(start))
            const dateSection = dinnerField(words.dinnerDate, dateValue, 'dinner-date', () => {
                const s = dinnerSheet(words.pickEvening)
                let chosen = dayStart(start)
                const selectedDay = label(dinnerDate(chosen))
                s.body.append(calendar(chosen, value => {
                    chosen = value
                    selectedDay.textContent = dinnerDate(value)
                }, dinnerLocalDate(Date.now(), zone)), box('row pickedDay',icon('dinner-picked-day'),selectedDay))
                s.footer.append(button(words.confirmDate, () => {
                    const day = new Date(chosen)
                    start.setFullYear(day.getFullYear(), day.getMonth(), day.getDate())
                    dateValue.textContent = dinnerDate(start,true)
                    timeValue.textContent = dinnerTime(start)
                    s.close()
                }))
            })
            function localTimeLabel(city) {
                if (zone && city?.city) return words.localTimeIn + city.city
                return words.localTimes
            }
            const timeSection = dinnerField(words.startTime, timeValue, 'dinner-time', () => {
                const s = dinnerSheet(words.setTime)
                const draft = new Date(start)
                s.body.append(timePicker(draft, s))
                s.footer.append(button(words.confirmTime, () => {
                    start.setTime(draft.getTime())
                    timeValue.textContent = dinnerTime(start)
                    s.close()
                }))
            }, localTimeLabel(initialCity))
            function showLocation() {
                const selectedCity = cities.find(item => item.cityCode === model.cityCode)
                const area = selectedCity?.areas?.find(item => item.code === model.areaName)
                const details = [venueName,address,area?.name].filter(Boolean).join(' · ')
                locationRow.replaceChildren(label(details || words.enterDetails))
                locationRow.classList.toggle('muted', !details)
                const location = editing?.city || selectedCity?.city || cityName
                if (location) locationRow.append(label(location,'small muted'))
            }
            function openLocation() {
                const s = dinnerSheet(words.dinnerLocation)
                const venue = field(words.restaurant, venueName, 'text', 120)
                const street = field(words.meetAddress, address, 'text', 300)
                const other = field(words.otherCity, cityName, 'text', 80)
                let cityCode = model.cityCode
                let areaName = model.areaName
                const save = button(words.confirm, () => {
                    venueName = venue.value.trim()
                    address = street.value.trim()
                    cityName = other.value.trim()
                    // 手输已有城市名时沿用同一城市编码，避免提交时的时区与详情不同。
                    const match = cities.find(item => item.city.toLowerCase() === cityName.toLowerCase())
                    if (!cityCode && match) {
                        cityCode = match.cityCode
                        cityName = ''
                    }
                    model.cityCode = cityCode
                    model.areaName = areaName
                    if (!editing) {
                        const city = cities.find(item => item.cityCode === cityCode) || {city:cityName}
                        zone = dinnerZone(city)
                        timeSection.querySelector('.small').textContent = localTimeLabel(city)
                    }
                    showLocation()
                    validate()
                    s.close()
                })
                s.body.append(section(words.restaurant,venue), section(words.meetAddress,street))
                if (!editing) {
                    const cityOptions = box('stack')
                    const areas = box('stack')
                    function drawCities() {
                        const options = cities.map(item => ({code:item.cityCode, name:item.city}))
                        cityOptions.replaceChildren(tags(options, cityCode, key => {
                            if (cityCode !== key) areaName = null
                            cityCode = key
                            other.value = ''
                            drawCities()
                        }))
                        const list = cities.find(item => item.cityCode === cityCode)?.areas || []
                        areas.hidden = !list.length
                        const choices = [{code:null, name:words.anyArea}, ...list]
                        areas.replaceChildren(section(words.diningArea, tags(choices, areaName || null, key => areaName = key)))
                        save.disabled = !cityCode && !other.value.trim()
                    }
                    other.oninput = () => {
                        cityCode = null
                        areaName = null
                        drawCities()
                    }
                    drawCities()
                    s.body.append(section(words.dinnerCity, box('stack',cityOptions,other)),areas)
                }
                s.footer.append(save)
            }
            const unit = {USD:'$', EUR:'€', GBP:'£', CNY:'¥'}[model.currencyCode] || model.currencyCode + ' '
            const budget = label(unit + model.priceMinimum + '–' + model.priceMaximum)
            const budgetSection = dinnerField(words.budgetPerPerson, budget, 'dinner-food', () => {
                const s = dinnerSheet(words.chooseBudget)
                let low = model.priceMinimum
                let high = model.priceMaximum
                s.body.append(priceRange(low, high, (min, max) => {
                    low = min
                    high = max
                }, {unit, min:Math.min(5,low), max:Math.max(200,high)}))
                s.footer.append(button(words.confirmBudget, () => {
                    model.priceMinimum = low
                    model.priceMaximum = high
                    budget.textContent = unit + low + '–' + high
                    s.close()
                }))
            })
            const locationRow = button('', openLocation, 'field row placeField')
            locationRow.setAttribute('aria-haspopup','dialog')
            const place = section(words.dinnerLocation, locationRow)
            place.firstChild.append(label(' ' + words.locationOptional, 'small muted'))
            showLocation()
            title.oninput = validate
            p.footer.replaceChildren(submit)
            p.body.replaceChildren(cover, section(words.nameIt,title))
            if (!editing) p.body.append(invites)
            p.body.append(dateSection,timeSection,place,budgetSection)
            if (editing) {
                p.body.append(hint(words.reconfirmHint))
            } else {
                drawCapacity()
                p.body.append(section(words.whoCanJoin, access), section(words.guestCount, capacityBox))
            }
            showPhoto()
        }
    })
}

function myDinners() {
    const p = dinnerPage(words.myDinners)
    p.right.append(iconButton('dinner-create', words.planWithFriends, () => createDinner(), 'iconButton create'))
    p.body.classList.add('stack','dinnerList')
    const sections = [['upcoming',words.upcoming],['invitations',words.invitations],['past',words.past]]
    const tabs = box('segments')
    const pager = box('dinnerPager')
    const changedCovers = new Set()
    let cards = new Map()
    let snapshot
    let refreshAt = Infinity
    let selected = 0
    function select(index) {
        selected = index
        for (const [i, b] of Array.from(tabs.children).entries()) {
            b.classList.toggle('selected', i === index)
            b.setAttribute('aria-pressed',String(i === index))
        }
    }
    for (const [index, [, title]] of sections.entries()) {
        const segment = button(title, () => {
            select(index)
            pager.scrollTo({left:index * pager.clientWidth,behavior:'smooth'})
        },'')
        segment.append(label('', 'segmentCount'))
        tabs.append(segment)
        pager.append(box('stack'))
    }
    select(selected)
    pager.onscroll = () => {
        if (!pager.clientWidth) return
        const index = Math.round(pager.scrollLeft / pager.clientWidth)
        if (index !== selected && index >= 0 && index < sections.length) select(index)
    }

    function draw(dinners) {
        const nextCards = new Map()
        for (const [index, [key]] of sections.entries()) {
            const list = pager.children[index]
            const rows = []
            const filtered = dinners.filter(d => {
                // 兼容仍将发起的邀请制饭局归在邀请栏的旧服务。
                if (d.viewerIsHost && d.category === 'invitations') return key === 'upcoming'
                return d.category === key
            })
            if (key === 'past') filtered.sort((a, b) => new Date(b.startsAt) - new Date(a.startsAt))
            tabs.children[index].lastElementChild.textContent = filtered.length
            if (!filtered.length) {
                const titles = [words.nextEvening, words.noInvitesYet, words.noHistoryYet]
                const descriptions = [words.exploreTable, words.inviteEmptyHint, words.exploreTable]
                const blank = empty(titles[index], descriptions[index], () => {
                    pop()
                    if (tab !== 0) switchTab(0)
                }, words.findTable)
                blank.prepend(emptyArt(key === 'invitations' ? 'invitation' : 'dinner'))
                rows.push(blank)
            }
            for (const d of filtered) {
                const previous = cards.get(d.id)
                const signature = JSON.stringify(d)
                if (previous?.signature === signature && !changedCovers.has(d.id)) {
                    nextCards.set(d.id, previous)
                    rows.push(previous.button)
                    continue
                }
                const received = !d.viewerIsHost && (d.viewerInvited || d.joinPolicy === 'invite_only')
                let badge = words.matching
                let tone = 'waiting'
                let actionTitle = words.viewDinner
                if (d.viewerIsHost) actionTitle = words.manageDinner
                else if (received) actionTitle = words.viewInvitation
                if (key === 'past') {
                    tone = 'past'
                    badge = {cancelled:words.cancelled, completed:words.completed}[d.status] || words.expiredMeal
                    actionTitle = words.viewDinner
                    if (d.status === 'completed') {
                        tone = 'completed'
                        actionTitle = words.keepInTouch
                    }
                } else if (key === 'invitations' && !d.viewerIsHost) {
                    const declined = d.viewerMembershipStatus === 'rejected'
                    tone = declined ? 'past' : 'invited'
                    badge = declined ? words.declined : words.replyNeeded
                    actionTitle = declined ? words.viewInvitation : words.replyInvite
                } else {
                    if (d.status === 'confirmed' || d.status === 'in_progress') {
                        tone = 'confirmed'
                        badge = d.status === 'confirmed' ? words.confirmed : words.ongoing
                    }
                    if (d.viewerIsHost && d.joinPolicy === 'invite_only' && d.status === 'open') badge = words.pendingReplies
                }
                const b = previous?.button || button('', () => planDetails(d.id), 'myDinner')
                const place = [d.areaName || d.venueName]
                if (received && d.hostName && key !== 'past') place.push(words.hostedBy + d.hostName.split(' ')[0])
                else if (!d.viewerIsHost && d.city && !place.includes(d.city)) place.push(d.city)
                const tagIcon = {invited:'dinner-reply', confirmed:'dinner-confirmed', completed:'dinner-confirmed',
                    waiting:'dinner-awaiting', past:'dinner-awaiting'}[tone]
                const cover = dinnerCover(d, p, b.firstElementChild, changedCovers.has(d.id))
                syncChildren(b, [cover, box('row statusBadge ' + tone, icon(tagIcon,16), label(badge)),
                    box('stack dinnerCopy', heading(d.title),
                        box('row',icon('dinner-list-calendar'),label(dinnerSchedule(d, d.viewerIsHost && key !== 'past'))),
                        box('row muted',icon('dinner-list-location'),label(place.filter(Boolean).join(' · '))),
                        label(actionTitle, 'primary'))])
                rows.push(b)
                nextCards.set(d.id, {signature, button:b})
            }
            syncChildren(list, rows)
        }
        for (const [id, card] of cards) {
            if (!nextCards.has(id)) p.coverObserver?.unobserve(card.button.firstElementChild)
        }
        cards = nextCards
        changedCovers.clear()
        if (!pager.isConnected) p.body.replaceChildren(tabs, pager)
    }
    const refresh = () => load(p, async () => {
        const turn = p.revision
        refreshAt = Infinity
        let dinners
        try {
            dinners = await api('myPlans', {}, p)
        } catch (error) {
            if (turn === p.revision) refreshAt = 0
            throw error
        }
        if (turn !== p.revision || p.signal.aborted) return
        refreshAt = Date.now() + listFreshnessMs
        for (const d of dinners) {
            // 开放中的饭局到点后会自动归入历史，返回时需重新读取分组。
            if (d.status === 'open' && d.category !== 'past') {
                const start = Date.parse(d.startsAt)
                if (start < refreshAt) refreshAt = start
            }
        }
        const updated = JSON.stringify(dinners)
        if (pager.isConnected && updated === snapshot && !changedCovers.size) return
        return () => {
            draw(dinners)
            snapshot = updated
        }
    })
    function invalidate(event) {
        const change = event.detail
        if (change?.action === 'edited' && change.coverChanged !== false) changedCovers.add(change.planId)
        refreshAt = 0
        if (activePage() === p && !backgrounded) refresh()
        else p.revision++
    }
    p.listen('remotePlanChange', invalidate)
    p.listen('plansChanged', invalidate)
    p.listen('profileChanged', invalidate)
    p.listen('chatConnected', event => {
        if (event.detail?.reconnected && refreshAt !== Infinity) invalidate(event)
    })
    p.resume = () => { if (Date.now() >= refreshAt) refresh() }
    p.listen('active', p.resume)
    refresh()
}
function statusTitle(d) {
    const states = {
        expired: words.expiredMeal,
        joinable: words.tableFor + d.capacity + ' · ' + words.seatsAvailable(d.remainingCapacity),
        invitation_pending: words.replyNeeded, invitation_accepted: words.youreIn, invitation_declined: words.declined,
        matching: words.matching, confirmed: words.tableReady, attendance_confirmed: words.attendanceConfirmed,
        checked_in: words.checkedIn, completed: words.completed, cancelled: words.cancelled, open:words.matching,
        host_managing: ({ confirmed:words.confirmed, in_progress:words.ongoing })[d.status] || (d.joinPolicy === 'automatic' ? words.matching : words.pendingReplies)
    }
    return states[d.displayState || d.status] || words.upcomingDinner
}
function icebreakers() {
    const s = dinnerSheet(words.breakIce)
    s.panel.classList.add('iceSheet')
    const questions = [words.iceWeek, words.iceFood]
    let index = 0
    const text = heading(questions[0])
    s.body.append(text)
    s.footer.append(button(words.anotherQuestion, () => {
        index = (index + 1) % questions.length
        text.textContent = questions[index]
    }, 'primary', 'dinner-spark'))
}
function inviteMore(dinner, refresh) {
    const s = dinnerSheet(words.inviteFriends)
    s.panel.classList.add('moreGuests')
    const selected = new Set()
    const reserved = new Set(dinner.users.map(person => person.businessId))
    for (const person of dinner.invitees || []) {
        if (person.status === 'pending' || person.status === 'accepted') reserved.add(person.businessId)
    }
    const remaining = dinner.capacity - reserved.size
    const send = nextButton(words.sendInvitations, async () => {
        s.submitting = true
        s.body.inert = true
        try {
            await api('inviteMore', {id:dinner.id, invitees:Array.from(selected)}, s)
            s.onClose = refresh
            events.dispatchEvent(new CustomEvent('plansChanged', {detail:{planId:dinner.id}}))
            notify(words.invitationSent)
        } finally {
            s.submitting = false
            s.body.inert = false
        }
        s.close()
    })
    send.disabled = true
    s.footer.append(send)
    load(s, async () => {
        const list = await api('invitees', {}, s)
        return () => {
            s.body.replaceChildren()
            if (!list.length) s.body.append(hint(words.addBeforeInvite))
            else if (remaining <= 0) s.body.append(hint(words.noMoreGuests))
            for (const person of list) {
                const id = person.businessId
                const row = button('', () => {
                    if (selected.has(id)) selected.delete(id)
                    else if (selected.size < remaining) selected.add(id)
                    else return notify(words.noSeats)
                    row.setAttribute('aria-pressed', String(selected.has(id)))
                    send.disabled = !selected.size
                }, 'row guestOption')
                row.disabled = reserved.has(id) || remaining <= 0
                row.setAttribute('aria-pressed','false')
                row.append(avatar(person, 44), label(person.name, 'grow'))
                if (reserved.has(id)) {
                    const accepted = dinner.users.some(user => user.businessId === id) ||
                        dinner.invitees?.some(user => user.businessId === id && user.status === 'accepted')
                    row.append(label(accepted ? words.accepted : words.alreadyInvited, 'small'))
                } else row.append(box('guestCheck',icon('dinner-check')))
                s.body.append(row)
            }
        }
    })
}

function dinnerFeedback(dinner, refresh) {
    const s = dinnerSheet(words.reviewDinner)
    s.panel.classList.add('reviewSheet')
    let topic = dinner.feedback?.topic || null
    const comments = field(words.enterDetails, dinner.feedback?.text || '', 'textarea', 1000)
    comments.setAttribute('aria-label', words.reviewText)
    const save = nextButton(words.saveReview, async () => {
        s.submitting = true
        try {
            await api('mealFeedback', {id:dinner.id, topic:topic || 'overall', text:comments.value.trim()}, s)
            s.onClose = refresh
            notify(words.reviewSaved)
        } finally { s.submitting = false }
        s.close()
    })
    comments.oninput = () => save.disabled = !comments.value.trim()
    comments.oninput()
    const options = choices([['overall',words.reviewGeneral], ['restaurant',words.restaurant],
        ['conversation',words.reviewTalk], ['organization',words.reviewOrganisation]])
    s.body.append(tags(options, topic, key => topic = key), section(words.reviewText, comments))
    s.footer.append(save)
}

function mealSummary(p, d, image, portrait) {
    const state = d.displayState
    const host = d.users.find(user => user.isHost)
    const badge = label(statusTitle(d), 'statusBadge ' + state)
    const cover = box('planHero stack mealHero', image, box('shade'), badge, heading(d.title))
    if (host) {
        const link = dinnerProfileLink(host, 'row mealHost')
        link.append(avatar(host, 32, portrait(host)), label(host.name || words.guest))
        if (link.matches('button')) link.setAttribute('aria-label', words.viewPerson(host.name || words.guest))
        cover.append(link)
    }
    // 餐厅和详细地址仅在服务端开放后展示，未成桌时保留区域和城市。
    const area = [d.areaName,d.city].filter(Boolean).join(', ')
    const parts = d.venueDetailsVisible ? [d.venueName, d.address, area] : [area]
    const where = Array.from(new Set(parts.filter(Boolean))).join(' · ')
    const cost = price(d)
    const budget = box('row mealCost', node('strong','',cost || '—'))
    if (cost) budget.append(label(words.perPerson, 'small muted'))
    const schedule = box('stack tight', label(dinnerSchedule(d)))
    if (!dinnerZone(d)) schedule.append(label(words.localTimes, 'small muted'))
    const summary = box('panel stack mealSummary',
        box('row', box('summarySymbol',icon('dinner-location')),label(where || words.restaurantTbd)),
        box('row mealTime', box('summarySymbol',icon('dinner-calendar')),schedule),
        box('divider'), box('row mealStats',
            box('stack tight', label(words.guestsLabel,'small muted'),node('strong','',words.partySize(d.capacity))),
            box('stack tight', label(words.foodBudget,'small muted'),budget)))
    p.body.append(cover, summary)
}

function invitedGuests(p, d, refresh, portrait) {
    const header = box('spread', heading(words.invitedFriends))
    if (d.viewerIsHost && d.canInvite) header.append(button(words.inviteMore, () => inviteMore(d, refresh), 'whiteAction','dinner-plus'))
    const people = new Map()
    for (const person of d.users) {
        if (!person.isHost) people.set(person.businessId, person)
    }
    for (const guest of d.invitees || []) {
        const member = people.get(guest.businessId)
        people.set(guest.businessId, {...member, ...guest})
    }
    const strip = box('guestStrip')
    const states = {pending:words.awaitingReply, accepted:words.accepted, declined:words.declined, cancelled:words.cancelled}
    for (const person of people.values()) {
        const item = dinnerProfileLink(person, 'stack guestPortrait')
        item.append(avatar(person,44,portrait(person)))
        let status = ''
        if (d.viewerIsHost) {
            status = states[person.status] || words.accepted
            if (person.attendanceConfirmedAt) status = words.confirmed
            if (person.checkedInAt) status = words.checkedIn
            if (d.status === 'cancelled') status = words.cancelled
            item.append(label(status, 'small muted'))
        }
        item.setAttribute('aria-label', [person.name || words.guest, status].filter(Boolean).join(', '))
        strip.append(item)
    }
    if (people.size || (d.viewerIsHost && d.canInvite)) p.body.append(header, strip)
}

function tableMembers(p, d, portrait) {
    const finished = d.displayState === 'completed'
    const again = []
    const list = box('stack tableMembers')
    const members = [...d.users].sort((a,b) => Number(b.isViewer) - Number(a.isViewer))
    for (const person of members) {
        if (finished && (person.isViewer || person.relationship === 'unavailable')) continue
        const row = box('row mealGuest')
        const profile = dinnerProfileLink(person, 'row grow')
        const name = person.isViewer ? words.you : person.name || words.guest
        const identity = box('stack tight',label(name))
        if (d.viewerIsHost && !finished && !person.isViewer) {
            let reply = words.accepted
            if (person.attendanceConfirmedAt) reply = words.attendanceConfirmed
            if (person.checkedInAt) reply = words.checkedIn
            identity.append(label(reply,'small muted'))
        }
        profile.append(avatar(person, finished ? 56 : 44, portrait(person)), identity)
        row.append(profile)
        if (person.relationship === 'friend' && !person.isViewer) {
            again.push(person)
            row.append(button(words.tableChat, () => chatPage(person),'primary smallAction','dinner-chat'))
        } else if (!person.isViewer && ['incoming_request','outgoing_request','none'].includes(person.relationship)) {
            const incoming = person.relationship === 'incoming_request'
            const pending = person.relationship === 'outgoing_request'
            const add = button(incoming ? words.accept : words.tableAdd, async () => {
                await api(incoming ? 'accept' : 'add', {id:person.businessId}, p)
                add.disabled = true
                if (!incoming) add.replaceChildren(icon('dinner-sent'), label(words.tableSent))
                events.dispatchEvent(new CustomEvent('friendsChanged', {detail:{reloadChats:true}}))
            }, 'whiteAction', incoming ? 'check' : 'dinner-plus')
            if (pending) {
                add.disabled = true
                add.replaceChildren(icon('dinner-sent'), label(words.tableSent))
            }
            row.append(add)
        }
        list.append(row)
    }
    list.classList.toggle('pastTable',finished)
    p.body.append(heading(finished ? words.afterDinner : words.yourTable + d.capacity + words.peopleSuffix),list)
    if (finished) p.footer.append(button(words.newDinnerTogether, () => createDinner(again)))
}

function planDetails(id) {
    const p = dinnerPage(words.yourDinner)
    p.body.classList.add('stack', 'planDetail')
    p.enableScrollBack?.()
    let busy = false
    let clock
    let refreshAt = Infinity
    let coverChanged = false
    let portraits = new Map()
    let previousState
    let feedbackPending = false
    let current
    let ring

    async function mutate(method) {
        if (busy || activePage() !== p) throw Error('cancelled')
        busy = true
        p.locked = true
        p.footer.inert = true
        p.right.inert = true
        p.body.inert = true
        try {
            // 作废按钮按下前发出的读请求，防止旧详情覆盖本次操作。
            p.revision++
            await api(method, {id}, p)
            events.dispatchEvent(new CustomEvent('plansChanged', {detail:{planId:id}}))
            await refresh(true)
        } catch (error) {
            if (!p.signal.aborted) {
                notify(errorText(error))
                await refresh(true)
            }
            throw error
        } finally {
            busy = false
            p.locked = false
            p.footer.inert = false
            p.right.inert = false
            p.body.inert = false
            if (!refreshAt && activePage() === p && !backgrounded) refresh()
        }
    }

    function menu(d) {
        const s = dinnerSheet(d.canCancelDinner ? words.manageMeal : words.moreOptions)
        if (d.canCancelDinner) {
            s.footer.append(button(words.cancelMeal, () => {
                s.onClose = () => {
                    if (!current?.canCancelDinner) return notify(words.mealChanged)
                    const dialog = confirmAction(words.cancelDinner, words.cancelNamedDinner(current.title),
                        words.cancelMeal, () => mutate('cancelMeal'), 'cancel')
                    dialog.footer.lastChild.textContent = words.keepMeal
                    dialog.panel.classList.add('cancelHosted')
                }
                s.close()
            },'plumAction'))
            return
        }
        if (d.displayState === 'completed') {
            s.body.append(listButton(words.reviewDinner, () => {
                s.onClose = () => dinnerFeedback(d, refresh)
                s.close()
            }, 'chat'))
        }
        if (!d.viewerIsHost) {
            s.body.append(listButton(words.reportProblem, () => {
                s.onClose = () => report('reportPlan', id, d.title)
                s.close()
            },'flag'))
        }
        s.body.append(listButton(words.needHelp, () => { s.onClose = safety; s.close() },'shield'))
    }

    function confirmJoin(d) {
        const s = dinnerSheet(words.confirmSeat)
        s.body.classList.add('joinSummary')
        s.body.append(heading([d.areaName, d.city].filter(Boolean).join(', ')),
            hint(dinnerSchedule(d)))
        if (!dinnerZone(d)) s.body.append(hint(words.localTimes))
        if (price(d)) s.body.append(hint(price(d) + ' ' + words.perPerson))
        s.body.append(hint(words.freeJoin))
        s.footer.append(button(words.confirmSpot, async () => {
            if (!current?.canJoin || d.version !== current.version) {
                s.close()
                return notify(words.mealChanged)
            }
            s.submitting = true
            try {
                await mutate('join')
            } finally { s.submitting = false }
            s.close()
        }))
    }

    function offerFeedback() {
        if (!feedbackPending || modals.childElementCount || activePage() !== p || document.hidden) return
        feedbackPending = false
        if (current?.displayState === 'completed' && !current.feedback) dinnerFeedback(current, refresh)
    }

    function scheduleRefresh() {
        clearTimeout(clock)
        if (activePage() !== p || backgrounded || !Number.isFinite(refreshAt)) return
        clock = setTimeout(() => refresh(), Math.max(0, refreshAt - Date.now()))
    }

    function draw(d) {
        const state = d.displayState
        const previousCover = p.body.querySelector('.mealHero > .dinnerCover')
        const image = dinnerCover(d, p, previousCover, coverChanged)
        coverChanged = false
        // Host 可能同时出现在标题和席位中，每个位置都要保留独立的图片节点。
        const previousPhotos = portraits
        portraits = new Map()
        function portrait(person) {
            const id = person.businessId
            if (!id) return
            const url = person.avatarUrl || person.avatarURL
            let photo = previousPhotos.get(id)?.pop()
            if (photo) updateRemoteImage(photo, url)
            else photo = remote(url, 'portrait')
            if (!portraits.has(id)) portraits.set(id, [])
            portraits.get(id).push(photo)
            return photo
        }
        current = d
        ring?.release()
        ring = null
        p.right.replaceChildren()
        p.footer.replaceChildren()
        p.body.replaceChildren()
        const host = d.viewerIsHost && state !== 'completed'
        const invitation = state === 'invitation_pending' || state === 'invitation_declined'
        const joinable = state === 'joinable'
        p.body.classList.toggle('privateMeal', host || invitation)
        p.body.classList.toggle('finishedMeal', state === 'completed')
        let title = words.yourDinner
        if (joinable) title = words.dinnerDetails
        else if (host || invitation) title = words.dinnerWithFriends
        p.bar.querySelector('h1').textContent = title
        if (d.canCancelDinner || !host || d.status === 'in_progress') {
            p.right.append(iconButton('dinner-more', d.canCancelDinner ? words.manageMeal : words.moreOptions, () => menu(d)))
        }
        if (state === 'completed' && previousState && previousState !== state) feedbackPending = true
        previousState = state
        mealSummary(p, d, image, portrait)
        if (state === 'completed') {
            tableMembers(p, d, portrait)
            offerFeedback()
            return
        }
        if (state === 'cancelled' || state === 'expired') {
            if (host) invitedGuests(p,d,refresh,portrait)
            if (state === 'expired') p.body.append(hint(words.expiredReason))
            return
        }
        if (joinable || state === 'matching' || state === 'invitation_accepted') {
            if (joinable) p.body.append(heading(words.whosJoining))
            ring = seatRing(d, d.users.map(portrait))
            p.body.append(ring)
            if (joinable) {
                const join = button(words.joinDinner, () => confirmJoin(d))
                join.disabled = !d.canJoin
                p.footer.append(join)
            }
        }
        if (invitation) {
            invitedGuests(p,d,refresh,portrait)
            if (state === 'invitation_pending') {
                const accept = button(words.acceptInvitation, () => mutate('join'))
                accept.disabled = !d.canJoin
                p.footer.append(accept, button(words.declineInvitation, () => mutate('leave'),'plumAction'))
            }
            return
        }
        if (host) {
            if (d.status === 'open') invitedGuests(p,d,refresh,portrait)
            if (d.canEdit) {
                const edit = button(words.editMeal, () => createDinner(null,d))
                if (d.status === 'open') p.footer.append(edit)
                else p.body.append(edit)
            }
            if (d.canMarkRestaurantBooked) p.body.append(button(words.markBooked, () => mutate('book'),'outline'))
            if (d.restaurantBookedAt) p.body.append(hint(words.booked))
        }
        if (['confirmed','in_progress'].includes(d.status)) {
            tableMembers(p,d,portrait)
            if (state === 'confirmed') {
                const attend = button(words.confirmAttendance, () => mutate('attendance'))
                attend.disabled = !d.canConfirmAttendance
                p.footer.append(attend)
            } else if (state === 'attendance_confirmed' || (host && !d.viewerCheckedInAt)) {
                const checkIn = button(words.atRestaurant, () => mutate('checkIn'))
                checkIn.disabled = !d.canCheckIn
                p.footer.append(checkIn)
                if (!d.canCheckIn) {
                    p.footer.prepend(label(d.allMembersAttendanceConfirmed ? words.checkInWindow : words.waitingGuests,'small center muted'))
                }
            }
        }
        if (state === 'checked_in' || (host && d.viewerCheckedInAt)) {
            p.footer.append(button(words.openIcebreakers, icebreakers),
                button(words.endDinner, () => {
                    if (!d.canFinish) return notify(words.hostOnly)
                    confirmAction(words.finishQuestion, d.title, words.endDinner, () => mutate('finish'))
                }, 'outline'))
        }
        if (d.canCancelMembership) {
            p.footer.append(button(words.cancelSeat, () => {
                const dialog = confirmAction(words.cancelDinner, words.cancelSeatDetails(dinnerDate(d.startsAt, false, dinnerZone(d))),
                    words.cancelSeat, async () => {
                        await mutate('leave')
                        dialog.onClose = () => {
                            pop()
                            notify(words.seatReleased)
                        }
                    }, 'cancel')
                dialog.footer.lastChild.textContent = words.keepSeat
            }, 'plumAction releaseSeat'))
        }
    }

    function refresh(afterAction = false) {
        if ((busy && !afterAction) || p.signal.aborted) return
        return load(p, async () => {
            const revision = p.revision
            clearTimeout(clock)
            refreshAt = Infinity
            try {
                const dinner = await api('plan', {id}, p)
                if (revision !== p.revision || p.signal.aborted) return
                // 每次成功读取都重设下一次检查时间，即使本次无需绘制。
                if (dinner.displayState !== 'expired' && ['open','confirmed','in_progress'].includes(dinner.status)) {
                    const leadTime = dinner.status === 'open' ? 0 : 1800000
                    const wait = Date.parse(dinner.startsAt) - leadTime - Date.now()
                    const interval = chatState?.ready ? 60000 : 15000
                    refreshAt = Date.now() + (wait > 0 ? Math.min(wait + 1000, interval) : interval)
                }
                scheduleRefresh()
                if (!coverChanged && JSON.stringify(current) === JSON.stringify(dinner)) return
                return () => {
                    const changed = previousState && previousState !== dinner.displayState
                    draw(dinner)
                    if (changed) requestAnimationFrame(() => { if (current === dinner) p.body.scrollTop = 0 })
                }
            } catch (error) {
                if (p.revision === revision && !p.signal.aborted) {
                    // 详情可能已经没有访问权限，失败时不能继续展示旧地址和操作。
                    current = null
                    portraits.clear()
                    ring?.release()
                    p.coverObserver?.disconnect()
                    p.body.replaceChildren()
                    p.footer.replaceChildren()
                    p.right.replaceChildren()
                }
                throw error
            }
        })
    }
    function invalidate() {
        refreshAt = 0
        if (activePage() === p && !backgrounded && !busy) refresh()
        else p.revision++
    }
    function planChanged(event) {
        if (event.detail?.planId !== id) return
        // 当前详情内的操作在提交或关闭面板后自行刷新。
        if (event.type === 'plansChanged' && activePage() === p) return
        if (event.detail.action === 'edited' && event.detail.coverChanged !== false) coverChanged = true
        invalidate()
    }
    p.listen('plansChanged', planChanged)
    p.listen('remotePlanChange', planChanged)
    p.listen('active', invalidate)
    p.listen('chatConnected', event => {
        if (event.detail?.reconnected && !event.detail.resumed) invalidate()
    })
    p.listen('friendsChanged', invalidate)
    p.listen('profileChanged', event => {
        if (current?.users.some(person => person.businessId === event.detail) ||
            current?.invitees?.some(person => person.businessId === event.detail)) invalidate()
    })
    p.listen('modalClosed', offerFeedback)
    p.onInterrupt = () => clearTimeout(clock)
    p.signal.addEventListener('abort', () => {
        clearTimeout(clock)
        ring?.release()
    })
    p.resume = () => {
        if (Date.now() >= refreshAt) refresh()
        else scheduleRefresh()
        offerFeedback()
    }
    refresh()
}

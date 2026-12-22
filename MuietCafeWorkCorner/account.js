'use strict'

function documentPage(name) {
    if (name === 'community') return communityPage()

    const template = document.getElementById(`policy-${name}-${appLanguage}`)
    const content = template.content.cloneNode(true)
    const p = page(content.querySelector('h2').textContent)
    p.body.classList.add('stack', 'guidelines', 'policyDocument')
    p.body.append(content)

    const contents = node('details', 'policyContents')
    contents.append(node('summary', '', words.policyContents))
    const sections = p.body.querySelectorAll('.policySection')
    for (const section of sections) {
        const title = section.querySelector('h2').textContent
        contents.append(button(title, () => {
            contents.open = false
            section.scrollIntoView({block: 'start'})
        }, 'policyJump'))
    }
    p.body.insertBefore(contents, sections[0])

    for (const link of p.body.querySelectorAll('a')) {
        link.onclick = event => {
            event.preventDefault()
            if (link.getAttribute('href') === '#privacy') {
                runAction(link, () => documentPage('privacy'))
                return
            }
            if (link.protocol !== 'mailto:') return
            runAction(link, async () => {
                const subject = new URL(link.href).searchParams.get('subject') || ''
                const opened = await nativeCall('policyMail', {subject})
                if (!opened) notify(words.policyMailUnavailable)
            })
        }
    }
    if (name === 'terms') {
        p.body.append(button(words.privacyPolicy, () => documentPage('privacy'), 'plain'))
    }
    return p
}
function communityPage() {
    const content = communityGuidelines
    const p = page(content.title)
    p.body.classList.add('stack', 'guidelines')
    const summary = box('panel stack', heading(words.summary))
    for (const item of content.summary) {
        summary.append(box('row', label('✓', 'accent'), hint(item)))
    }
    p.body.append(icon('shield', 44), label(content.eyebrow, 'eyebrow'),
        heading(content.title), hint(content.introduction), summary)
    for (const part of content.sections) {
        p.body.append(box('stack policySection', heading(part.title), ...part.paragraphs.map(hint)))
    }
    return p
}
function agreement(text, owner) {
    let accepted = false
    let feedback
    const check = box('agreementMark', icon('check', 15))
    const row = box('agreement', check, text)
    row.setAttribute('role', 'checkbox')
    row.setAttribute('aria-checked', 'false')
    row.tabIndex = 0

    // 登录按钮保留点击能力，未同意时只提示协议行，不能进入授权或邮箱流程。
    function canContinue() {
        if (owner.locked) return false
        if (accepted) return true
        feedback?.cancel()
        row.setAttribute('aria-invalid', 'true')
        row.focus({preventScroll:true})
        if (matchMedia('(prefers-reduced-motion: reduce)').matches) {
            feedback = row.animate({backgroundColor:['#ff8cb83d', 'transparent']}, 450)
        } else {
            const transform = [0, -6, 6, -4, 4, -2, 2, 0].map(x => `translateX(${x}px)`)
            feedback = row.animate({transform}, 350)
        }
        return false
    }
    row.onclick = e => {
        feedback?.cancel()
        if (e.target.closest('button, a') || owner.locked) return
        accepted = !accepted
        row.removeAttribute('aria-invalid')
        row.setAttribute('aria-checked', String(accepted))
    }
    row.onkeydown = e => {
        if (e.key === ' ' && e.target === row) { e.preventDefault(); row.click() }
    }
    owner.onInterrupt = () => feedback?.cancel()
    owner.signal.addEventListener('abort', owner.onInterrupt)
    return {row, canContinue}
}
function welcome() {
    const p = page('', true)
    p.body.classList.add('welcome')
    const ink = box('scrapInk', box('doodles'))
    if (appLanguage !== 'en') ink.append(label(words.together, 'scrapCaption'))
    const collage = box('scrap', box('print first'), box('print second'), box('print third'), ink)
    collage.setAttribute('aria-hidden', 'true')
    const title = heading('')
    title.append(label(words.welcomeTitle.trimEnd()), label(words.welcomeAccent, 'accent'))
    const terms = label(words.agreePrefix)
    function link(title, documentName) {
        const item = node('a','textLink',title)
        item.href = '#'
        item.onclick = event => {
            event.preventDefault()
            runAction(item, () => documentPage(documentName))
        }
        return item
    }
    terms.append(link(words.userAgreement,'terms'), words.agreeAnd, link(words.privacyPolicy,'privacy'), appLanguage === 'zh-Hans' ? '。' : '.')
    const consent = agreement(terms, p)
    const email = button(words.useEmail, () => {
        if (consent.canContinue()) emailEntry()
    }, 'primary', 'email')
    const actions = [email]
    if (session.appleEnabled) {
        const apple = button(words.useApple, async () => {
            if (!consent.canContinue()) return
            p.locked = true
            email.disabled = true
            try {
                await handleLogin(await api('appleLogin', {}, p))
            } finally {
                p.locked = false
                email.disabled = false
            }
        }, 'primary apple', 'apple')
        actions.unshift(apple)
        p.body.classList.add('withApple')
    }
    p.body.append(label('Mivya', 'brand appBrand'), collage, title)
    p.footer.classList.add('welcomeActions')
    p.footer.append(consent.row, ...actions)
}

function authPage(title, intro = '') {
    const p = page('')
    p.body.classList.add('stack', 'auth')
    p.body.append(heading(title))
    if (intro) p.body.append(hint(intro))
    return p
}

function authAlert() {
    const alert = node('p', 'authAlert')
    alert.setAttribute('role', 'alert')
    return alert
}

function emailEntry() {
    const p = authPage(words.yourEmail)
    p.body.classList.add('emailEntry')
    const email = field(words.emailExample, '', 'email', 254)
    email.autocomplete = 'email'
    email.autocapitalize = 'none'
    const alert = authAlert()
    const send = nextButton(words.next, async () => {
        const address = email.value.trim().toLowerCase()
        if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(address)) {
            alert.textContent = words.invalidEmail
            return
        }
        email.readOnly = true
        alert.textContent = ''
        try {
            const delivery = await api('emailCode', { email: address }, p)
            verification(address, delivery)
        } catch (error) {
            if (p.signal.aborted) return
            if (error.code === 'code_cooldown' && error.expiresInSeconds) verification(address, error)
            else alert.textContent = errorText(error)
        } finally {
            email.readOnly = false
        }
    })
    email.oninput = () => {
        send.disabled = !email.value.trim()
        alert.textContent = ''
    }
    email.oninput()
    email.onkeydown = e => { if (e.key === 'Enter' && !e.isComposing && e.keyCode !== 229) send.click() }
    p.body.append(section(words.emailAddress, email), alert)
    p.footer.append(send)
}

function verification(email, delivery) {
    const p = authPage(words.verifyEmail, words.enterCodeFor + email)
    p.body.classList.add('verification')
    p.body.prepend(box('authMark', icon('email', 36)))
    const alert = authAlert()
    const input = field(words.codeHint, '', 'text', 6)
    input.inputMode = 'numeric'
    input.autocomplete = 'one-time-code'
    input.classList.add('otp')
    let until = 0
    let expires = 0
    function applyDelivery(result) {
        until = Date.now() + result.retryAfterSeconds * 1000
        expires = result.expiresInSeconds ? Date.now() + result.expiresInSeconds * 1000 : 0
        alert.textContent = ''
        input.value = ''
    }
    function tick() {
        const left = Math.max(0, Math.ceil((until - Date.now()) / 1000))
        if (expires && Date.now() >= expires && !p.locked) {
            expires = 0
            input.value = ''
            alert.textContent = words.codeExpired
        }
        input.readOnly = p.locked === true
        submit.disabled = !!p.locked || input.value.length !== 6
        resend.disabled = !!p.locked || left > 0
        resend.textContent = left ? words.resendIn + left + words.secondsUnit : words.resend
    }
    const submit = nextButton(words.verifyContinue, async () => {
        tick()
        if (submit.disabled) return
        p.locked = true
        alert.textContent = ''
        tick()
        try {
            const result = await api('emailLogin', { email, code: input.value }, p)
            input.value = ''
            await handleLogin(result)
        } catch (error) {
            if (p.signal.aborted) return
            alert.textContent = errorText(error)
            if (['code_invalid', 'code_expired', 'code_attempts_exceeded'].includes(error.code)) {
                input.value = ''
                if (error.code !== 'code_invalid') expires = 0
            }
        } finally {
            p.locked = false
            tick()
        }
    })
    const resend = button(words.resend, async () => {
        if (p.locked || until > Date.now()) return
        p.locked = true
        tick()
        try {
            applyDelivery(await api('emailCode', { email }, p))
            notify(words.useLatestCode)
        } catch (error) {
            if (error.retryAfterSeconds) until = Date.now() + error.retryAfterSeconds * 1000
            alert.textContent = errorText(error)
        } finally {
            p.locked = false
            tick()
        }
    }, 'plain small')
    input.oninput = event => {
        if (event.isComposing) return
        const digits = input.value.replace(/\D/g, '').slice(0, 6)
        if (digits !== input.value) input.value = digits
        alert.textContent = ''
        tick()
    }
    applyDelivery(delivery)
    let timer
    function startCountdown() {
        if (activePage() !== p || backgrounded) return
        clearInterval(timer)
        tick()
        timer = setInterval(tick, 1000)
    }
    p.onInterrupt = () => clearInterval(timer)
    p.resume = startCountdown
    p.listen('active', startCountdown)
    p.signal.addEventListener('abort', p.onInterrupt)
    startCountdown()
    input.onkeydown = e => { if (e.key === 'Enter' && !e.isComposing && e.keyCode !== 229) submit.click() }
    p.footer.append(submit)
    p.body.append(section(words.verificationCode, input), alert, resend,
        button(words.changeEmail, () => pop(), 'plain small'))
}

// 草稿只存于本机钥匙串，临时注册凭证绝不作为会话令牌发送。
let registration = null
let draftWrites = Promise.resolve()
function saveRegistration() {
    const draft = registration ? JSON.stringify(registration) : ''
    draftWrites = draftWrites.then(() => nativeCall('saveDraft', { draft })).catch(() => {
        notify(words.draftFailed)
    })
    return draftWrites
}

async function readRegistration() {
    const stored = await nativeCall('loadDraft')
    if (!stored) return null
    try {
        const draft = JSON.parse(stored)
        if (draft.keepUntil > Date.now() && draft.draftKey && draft.model?.basics) return draft
    } catch {
        // 无法读取的旧草稿不能影响后续登录。
    }
    await nativeCall('saveDraft', { draft: '' })
    return null
}

async function handleLogin(result) {
    if (result.user) {
        registration = null
        await saveRegistration()
        enter(result.user)
        return
    }
    beginRegistration(result)
}

function beginRegistration(identity) {
    let previous = null
    if (registration?.draftKey === identity.draftKey && registration.keepUntil > Date.now()) {
        previous = registration
    }
    registration = {
        draftKey: identity.draftKey,
        registrationToken: identity.registrationToken,
        expiresAt: Date.now() + (identity.expiresInSeconds || 0) * 1000,
        keepUntil: Date.now() + 7 * 86400000,
        stage: previous?.stage || 'basics',
        model: previous?.model || {
            basics: { name: identity.suggestedName || '', birthDate: '', interestCodes: [] },
            foodRestrictionCodes: [], languageCodes: []
        }
    }
    saveRegistration()
    reset(false)
    basics()
}

async function pauseRegistration() {
    const p = activePage()
    p.locked = true
    p.body.inert = true
    registration.expiresAt = 0
    registration.registrationToken = null
    await saveRegistration()
    if (accessToken) await endSession()
    else signOut()
}

function rememberStep(stage) {
    registration.stage = stage
    saveRegistration()
}

function basics() {
    const p = page('')
    const resumeAt = registration.stage
    p.body.classList.add('basics')
    p.left.append(iconButton('back', words.switchAccount, () => {
        if (!p.locked) return pauseRegistration()
    }, 'back'))
    p.resume = () => rememberStep('basics')
    p.body.classList.add('stack', 'auth')
    const model = registration.model.basics
    const name = field(words.yourName, model.name, 'text', 50)
    name.autocomplete = 'nickname'
    const birthday = button(words.selectBirthday, () => {
        const initial = model.birthDate ? new Date(model.birthDate + 'T12:00:00') : null
        birthPicker(initial, value => {
            const date = new Date(value)
            model.birthDate = [date.getFullYear(), String(date.getMonth()+1).padStart(2,'0'), String(date.getDate()).padStart(2,'0')].join('-')
            showBirthday()
            validate()
            saveRegistration()
        })
    }, 'field row', 'calendar')
    function showBirthday() {
        const display = model.birthDate ? formatDate(model.birthDate + 'T12:00:00', {dateStyle:'long'}) : words.selectBirthday
        birthday.replaceChildren(icon('calendar', 24),
            box('stack tight grow', label(display), label(words.adultsOnly, 'small muted')), icon('next', 17))
    }
    showBirthday()
    const submit = nextButton(words.next, () => preferences(true))
    function validate() {
        submit.disabled = !name.value.trim() || !model.birthDate
    }
    name.oninput = () => {
        model.name = name.value
        validate()
        saveRegistration()
    }
    load(p, async () => {
        const interests = await api('interests', {}, p)
        return () => {
            model.interestCodes = model.interestCodes.filter(code => interests.some(item => item.code === code))
            const count = label(model.interestCodes.length + '/5', 'accent')
            const options = tags(interests, model.interestCodes, codes => {
                model.interestCodes = codes
                count.textContent = codes.length + '/5'
                saveRegistration()
            }, { multiple: true, maximum: 5 })
            // 收起时继续显示已选的兴趣，恢复草稿后不会误以为选择丢失。
            const more = button(words.showInterests, () => {
                const collapsed = options.classList.toggle('compactTags')
                more.firstChild.textContent = collapsed ? words.showInterests : words.lessInterests
                more.setAttribute('aria-expanded', String(!collapsed))
            }, 'plain small showInterests')
            more.setAttribute('aria-expanded', 'false')
            options.classList.add('compactTags')
            validate()
            p.body.replaceChildren(heading(words.aboutYou),
                section('👋 ' + words.displayName, name), section('🎂 ' + words.birthDate, birthday),
                box('spread', heading('✨ ' + words.interests), count), options)
            if (interests.length > 8) p.body.append(more)
            p.footer.replaceChildren(submit)
            if (resumeAt !== 'basics' && !submit.disabled) preferences(true, resumeAt)
            else rememberStep('basics')
        }
    })
}

function preferences(initial = false, resumeAt = '') {
    const p = page(initial ? '' : words.dinnerPreferences)
    p.body.classList.add('stack')
    if (initial) {
        p.resume = () => rememberStep('preferences')
        if (resumeAt !== 'rules') rememberStep('preferences')
    }
    load(p, async () => {
        const [catalog, model, interests] = await Promise.all([
            api('catalog', {}, p),
            initial ? registration.model : api('preferences', {}, p),
            initial ? [] : api('interests', {}, p)
        ])
        return () => {
            p.body.replaceChildren()
            p.body.classList.add('preferences')
            p.body.append(heading(words.yourEvening),
                hint(words.preferencesIntro))
            const groups = [
                [words.mealBudget,'mealPriceCode',catalog.mealPricePreferences],
                [words.diet,'dietaryCode',catalog.dietaryPreferences],
                [words.foodsAvoided,'foodRestrictionCodes',catalog.foodRestrictions],
                [words.languages,'languageCodes',catalog.languages],
                [words.socialEnergy,'socialCode',catalog.socialPreferences]
            ]
            if (!initial) groups.splice(4,0,[words.interests,'interestCodes',interests])
            const captions = {
                mealPriceCode:words.budgetHelp,
                dietaryCode:words.chooseOne,
                foodRestrictionCodes: words.optionalSeveral,
                languageCodes:words.languageHelp,
                socialCode:words.socialHelp,
                interestCodes:words.interestHelp
            }
            const notes = field(words.allergyPlaceholder, model.foodRestrictionNotes || '', 'textarea', 300)
            const count = hint('')
            function updateCount() {
                count.textContent = words.notesHelp(notes.value.length)
            }
            notes.oninput = () => {
                model.foodRestrictionNotes = notes.value
                if (initial) saveRegistration()
                updateCount()
            }
            updateCount()
            const restrictionsNote = box('stack',section(words.allergies, notes), count,
                hint(words.allergyWarning))
            const interestCount = label('', 'accent')
            const save = nextButton(initial ? words.next : words.savePreferences, async () => {
                model.foodRestrictionNotes = notes.value.trim() || null
                if (initial) return registrationRules()
                await api('updatePreferences', model, p)
                events.dispatchEvent(new Event('preferencesChanged'))
                pop()
            })
            function validate() {
                interestCount.textContent = (model.interestCodes?.length || 0) + '/5'
                save.disabled = !model.mealPriceCode || !model.dietaryCode || !model.socialCode ||
                    !model.languageCodes.length ||
                    (model.interestCodes?.length || 0) > 5
            }
            for (const [title, key, options] of groups) {
                const multiple = key.endsWith('Codes')
                if (initial) {
                    const available = new Set(options.map(option => option.code))
                    if (multiple) model[key] = model[key].filter(code => available.has(code))
                    else if (!available.has(model[key])) model[key] = null
                }
                const requiredMessage = key === 'languageCodes' ? words.requireLanguage : ''
                const group = tags(options, model[key], value => {
                    model[key] = value
                    if (initial) saveRegistration()
                    validate()
                }, {multiple, requiredMessage, maximum: key === 'interestCodes' ? 5 : Infinity})
                const block = section(title, group, captions[key])
                if (key === 'interestCodes') {
                    block.firstChild.append(interestCount)
                    block.firstChild.classList.add('spread')
                }
                p.body.append(block)
                if (key === 'foodRestrictionCodes') p.body.append(restrictionsNote)
                if (key !== 'dietaryCode') p.body.append(box('divider'))
            }
            p.footer.replaceChildren(save)
            if (!initial) p.body.append(label(words.preferenceChanges,'small center muted'))
            validate()
            if (!initial) return
            if (resumeAt === 'rules' && !save.disabled) registrationRules()
            else if (resumeAt === 'rules') rememberStep('preferences')
        }
    })
}

function registrationRules() {
    const p = page(words.community)
    p.body.classList.add('stack', 'registrationRules')
    rememberStep('rules')
    for (const [art, title, explanation] of communityGuidelines.rules) {
        const image = box('ruleArt ' + art)
        image.setAttribute('aria-hidden', 'true')
        p.body.append(box('row ruleCard', image, box('grow', node('h3', '', title), hint(explanation))))
    }
    const details = button(words.readRules, () => documentPage('community'), 'plain small')
    const alert = authAlert()
    const title = accessToken ? words.agreeFinish : words.agreeCreate
    const submit = nextButton(title, async () => {
        if (p.locked) return
        p.locked = true
        details.disabled = true
        alert.textContent = ''
        submit.textContent = words.saving
        try {
            // 只有此处的明确操作会提交同意记录。返回、恢复和阅读文档均不视为同意。
            const profile = {
                ...registration.model, rulesAccepted: true, rulesVersion: communityGuidelines.version
            }
            if (accessToken) {
                const user = await api('completeProfile', profile, p)
                await handleLogin({ user })
            } else if (registration.expiresAt <= Date.now()) {
                throw authenticationError('registration_expired')
            } else {
                const result = await api('register', { registrationToken: registration.registrationToken, model: profile }, p)
                await handleLogin(result)
            }
        } catch (error) {
            if (p.signal.aborted) return
            if (error.code === 'registration_expired' || error.code === 'identity_conflict') {
                await pauseRegistration()
                notify(errorText(error))
                return
            }
            alert.textContent = errorText(error)
            alert.scrollIntoView({ block: 'nearest' })
        } finally {
            p.locked = false
            details.disabled = false
            submit.textContent = title
        }
    })
    p.body.append(details, alert)
    p.footer.append(submit)
}

'use strict'

function section(title, content, note = '') {
    return box('stack section', heading(title), note ? hint(note) : null, content)
}
function tags(options, value, change, { multiple = false, maximum = Infinity, any = '', requiredMessage = '' } = {}) {
    const group = box('chips')
    let selected = new Set(multiple ? value : [value])
    function draw() {
        const items = any ? [{ code: null, name: any }, ...options] : options
        group.replaceChildren(...items.map(option => {
            const code = option.code
            const checked = code == null && multiple ? !selected.size : selected.has(code)
            const b = button(option.name, () => {
                if (multiple) {
                    if (code == null) selected.clear()
                    else if (selected.has(code)) {
                        if (selected.size === 1 && requiredMessage) return notify(requiredMessage)
                        selected.delete(code)
                    }
                    else if (selected.size < maximum) selected.add(code)
                    else return notify(words.chooseUpTo(maximum))
                } else selected = new Set([code])
                draw()
                change(multiple ? Array.from(selected).sort() : code)
            }, 'chip')
            b.setAttribute('aria-pressed', String(checked))
            if (option.iconUrl) b.prepend(remote(option.iconUrl, 'icon'))
            if (checked) {
                const check = icon('check', 14)
                check.classList.add('check')
                b.append(check)
            }
            return b
        }))
    }
    draw()
    return group
}
function choices(values) {
    return values.map(([code, name]) => ({ code, name }))
}

// 展开高度由实际内容计算，连续切换从当前帧继续。
function expand(el, show, animated = true) {
    if (!animated) { el.hidden = !show; return }
    const height = el.getBoundingClientRect().height
    const opacity = el.hidden ? 0 : getComputedStyle(el).opacity
    el.getAnimations().forEach(a => a.cancel())
    el.hidden = false
    el.style.overflow = 'hidden'
    const animation = el.animate([
        { height: height + 'px', opacity, transform: height ? 'none' : 'translateY(-6px) scale(.98)' },
        { height: (show ? el.scrollHeight : 0) + 'px', opacity: show ? 1 : 0, transform: show ? 'none' : 'translateY(-6px) scale(.98)' }
    ], { duration: show ? 340 : 240, easing: show ? 'cubic-bezier(.24,.86,.32,1.04)' : 'ease-in' })
    animation.onfinish = () => {
        el.hidden = !show
        el.style.overflow = ''
    }
}
function formatDate(date, options) {
    return new Date(date).toLocaleString(appLocale, options)
}
function dayStart(date) {
    const local = new Date(date)
    return local.setHours(0, 0, 0, 0)
}
function calendar(selected, change, earliest = Date.now()) {
    let chosen = dayStart(selected || earliest)
    const first = new Date(chosen)
    first.setDate(1)
    const root = box('calendar stack')
    function draw() {
        const year = first.getFullYear()
        const month = first.getMonth()
        const minimum = dayStart(earliest)
        const prev = iconButton('dinner-prev-month', words.previousMonth, () => { first.setMonth(month - 1); draw() })
        prev.disabled = first.getTime() <= minimum
        const next = iconButton('dinner-next-month', words.nextMonth, () => { first.setMonth(month + 1); draw() })
        const grid = box('days')
        for (let i = 0; i < 7; i++) {
            // 该周从周日开始，和下面使用的 getDay() 对齐。
            const weekday = formatDate(new Date(2023, 0, 1 + i), { weekday: 'narrow' })
            grid.append(label(weekday.toLocaleUpperCase(appLocale), 'muted small'))
        }
        for (let i = 0; i < first.getDay(); i++) grid.append(label(''))
        const count = new Date(year, month + 1, 0).getDate()
        for (let i = 1; i <= count; i++) {
            const date = new Date(year, month, i).getTime()
            const b = button(String(i), () => { chosen = date; change(date); draw() }, '')
            b.classList.toggle('selected', date === chosen)
            b.classList.toggle('today', date === minimum)
            b.disabled = date < minimum
            grid.append(b)
        }
        const dateText = formatDate(chosen, { dateStyle: 'medium' })
        root.replaceChildren(box('spread', prev, label(formatDate(first, { month: 'long', year: 'numeric' })), next),
            grid, hint(words.selected + dateText))
    }
    draw()
    return root
}
function priceRange(low, high, onChange, { min = 5, max = 200, step = 5, unit = '$' } = {}) {
    const labels = [label(''), label('')]
    const amount = label('', 'budgetTotal')
    const thumbs = [box('thumb'), box('thumb')]
    const fill = box('fill')
    const rail = box('rail', box('track'), fill, ...thumbs)
    const values = [low, high]
    const percent = value => (value - min) / (max - min) * 100
    function draw() {
        for (let i = 0; i <= 1; i++) {
            labels[i].textContent = unit + values[i]
            thumbs[i].style.left = percent(values[i]) + '%'
            thumbs[i].setAttribute('aria-valuenow', values[i])
        }
        amount.textContent = unit + values[0] + '–' + values[1]
        fill.style.left = percent(values[0]) + '%'
        fill.style.width = percent(values[1]) - percent(values[0]) + '%'
    }
    function update(i, value) {
        const snapped = min + Math.round((value - min) / step) * step
        if (i === 0) values[0] = Math.max(min, Math.min(values[1] - step, snapped))
        else values[1] = Math.min(max, Math.max(values[0] + step, snapped))
        draw()
        onChange(...values)
    }
    thumbs.forEach((thumb, index) => {
        thumb.setAttribute('role', 'slider')
        thumb.setAttribute('aria-label', index ? words.maximum : words.minimum)
        thumb.setAttribute('aria-valuemin', min)
        thumb.setAttribute('aria-valuemax', max)
        thumb.tabIndex = 0
        thumb.onkeydown = e => {
            if (e.key === 'ArrowRight') update(index, values[index] + step)
            if (e.key === 'ArrowLeft') update(index, values[index] - step)
        }
    })
    // 两端共用同一触摸区域，端点等距时按第一次移动的方向决定。
    rail.onpointerdown = start => {
        const rect = rail.getBoundingClientRect()
        if (!rect.width) return
        const x = (start.clientX - rect.left) / rect.width * 100
        const a = Math.abs(x - percent(values[0]))
        const b = Math.abs(x - percent(values[1]))
        let index = Math.abs(a - b) < .1 ? null : Number(a > b)
        const original = [...values]
        trackPointer(rail, start, event => {
            const distance = event.clientX - start.clientX
            if (index === null) {
                if (!distance) return
                index = Number(distance > 0)
            }
            update(index, original[index] + distance / rect.width * (max - min))
        }, up => {
            if (up || (original[0] === values[0] && original[1] === values[1])) return
            // 捕获丢失或中途切页时撤销预览，避免半次拖动被提交。
            values[0] = original[0]
            values[1] = original[1]
            draw()
            onChange(...values)
        })
    }
    draw()
    const bounds = box('row budgetBounds',
        box('stack tight grow', label(words.minimum, 'small muted'), labels[0]),
        box('stack tight grow', label(words.maximum, 'small muted'), labels[1]))
    return box('stack rangePicker', box('row', amount, label(words.eachPerson, 'muted')), bounds,
        rail, box('spread small muted', label(unit + min), label(unit + max)))
}
function birthPicker(value, change) {
    const s = sheet(words.yourBirthday, words.birthdayPrivacy)
    const today = new Date()
    const oldest = new Date(today.getFullYear() - 120, today.getMonth(), today.getDate())
    const latest = new Date(today.getFullYear() - 18, today.getMonth(), today.getDate())
    const initial = value ? new Date(value) : latest
    let year = initial.getFullYear()
    let month = initial.getMonth()
    let day = initial.getDate()
    let offset = Math.floor((latest.getFullYear() - year) / 12) * 12
    let stage = 0
    function draw() {
        const tabs = [words.year,words.month,words.day].map((text, i) => button(text, () => { stage = i; draw() }, 'chip grow' + (i === stage ? ' selected' : '')))
        const grid = box('birthGrid')
        s.body.replaceChildren(box('row', ...tabs))
        if (stage === 0) {
            const older = iconButton('back',words.previousYears, () => { offset += 12; draw() })
            const newer = iconButton('next',words.nextYears, () => { offset -= 12; draw() })
            older.disabled = latest.getFullYear() - offset - 12 < oldest.getFullYear()
            newer.disabled = !offset
            s.body.append(box('spread', older, label(year), newer))
            for (let i = 0; i < 12; i++) {
                const y = latest.getFullYear() - offset - i
                if (y < oldest.getFullYear()) break
                grid.append(button(String(y), () => { year = y; draw() }, y === year ? 'selected' : ''))
            }
        } else if (stage === 1) {
            for (let m = 0; m < 12; m++) {
                const b = button(formatDate(new Date(year,m,1), { month: 'short' }), () => { month = m; draw() }, month === m ? 'selected' : '')
                b.disabled = new Date(year,m,1) > latest || new Date(year,m+1,0) < oldest
                grid.append(b)
            }
        } else {
            grid.className = 'days'
            const count = new Date(year,month+1,0).getDate()
            day = Math.min(count, day)
            for (let d = 1; d <= count; d++) {
                const b = button(String(d), () => { day = d; draw() }, day === d ? 'selected' : '')
                b.disabled = new Date(year,month,d) < oldest || new Date(year,month,d) > latest
                grid.append(b)
            }
        }
        s.body.append(grid)
        const date = new Date(year,month,day)
        const save = button([words.nextMonthStep,words.nextDayStep,words.confirm][stage], () => {
            if (stage < 2) { stage++; draw(); return }
            change(date.getTime())
            s.close()
        })
        save.disabled = stage === 2 && (date < oldest || date > latest)
        s.footer.replaceChildren(save, button(words.cancel, () => s.close(), 'plain'))
    }
    draw()
}

// 表单只在确认时读取草稿，滚轮每一列的中心行代表当前选项。
function timePicker(date, owner) {
    const preview = heading(dinnerTime(date))
    const picker = box('row timePicker')
    const hour = date.getHours()
    const values = [hour % 12 || 12, date.getMinutes(), Number(hour >= 12)]
    const periods = [0, 12].map(h => {
        const time = new Date(2026, 0, 1, h)
        return new Intl.DateTimeFormat(appLocale, {hour:'numeric', hour12:true})
            .formatToParts(time).find(part => part.type === 'dayPeriod')?.value
    })
    const columns = [
        {title:words.hour, options:Array.from({length:12}, (_, i) => i + 1)},
        {title:words.minutes, options:Array.from({length:60}, (_, i) => i)},
        {title:words.timePeriod, options:[0, 1]}
    ]
    for (const [column, {title, options}] of columns.entries()) {
        const wheel = box('wheel')
        wheel.setAttribute('aria-label', title)
        function select(index) {
            if (index < 0 || index >= options.length || values[column] === options[index]) return
            values[column] = options[index]
            for (const [i, item] of Array.from(wheel.children).entries()) {
                item.setAttribute('aria-pressed', String(i === index))
            }
            date.setHours(values[0] % 12 + 12 * values[2], values[1], 0, 0)
            preview.textContent = dinnerTime(date)
        }
        for (const [index, number] of options.entries()) {
            let title = String(number)
            if (column === 1) title = title.padStart(2, '0')
            if (column === 2) title = periods[number]
            const option = button(title, () => {
                wheel.scrollTop = index * 44
                select(index)
            }, '')
            option.setAttribute('aria-pressed', String(values[column] === number))
            wheel.append(option)
        }
        picker.append(box('stack tight grow', label(title, 'small muted'), wheel))
        const layout = new ResizeObserver(() => {
            if (!wheel.clientHeight) return
            layout.disconnect()
            wheel.scrollTop = options.indexOf(values[column]) * 44
            wheel.onscroll = () => select(Math.round(wheel.scrollTop / 44))
        })
        layout.observe(wheel)
        owner.signal.addEventListener('abort', () => layout.disconnect())
    }
    return box('stack timeChoice', preview, picker)
}

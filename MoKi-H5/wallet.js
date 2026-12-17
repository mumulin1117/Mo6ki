'use strict'

let availableProducts = new Set()

async function walletAction(method, params, owner) {
    if (method === 'gifts') {
        const catalog = await http('gifts', 'GET', undefined, owner)
        for (const gift of catalog.gifts) {
            gift.imageURL = gift.imageUrl
            gift.name = giftName(gift.name)
        }
        return catalog
    }
    if (method === 'coins') {
        const overview = await http('coins', 'GET', undefined, owner)
        availableProducts = new Set(overview.purchaseOptions.map(option => option.code))
        return {balance:overview.balanceCoins, purchaseOptions:overview.purchaseOptions}
    }

    // 购买锁覆盖挂单查询、下单、系统支付、验单和结单，切后台不释放。
    if (session.buying) throw Error(words.busy)
    const product = params.product
    const account = session.user.businessId
    const token = accessToken
    const work = owner?.workSignal
    session.buying = true
    try {
        if (!availableProducts.has(product)) throw Error(words.packageUnavailable)
        // 已付款但上次验单中断时沿用原订单，绝不再次向 Apple 发起扣款。
        let proof = await nativeCall('pendingPurchase', {product, account})
        if (!proof) {
            if (work?.aborted || backgrounded || token !== accessToken) throw Error('cancelled')
            const order = await http('coins/purchase-orders', 'POST', {productId:product})
            if (order.productId !== product || token !== accessToken) throw Error(words.invalidRequest)
            // 套餐可能在面板打开后调整。新订单数量不一致时，付款前请用户重新选择。
            if (order.amountCoins !== params.amountCoins) throw Error(words.packageChanged)
            if (work?.aborted || backgrounded) throw Error('cancelled')
            proof = await nativeCall('buy', {product, account, orderId:order.orderId})
        }
        if (token !== accessToken) throw Error('cancelled')
        const result = await http(`coins/purchase-orders/${encodeURIComponent(proof.orderId)}/complete`, 'POST', {
            appleTransactionId:proof.appleTransactionId, receiptData:proof.receiptData
        })
        if (token !== accessToken || !result.verified || result.creditedCoins <= 0 ||
            result.appleTransactionId !== proof.appleTransactionId) {
            throw Error(words.purchaseFailed)
        }
        await nativeCall('finishPurchase', {product, account, transaction:proof.appleTransactionId})
        return result
    } finally {
        if (token === accessToken) receiveMoKiEvent({event:'purchaseEnded'})
    }
}


'use strict'

const communityGuidelines = {
    version: '2026-12-16',
    rules: [
        ['kindness', words.kindness, words.kindnessText],
        ['respect', words.respect, words.respectText],
        ['safety', words.safety, words.safetyText],
        ['privacy', words.protectPrivacy, words.protectPrivacyText],
        ['attendance', words.attendance, words.attendanceText]
    ],
    title: words.guidelines,
    eyebrow: words.guidelinesEyebrow,
    introduction: words.guidelinesIntro,
    summary: [
        words.summaryRespect,
        words.summaryHonesty,
        words.summarySafety,
        words.summaryReport
    ],
    sections: [
        {
            title: words.respectTitle,
            paragraphs: [
                words.respectConduct,
                words.respectChoice,
                words.respectInclusion
            ]
        },
        {
            title: words.authenticityTitle,
            paragraphs: [
                words.authenticIdentity,
                words.authenticPlans
            ]
        },
        {
            title: words.meetupsTitle,
            paragraphs: [
                words.meetupPlaces,
                words.meetupTravel,
                words.meetupBoundaries
            ]
        },
        {
            title: words.contentTitle,
            paragraphs: [
                words.contentSafety,
                words.contentSpam,
                words.contentRights
            ]
        },
        {
            title: words.privacyTitle,
            paragraphs: [
                words.privacyPersonal,
                words.privacyOthers
            ]
        },
        {
            title: words.giftsTitle,
            paragraphs: [
                words.giftsOptional,
                words.giftsRestrictions
            ]
        },
        {
            title: words.reportsTitle,
            paragraphs: [
                words.reportsDetails,
                words.blockDetails
            ]
        },
        {
            title: words.reviewTitle,
            paragraphs: [
                words.reviewContext,
                words.reviewActions,
                words.appeals
            ]
        },
        {
            title: words.changesTitle,
            paragraphs: [
                words.changesInfo,
                words.urgentSafety
            ]
        }
    ]
}

// Random prompt ideas for the Prompt Builder's dice button. Each one is a starting line the person finishes in their own words.
import Foundation

enum PromptIdeas {
    static let all: [String] = [
        "Write a warm thank-you message to a customer who just placed their first order.",
        "Explain how compound interest works to a 12-year-old, with one everyday example.",
        "Give me 10 name ideas for a premium gifting brand, with a one-line reason for each.",
        "Plan a 3-day trip to Jaipur for two people who love food and old buildings.",
        "Rewrite this paragraph so it is shorter, clearer and friendlier: ",
        "Make a simple weekly meal plan for a busy family, with a shopping list.",
        "Draft a polite follow-up email to someone who has not replied in a week.",
        "Suggest 5 social media post ideas for a small business that sells handmade gifts.",
        "Summarise the key points of this text in five bullets: ",
        "Create a 30-minute morning routine that fits before work.",
        "Write a product description for a gift box in three tones: warm, premium and playful.",
        "Help me prepare for a job interview: ask me five questions, one at a time.",
        "Turn these rough notes into a clear meeting summary with action items: ",
        "Give me a simple step-by-step plan to learn basic Spanish in 30 days.",
        "Write a short, funny birthday wish for a close friend who loves cricket.",
        "List the pros and cons of working from home versus the office, in a table.",
        "Brainstorm 10 ways to make a small shop stand out on a busy street.",
        "Write a clear, calm reply to a customer who is upset about a late delivery.",
        "Explain the difference between a loan and an investment in plain words.",
        "Create a checklist for launching a new product next month.",
        "Write a 60-second speech to welcome guests at a family wedding.",
        "Suggest a name, tagline and three colours for a new neighbourhood bakery.",
        "Give me a quick workout I can do at home in 20 minutes with no equipment.",
        "Write a LinkedIn post about what I learned from my last project: ",
        "Compare two options and tell me which is better and why: ",
        "Make a study plan for a two-week exam preparation, with daily goals.",
        "Draft a simple agreement between two partners starting a small business. Keep it plain.",
        "Describe a peaceful scene at sunrise by the sea, in four sentences.",
        "Write five subject lines for an email announcing a festive sale.",
        "Teach me one new thing today about how the stock market works.",
        "Create a friendly onboarding message for a new team member.",
        "Suggest 8 thoughtful gift ideas under 2,000 rupees for a colleague.",
        "Translate this into simple Hindi and keep the tone polite: ",
        "Write a short story about a lighthouse keeper who finds a message in a bottle.",
        "Help me say no to a request politely without losing the relationship.",
        "Turn this idea into a one-page plan with goals, steps and risks: ",
        "Give me 10 interview questions to ask a candidate for a sales role.",
        "Write a clean, short bio for my website. I am an entrepreneur and advisor.",
        "Suggest a weekend schedule that balances rest, family and one small project.",
        "Explain this in simple words and give one example: ",
    ]

    /// A random idea that differs from the one before it.
    static func next(avoiding last: String) -> String {
        let pool = all.filter { $0 != last }
        return pool.randomElement() ?? all[0]
    }
}

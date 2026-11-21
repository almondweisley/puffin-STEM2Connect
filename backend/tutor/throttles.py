from rest_framework.throttling import UserRateThrottle


class AskBurstThrottle(UserRateThrottle):
    scope = "ask_burst"


class AskDailyThrottle(UserRateThrottle):
    scope = "ask_daily"
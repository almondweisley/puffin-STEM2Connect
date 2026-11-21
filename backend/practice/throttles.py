from rest_framework.throttling import UserRateThrottle


class PracticeBurstThrottle(UserRateThrottle):
    scope = "practice_burst"


class PracticeDailyThrottle(UserRateThrottle):
    scope = "practice_daily"
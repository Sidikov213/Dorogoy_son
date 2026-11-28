from datetime import UTC, datetime

import pytest

from app.domain.rules import days_to_mask, mask_to_days, next_monday, next_occurrence, split, zone

MSK = zone("Europe/Moscow")


def test_split_parts_always_sum_to_amount():
    for amount in range(1, 100_000, 37):
        s = split(amount)
        assert s.store + s.shelter + s.service == amount


def test_split_50_rub():
    s = split(5_000)
    assert (s.store, s.shelter, s.service) == (750, 2_975, 1_275)


def test_days_mask_roundtrip():
    assert mask_to_days(days_to_mask([1, 3, 5])) == [1, 3, 5]
    with pytest.raises(ValueError):
        days_to_mask([0])


def test_next_occurrence_weekdays_from_friday_evening_moscow():
    fri_22_msk = datetime(2026, 11, 27, 19, 0, tzinfo=UTC)
    nxt = next_occurrence(7, 30, days_to_mask([1, 2, 3, 4, 5]), fri_22_msk, MSK)
    assert nxt == datetime(2026, 11, 30, 4, 30, tzinfo=UTC)  # пн 07:30 MSK


def test_next_occurrence_one_shot_tomorrow_and_today():
    fri_22_msk = datetime(2026, 11, 27, 19, 0, tzinfo=UTC)
    assert next_occurrence(7, 0, 0, fri_22_msk, MSK) == datetime(2026, 11, 28, 4, 0, tzinfo=UTC)
    assert next_occurrence(23, 15, 0, fri_22_msk, MSK) == datetime(2026, 11, 27, 20, 15, tzinfo=UTC)


def test_next_occurrence_exact_moment_takes_next():
    fri_22_msk = datetime(2026, 11, 27, 19, 0, tzinfo=UTC)
    assert next_occurrence(22, 0, days_to_mask([5]), fri_22_msk, MSK) == datetime(2026, 12, 4, 19, 0, tzinfo=UTC)


def test_next_occurrence_other_timezone():
    vladivostok = zone("Asia/Vladivostok")  # UTC+10
    now = datetime(2026, 11, 27, 19, 0, tzinfo=UTC)  # 05:00 субботы во Владивостоке
    assert next_occurrence(7, 0, 0, now, vladivostok) == datetime(2026, 11, 27, 21, 0, tzinfo=UTC)


def test_next_monday():
    mon = datetime(2026, 11, 30, 7, 0, tzinfo=UTC)
    assert next_monday(mon, MSK) == datetime(2026, 12, 6, 21, 0, tzinfo=UTC)  # следующий пн 00:00 MSK
    sun = datetime(2026, 12, 6, 20, 0, tzinfo=UTC)  # вс 23:00 MSK
    assert next_monday(sun, MSK) == datetime(2026, 12, 6, 21, 0, tzinfo=UTC)


def test_unknown_zone():
    with pytest.raises(ValueError):
        zone("Mars/Olympus")


def test_prod_refuses_default_secrets():
    from app.config import Settings

    with pytest.raises(RuntimeError, match="DS_JWT_SECRET"):
        Settings(env="prod").check_for_prod()
    ok = Settings(
        env="prod",
        jwt_secret="x" * 40,
        payments_webhook_secret="y" * 40,
        telegram_bot_token="1:abc",
        database_url="postgresql+asyncpg://u:p@db/ds",
    )
    ok.check_for_prod()

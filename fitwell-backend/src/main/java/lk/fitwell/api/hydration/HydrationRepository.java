package lk.fitwell.api.hydration;

import lk.fitwell.api.common.OwnedRepository;

import java.time.Instant;
import java.util.List;

public interface HydrationRepository extends OwnedRepository<HydrationRecord> {

    List<HydrationRecord> findByUserIdOrderByLoggedAtDesc(Long userId);

    List<HydrationRecord> findByUserIdAndLoggedAtBetweenOrderByLoggedAtDesc(Long userId, Instant from, Instant to);
}

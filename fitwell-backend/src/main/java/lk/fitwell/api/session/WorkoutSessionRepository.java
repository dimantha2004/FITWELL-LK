package lk.fitwell.api.session;

import lk.fitwell.api.common.OwnedRepository;

import java.time.Instant;
import java.util.List;

public interface WorkoutSessionRepository extends OwnedRepository<WorkoutSession> {

    List<WorkoutSession> findByUserIdOrderByPerformedAtDesc(Long userId);

    List<WorkoutSession> findByUserIdAndPerformedAtBetweenOrderByPerformedAtDesc(Long userId, Instant from, Instant to);
}

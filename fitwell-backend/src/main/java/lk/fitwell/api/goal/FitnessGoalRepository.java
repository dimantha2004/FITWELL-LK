package lk.fitwell.api.goal;

import lk.fitwell.api.common.OwnedRepository;

import java.util.List;

public interface FitnessGoalRepository extends OwnedRepository<FitnessGoal> {
    List<FitnessGoal> findByUserIdOrderByTargetDateAsc(Long userId);
}

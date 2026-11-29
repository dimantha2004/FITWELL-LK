package lk.fitwell.api.goal;

import lk.fitwell.api.common.OwnedCrudService;
import lk.fitwell.api.goal.FitnessGoalDtos.GoalRequest;
import lk.fitwell.api.goal.FitnessGoalDtos.GoalResponse;
import lk.fitwell.api.user.UserRepository;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.util.List;

@Service
public class FitnessGoalService extends OwnedCrudService<FitnessGoal, GoalRequest, GoalResponse> {

    private final FitnessGoalRepository goals;

    public FitnessGoalService(FitnessGoalRepository goals, UserRepository users) {
        super(goals, users, FitnessGoal::new, "goal");
        this.goals = goals;
    }

    @Transactional(readOnly = true)
    public List<GoalResponse> list(Long userId) {
        return goals.findByUserIdOrderByTargetDateAsc(userId).stream().map(this::toResponse).toList();
    }

    @Override
    protected void apply(FitnessGoal g, GoalRequest r, Long userId) {
        g.setTitle(r.title().trim());
        g.setGoalType(r.goalType());
        g.setTargetValue(r.targetValue());
        g.setCurrentValue(r.currentValue());
        g.setUnit(r.unit().trim());
        g.setStartDate(r.startDate());
        g.setTargetDate(r.targetDate());
    }

    @Override
    protected GoalResponse toResponse(FitnessGoal g) {
        return new GoalResponse(g.getId(), g.getTitle(), g.getGoalType(), g.getTargetValue(), g.getCurrentValue(),
                g.getUnit(), g.getStartDate(), g.getTargetDate(), g.getCreatedAt(), g.getUpdatedAt());
    }
}

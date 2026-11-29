package lk.fitwell.api.session;

import lk.fitwell.api.common.OwnedCrudService;
import lk.fitwell.api.plan.WorkoutPlan;
import lk.fitwell.api.plan.WorkoutPlanRepository;
import lk.fitwell.api.session.WorkoutSessionDtos.SessionRequest;
import lk.fitwell.api.session.WorkoutSessionDtos.SessionResponse;
import lk.fitwell.api.user.UserRepository;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.Instant;
import java.util.List;

@Service
public class WorkoutSessionService extends OwnedCrudService<WorkoutSession, SessionRequest, SessionResponse> {

    private final WorkoutSessionRepository sessions;
    private final WorkoutPlanRepository plans;

    public WorkoutSessionService(WorkoutSessionRepository sessions, WorkoutPlanRepository plans, UserRepository users) {
        super(sessions, users, WorkoutSession::new, "workout session");
        this.sessions = sessions;
        this.plans = plans;
    }

    @Transactional(readOnly = true)
    public List<SessionResponse> list(Long userId, Instant from, Instant to) {
        List<WorkoutSession> found = (from == null && to == null)
                ? sessions.findByUserIdOrderByPerformedAtDesc(userId)
                : sessions.findByUserIdAndPerformedAtBetweenOrderByPerformedAtDesc(userId,
                        from == null ? Instant.EPOCH : from, to == null ? Instant.now().plusSeconds(86_400) : to);
        return found.stream().map(this::toResponse).toList();
    }

    @Override
    protected void apply(WorkoutSession s, SessionRequest r, Long userId) {
        // A plan that was deleted (possibly on another device) is simply unlinked instead of failing the sync.
        WorkoutPlan plan = r.planId() == null ? null : plans.findByIdAndUserId(r.planId(), userId).orElse(null);
        s.setPlan(plan);
        s.setWorkoutType(r.workoutType());
        s.setDurationMinutes(r.durationMinutes());
        s.setCalories(r.calories());
        s.setPerformedAt(r.performedAt());
        s.setNotes(r.notes());
    }

    @Override
    protected SessionResponse toResponse(WorkoutSession s) {
        WorkoutPlan p = s.getPlan();
        return new SessionResponse(s.getId(), p == null ? null : p.getId(), p == null ? null : p.getName(),
                s.getWorkoutType(), s.getDurationMinutes(), s.getCalories(), s.getPerformedAt(), s.getNotes(),
                s.getCreatedAt(), s.getUpdatedAt());
    }
}

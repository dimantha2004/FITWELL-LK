package lk.fitwell.api.session;

import jakarta.persistence.*;
import lk.fitwell.api.common.OwnedEntity;
import lk.fitwell.api.plan.WorkoutPlan;

import java.time.Instant;

/** A completed workout. Optionally linked to the plan it followed. */
@Entity
@Table(name = "workout_sessions")
public class WorkoutSession extends OwnedEntity {

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "plan_id")
    private WorkoutPlan plan;

    @Column(name = "workout_type", nullable = false, length = 30)
    private String workoutType;

    @Column(name = "duration_minutes", nullable = false)
    private int durationMinutes;

    private Integer calories;

    @Column(name = "performed_at", nullable = false)
    private Instant performedAt;

    @Column(length = 500)
    private String notes;

    public WorkoutPlan getPlan() { return plan; }
    public void setPlan(WorkoutPlan plan) { this.plan = plan; }
    public String getWorkoutType() { return workoutType; }
    public void setWorkoutType(String workoutType) { this.workoutType = workoutType; }
    public int getDurationMinutes() { return durationMinutes; }
    public void setDurationMinutes(int durationMinutes) { this.durationMinutes = durationMinutes; }
    public Integer getCalories() { return calories; }
    public void setCalories(Integer calories) { this.calories = calories; }
    public Instant getPerformedAt() { return performedAt; }
    public void setPerformedAt(Instant performedAt) { this.performedAt = performedAt; }
    public String getNotes() { return notes; }
    public void setNotes(String notes) { this.notes = notes; }
}

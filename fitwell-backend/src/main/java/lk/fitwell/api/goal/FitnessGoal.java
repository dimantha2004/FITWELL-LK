package lk.fitwell.api.goal;

import jakarta.persistence.*;
import lk.fitwell.api.common.OwnedEntity;

import java.time.LocalDate;

/**
 * A fitness goal. For SESSIONS, ACTIVE_MINUTES, HYDRATION_DAYS and WEIGHT goals the app
 * calculates progress from the user's logged data; currentValue is the manual progress
 * used by CUSTOM goals.
 */
@Entity
@Table(name = "fitness_goals")
public class FitnessGoal extends OwnedEntity {

    @Column(nullable = false, length = 100)
    private String title;

    @Column(name = "goal_type", nullable = false, length = 30)
    private String goalType;

    @Column(name = "target_value", nullable = false)
    private double targetValue;

    @Column(name = "current_value", nullable = false)
    private double currentValue;

    @Column(nullable = false, length = 20)
    private String unit;

    @Column(name = "start_date", nullable = false)
    private LocalDate startDate;

    @Column(name = "target_date", nullable = false)
    private LocalDate targetDate;

    public String getTitle() { return title; }
    public void setTitle(String title) { this.title = title; }
    public String getGoalType() { return goalType; }
    public void setGoalType(String goalType) { this.goalType = goalType; }
    public double getTargetValue() { return targetValue; }
    public void setTargetValue(double targetValue) { this.targetValue = targetValue; }
    public double getCurrentValue() { return currentValue; }
    public void setCurrentValue(double currentValue) { this.currentValue = currentValue; }
    public String getUnit() { return unit; }
    public void setUnit(String unit) { this.unit = unit; }
    public LocalDate getStartDate() { return startDate; }
    public void setStartDate(LocalDate startDate) { this.startDate = startDate; }
    public LocalDate getTargetDate() { return targetDate; }
    public void setTargetDate(LocalDate targetDate) { this.targetDate = targetDate; }
}

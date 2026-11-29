package lk.fitwell.api.session;

import jakarta.validation.constraints.*;
import lk.fitwell.api.common.SyncRequest;
import lk.fitwell.api.plan.WorkoutPlanDtos;

import java.time.Instant;

public final class WorkoutSessionDtos {
    private WorkoutSessionDtos() {}

    public record SessionRequest(
            @Size(max = 36) String id,
            @Size(max = 36) String planId,
            @NotBlank @Pattern(regexp = WorkoutPlanDtos.CATEGORIES, message = "Unknown workout type") String workoutType,
            @Min(value = 1, message = "Duration must be at least 1 minute") @Max(value = 600, message = "Duration cannot exceed 600 minutes") int durationMinutes,
            @Min(value = 0, message = "Calories cannot be negative") @Max(value = 5000, message = "Calories cannot exceed 5000") Integer calories,
            @NotNull(message = "Workout date is required") Instant performedAt,
            @Size(max = 500, message = "Notes are too long") String notes,
            Instant updatedAt) implements SyncRequest {}

    public record SessionResponse(String id, String planId, String planName, String workoutType, int durationMinutes,
                                  Integer calories, Instant performedAt, String notes,
                                  Instant createdAt, Instant updatedAt) {}
}

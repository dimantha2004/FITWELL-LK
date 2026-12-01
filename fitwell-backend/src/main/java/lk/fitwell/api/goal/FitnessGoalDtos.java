package lk.fitwell.api.goal;

import jakarta.validation.constraints.*;
import lk.fitwell.api.common.SyncRequest;

import java.time.Instant;
import java.time.LocalDate;

public final class FitnessGoalDtos {
    private FitnessGoalDtos() {}

    public record GoalRequest(
            @Size(max = 36) String id,
            @NotBlank(message = "Title is required") @Size(max = 100, message = "Title is too long") String title,
            @NotBlank @Pattern(regexp = "SESSIONS|ACTIVE_MINUTES|HYDRATION_DAYS|WEIGHT|CUSTOM", message = "Unknown goal type") String goalType,
            @Positive(message = "Target must be greater than zero") @Max(value = 100000, message = "Target is too large") double targetValue,
            @PositiveOrZero(message = "Progress cannot be negative") double currentValue,
            @NotBlank(message = "Unit is required") @Size(max = 20) String unit,
            @NotNull(message = "Start date is required") LocalDate startDate,
            @NotNull(message = "Target date is required") LocalDate targetDate,
            Instant updatedAt) implements SyncRequest {

        @AssertTrue(message = "Target date must be on or after the start date")
        public boolean isDateRangeValid() {
            return startDate == null || targetDate == null || !targetDate.isBefore(startDate);
        }

        @AssertTrue(message = "Target weight must be between 20 and 400 kg")
        public boolean isTargetWeightValid() {
            return !"WEIGHT".equals(goalType) || (targetValue >= 20 && targetValue <= 400);
        }
    }

    public record GoalResponse(String id, String title, String goalType, double targetValue, double currentValue,
                               String unit, LocalDate startDate, LocalDate targetDate,
                               Instant createdAt, Instant updatedAt) {}
}

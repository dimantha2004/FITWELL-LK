package lk.fitwell.api.wellness;

import jakarta.validation.constraints.*;
import lk.fitwell.api.common.SyncRequest;

import java.time.Instant;
import java.time.LocalDate;

public final class WellnessDtos {
    private WellnessDtos() {}

    public record WellnessRequest(
            @Size(max = 36) String id,
            @NotNull(message = "Date is required") LocalDate entryDate,
            @DecimalMin(value = "20", message = "Weight must be at least 20 kg") @DecimalMax(value = "400", message = "Weight cannot exceed 400 kg") Double weightKg,
            @DecimalMin(value = "0", message = "Sleep cannot be negative") @DecimalMax(value = "24", message = "Sleep cannot exceed 24 hours") Double sleepHours,
            @Min(value = 1, message = "Mood must be 1-5") @Max(value = 5, message = "Mood must be 1-5") int mood,
            @Size(max = 1000, message = "Notes are too long") String notes,
            Instant updatedAt) implements SyncRequest {}

    public record WellnessResponse(String id, LocalDate entryDate, Double weightKg, Double sleepHours, int mood,
                                   String notes, Instant createdAt, Instant updatedAt) {}
}

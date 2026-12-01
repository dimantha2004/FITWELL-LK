package lk.fitwell.api.hydration;

import jakarta.validation.constraints.*;
import lk.fitwell.api.common.SyncRequest;

import java.time.Instant;

public final class HydrationDtos {
    private HydrationDtos() {}

    public record HydrationRequest(
            @Size(max = 36) String id,
            @Min(value = 50, message = "Amount must be at least 50 ml") @Max(value = 3000, message = "Amount cannot exceed 3000 ml") int amountMl,
            @NotBlank @Pattern(regexp = "WATER|TEA|COFFEE|JUICE|MILK|THAMBILI|KENDA|OTHER", message = "Unknown drink type") String drinkType,
            @NotNull(message = "Time is required") Instant loggedAt,
            Instant updatedAt) implements SyncRequest {}

    public record HydrationResponse(String id, int amountMl, String drinkType, Instant loggedAt,
                                    Instant createdAt, Instant updatedAt) {}
}

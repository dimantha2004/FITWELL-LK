package lk.fitwell.api.hydration;

import lk.fitwell.api.common.OwnedCrudService;
import lk.fitwell.api.hydration.HydrationDtos.HydrationRequest;
import lk.fitwell.api.hydration.HydrationDtos.HydrationResponse;
import lk.fitwell.api.user.UserRepository;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.Instant;
import java.util.List;

@Service
public class HydrationService extends OwnedCrudService<HydrationRecord, HydrationRequest, HydrationResponse> {

    private final HydrationRepository records;

    public HydrationService(HydrationRepository records, UserRepository users) {
        super(records, users, HydrationRecord::new, "hydration record");
        this.records = records;
    }

    @Transactional(readOnly = true)
    public List<HydrationResponse> list(Long userId, Instant from, Instant to) {
        List<HydrationRecord> found = (from == null && to == null)
                ? records.findByUserIdOrderByLoggedAtDesc(userId)
                : records.findByUserIdAndLoggedAtBetweenOrderByLoggedAtDesc(userId,
                        from == null ? Instant.EPOCH : from, to == null ? Instant.now().plusSeconds(86_400) : to);
        return found.stream().map(this::toResponse).toList();
    }

    @Override
    protected void apply(HydrationRecord h, HydrationRequest r, Long userId) {
        h.setAmountMl(r.amountMl());
        h.setDrinkType(r.drinkType());
        h.setLoggedAt(r.loggedAt());
    }

    @Override
    protected HydrationResponse toResponse(HydrationRecord h) {
        return new HydrationResponse(h.getId(), h.getAmountMl(), h.getDrinkType(), h.getLoggedAt(),
                h.getCreatedAt(), h.getUpdatedAt());
    }
}

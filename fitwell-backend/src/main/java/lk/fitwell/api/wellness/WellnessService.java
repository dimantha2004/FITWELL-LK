package lk.fitwell.api.wellness;

import lk.fitwell.api.common.OwnedCrudService;
import lk.fitwell.api.user.UserRepository;
import lk.fitwell.api.wellness.WellnessDtos.WellnessRequest;
import lk.fitwell.api.wellness.WellnessDtos.WellnessResponse;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.util.List;

@Service
public class WellnessService extends OwnedCrudService<WellnessRecord, WellnessRequest, WellnessResponse> {

    private final WellnessRepository records;

    public WellnessService(WellnessRepository records, UserRepository users) {
        super(records, users, WellnessRecord::new, "wellness record");
        this.records = records;
    }

    @Transactional(readOnly = true)
    public List<WellnessResponse> list(Long userId) {
        return records.findByUserIdOrderByEntryDateDesc(userId).stream().map(this::toResponse).toList();
    }

    @Override
    protected void apply(WellnessRecord w, WellnessRequest r, Long userId) {
        w.setEntryDate(r.entryDate());
        w.setWeightKg(r.weightKg());
        w.setSleepHours(r.sleepHours());
        w.setMood(r.mood());
        w.setNotes(r.notes());
    }

    @Override
    protected WellnessResponse toResponse(WellnessRecord w) {
        return new WellnessResponse(w.getId(), w.getEntryDate(), w.getWeightKg(), w.getSleepHours(), w.getMood(),
                w.getNotes(), w.getCreatedAt(), w.getUpdatedAt());
    }
}

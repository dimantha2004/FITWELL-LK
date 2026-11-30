package lk.fitwell.api.wellness;

import lk.fitwell.api.common.OwnedRepository;

import java.util.List;

public interface WellnessRepository extends OwnedRepository<WellnessRecord> {
    List<WellnessRecord> findByUserIdOrderByEntryDateDesc(Long userId);
}

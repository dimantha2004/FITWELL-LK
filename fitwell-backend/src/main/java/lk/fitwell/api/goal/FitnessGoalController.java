package lk.fitwell.api.goal;

import jakarta.validation.Valid;
import lk.fitwell.api.common.Responses;
import lk.fitwell.api.goal.FitnessGoalDtos.GoalRequest;
import lk.fitwell.api.goal.FitnessGoalDtos.GoalResponse;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

import java.util.List;

@RestController
@RequestMapping("/api/goals")
public class FitnessGoalController {

    private final FitnessGoalService service;

    public FitnessGoalController(FitnessGoalService service) {
        this.service = service;
    }

    @GetMapping
    public List<GoalResponse> list(@AuthenticationPrincipal Long userId) {
        return service.list(userId);
    }

    @GetMapping("/{id}")
    public GoalResponse get(@AuthenticationPrincipal Long userId, @PathVariable String id) {
        return service.get(userId, id);
    }

    @PostMapping
    public ResponseEntity<GoalResponse> create(@AuthenticationPrincipal Long userId, @Valid @RequestBody GoalRequest req) {
        return Responses.of(service.create(userId, req));
    }

    @PutMapping("/{id}")
    public ResponseEntity<GoalResponse> update(@AuthenticationPrincipal Long userId, @PathVariable String id,
                                               @Valid @RequestBody GoalRequest req) {
        return Responses.of(service.update(userId, id, req));
    }

    @DeleteMapping("/{id}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void delete(@AuthenticationPrincipal Long userId, @PathVariable String id) {
        service.delete(userId, id);
    }
}

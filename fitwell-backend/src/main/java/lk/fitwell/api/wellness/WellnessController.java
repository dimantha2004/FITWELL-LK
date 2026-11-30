package lk.fitwell.api.wellness;

import jakarta.validation.Valid;
import lk.fitwell.api.common.Responses;
import lk.fitwell.api.wellness.WellnessDtos.WellnessRequest;
import lk.fitwell.api.wellness.WellnessDtos.WellnessResponse;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

import java.util.List;

@RestController
@RequestMapping("/api/wellness")
public class WellnessController {

    private final WellnessService service;

    public WellnessController(WellnessService service) {
        this.service = service;
    }

    @GetMapping
    public List<WellnessResponse> list(@AuthenticationPrincipal Long userId) {
        return service.list(userId);
    }

    @GetMapping("/{id}")
    public WellnessResponse get(@AuthenticationPrincipal Long userId, @PathVariable String id) {
        return service.get(userId, id);
    }

    @PostMapping
    public ResponseEntity<WellnessResponse> create(@AuthenticationPrincipal Long userId, @Valid @RequestBody WellnessRequest req) {
        return Responses.of(service.create(userId, req));
    }

    @PutMapping("/{id}")
    public ResponseEntity<WellnessResponse> update(@AuthenticationPrincipal Long userId, @PathVariable String id,
                                                   @Valid @RequestBody WellnessRequest req) {
        return Responses.of(service.update(userId, id, req));
    }

    @DeleteMapping("/{id}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void delete(@AuthenticationPrincipal Long userId, @PathVariable String id) {
        service.delete(userId, id);
    }
}

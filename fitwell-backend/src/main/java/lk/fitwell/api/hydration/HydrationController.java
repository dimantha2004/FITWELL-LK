package lk.fitwell.api.hydration;

import jakarta.validation.Valid;
import lk.fitwell.api.common.Responses;
import lk.fitwell.api.hydration.HydrationDtos.HydrationRequest;
import lk.fitwell.api.hydration.HydrationDtos.HydrationResponse;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

import java.time.Instant;
import java.util.List;

@RestController
@RequestMapping("/api/hydration")
public class HydrationController {

    private final HydrationService service;

    public HydrationController(HydrationService service) {
        this.service = service;
    }

    @GetMapping
    public List<HydrationResponse> list(@AuthenticationPrincipal Long userId,
                                        @RequestParam(required = false) Instant from,
                                        @RequestParam(required = false) Instant to) {
        return service.list(userId, from, to);
    }

    @GetMapping("/{id}")
    public HydrationResponse get(@AuthenticationPrincipal Long userId, @PathVariable String id) {
        return service.get(userId, id);
    }

    @PostMapping
    public ResponseEntity<HydrationResponse> create(@AuthenticationPrincipal Long userId, @Valid @RequestBody HydrationRequest req) {
        return Responses.of(service.create(userId, req));
    }

    @PutMapping("/{id}")
    public ResponseEntity<HydrationResponse> update(@AuthenticationPrincipal Long userId, @PathVariable String id,
                                                    @Valid @RequestBody HydrationRequest req) {
        return Responses.of(service.update(userId, id, req));
    }

    @DeleteMapping("/{id}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void delete(@AuthenticationPrincipal Long userId, @PathVariable String id) {
        service.delete(userId, id);
    }
}

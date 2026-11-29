package lk.fitwell.api.session;

import jakarta.validation.Valid;
import lk.fitwell.api.common.Responses;
import lk.fitwell.api.session.WorkoutSessionDtos.SessionRequest;
import lk.fitwell.api.session.WorkoutSessionDtos.SessionResponse;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

import java.time.Instant;
import java.util.List;

@RestController
@RequestMapping("/api/sessions")
public class WorkoutSessionController {

    private final WorkoutSessionService service;

    public WorkoutSessionController(WorkoutSessionService service) {
        this.service = service;
    }

    /** Optional ISO-8601 range, e.g. ?from=2026-11-01T00:00:00Z&amp;to=2026-11-08T00:00:00Z */
    @GetMapping
    public List<SessionResponse> list(@AuthenticationPrincipal Long userId,
                                      @RequestParam(required = false) Instant from,
                                      @RequestParam(required = false) Instant to) {
        return service.list(userId, from, to);
    }

    @GetMapping("/{id}")
    public SessionResponse get(@AuthenticationPrincipal Long userId, @PathVariable String id) {
        return service.get(userId, id);
    }

    @PostMapping
    public ResponseEntity<SessionResponse> create(@AuthenticationPrincipal Long userId, @Valid @RequestBody SessionRequest req) {
        return Responses.of(service.create(userId, req));
    }

    @PutMapping("/{id}")
    public ResponseEntity<SessionResponse> update(@AuthenticationPrincipal Long userId, @PathVariable String id,
                                                  @Valid @RequestBody SessionRequest req) {
        return Responses.of(service.update(userId, id, req));
    }

    @DeleteMapping("/{id}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void delete(@AuthenticationPrincipal Long userId, @PathVariable String id) {
        service.delete(userId, id);
    }
}

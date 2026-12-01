package lk.fitwell.api;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.ResultActions;
import org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder;

import java.util.UUID;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.*;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/** End-to-end tests through the real HTTP layer, security filter, services and database (H2). */
@SpringBootTest
@AutoConfigureMockMvc
class ApiIntegrationTest {

    @Autowired MockMvc mvc;
    @Autowired ObjectMapper json;

    String tokenA;
    String tokenB;

    @BeforeEach
    void users() throws Exception {
        tokenA = register("Alice Perera", unique("alice"), "secret123");
        tokenB = register("Bimal Silva", unique("bimal"), "secret123");
    }

    // ---------- authentication ----------

    @Test
    void registerValidatesInput() throws Exception {
        mvc.perform(post("/api/auth/register").contentType(MediaType.APPLICATION_JSON)
                        .content("{\"fullName\":\"A\",\"email\":\"not-an-email\",\"password\":\"short\"}"))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.fieldErrors.email").exists())
                .andExpect(jsonPath("$.fieldErrors.password").exists())
                .andExpect(jsonPath("$.fieldErrors.fullName").exists());
    }

    @Test
    void duplicateEmailIsRejected() throws Exception {
        String email = unique("dup");
        register("Dup User", email, "secret123");
        mvc.perform(post("/api/auth/register").contentType(MediaType.APPLICATION_JSON)
                        .content(body("fullName", "Dup Two", "email", email.toUpperCase(), "password", "secret123")))
                .andExpect(status().isConflict());
    }

    @Test
    void loginSucceedsAndFailsCorrectly() throws Exception {
        String email = unique("login");
        register("Login User", email, "secret123");
        mvc.perform(post("/api/auth/login").contentType(MediaType.APPLICATION_JSON)
                        .content(body("email", email, "password", "wrongpass1")))
                .andExpect(status().isUnauthorized())
                .andExpect(jsonPath("$.message").value("Incorrect email or password"));
        mvc.perform(post("/api/auth/login").contentType(MediaType.APPLICATION_JSON)
                        .content(body("email", email, "password", "secret123")))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.token").isNotEmpty())
                .andExpect(jsonPath("$.user.dailyWaterGoalMl").value(2500));
    }

    @Test
    void protectedEndpointsNeedAValidToken() throws Exception {
        mvc.perform(get("/api/plans")).andExpect(status().isUnauthorized());
        mvc.perform(get("/api/plans").header("Authorization", "Bearer not.a.jwt")).andExpect(status().isUnauthorized());
        mvc.perform(get("/api/health")).andExpect(status().isOk());
    }

    @Test
    void clientErrorsAreNotReportedAsServerErrors() throws Exception {
        call(tokenA, patch("/api/plans"), "{}")
                .andExpect(status().isMethodNotAllowed())
                .andExpect(jsonPath("$.status").value(405));
        mvc.perform(post("/api/plans").header("Authorization", "Bearer " + tokenA)
                        .contentType(MediaType.TEXT_PLAIN).content("x"))
                .andExpect(status().isUnsupportedMediaType());
    }

    // ---------- workout plans: full CRUD + sync rules ----------

    @Test
    void workoutPlanCrudSearchAndFilter() throws Exception {
        String id = UUID.randomUUID().toString();
        call(tokenA, post("/api/plans"), plan(id, "Leg Day", "BEGINNER", "2026-11-20T10:00:00Z"))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.exercises.length()").value(2));
        call(tokenA, post("/api/plans"), plan(UUID.randomUUID().toString(), "Upper Body Blast", "ADVANCED", "2026-11-20T10:00:00Z"))
                .andExpect(status().isCreated());

        call(tokenA, get("/api/plans?search=leg"), null).andExpect(jsonPath("$.length()").value(1));
        call(tokenA, get("/api/plans?difficulty=ADVANCED"), null)
                .andExpect(jsonPath("$.length()").value(1))
                .andExpect(jsonPath("$[0].name").value("Upper Body Blast"));

        call(tokenA, put("/api/plans/" + id), plan(id, "Leg Day v2", "INTERMEDIATE", "2026-11-21T10:00:00Z"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.name").value("Leg Day v2"));
        call(tokenA, get("/api/plans/" + id), null).andExpect(jsonPath("$.difficulty").value("INTERMEDIATE"));

        call(tokenA, delete("/api/plans/" + id), null).andExpect(status().isNoContent());
        call(tokenA, get("/api/plans/" + id), null).andExpect(status().isNotFound());
        // Deleting again is not an error (a retried offline delete must not fail).
        call(tokenA, delete("/api/plans/" + id), null).andExpect(status().isNoContent());
    }

    @Test
    void repeatedCreateDoesNotDuplicate() throws Exception {
        String id = UUID.randomUUID().toString();
        call(tokenA, post("/api/plans"), plan(id, "Retry Plan", "BEGINNER", "2026-11-20T10:00:00Z"))
                .andExpect(status().isCreated());
        call(tokenA, post("/api/plans"), plan(id, "Retry Plan", "BEGINNER", "2026-11-20T10:00:00Z"))
                .andExpect(status().isOk());
        call(tokenA, get("/api/plans?search=Retry"), null).andExpect(jsonPath("$.length()").value(1));
    }

    @Test
    void putUpsertsAndStaleUpdateIsRejected() throws Exception {
        String id = UUID.randomUUID().toString();
        // PUT on an unknown id creates it (record made offline, first sync).
        call(tokenA, put("/api/plans/" + id), plan(id, "Offline Plan", "BEGINNER", "2026-11-22T10:00:00Z"))
                .andExpect(status().isCreated());
        // An older edit arriving later loses (last write wins) and receives the server copy.
        call(tokenA, put("/api/plans/" + id), plan(id, "Old Edit", "BEGINNER", "2026-11-21T09:00:00Z"))
                .andExpect(status().isConflict())
                .andExpect(jsonPath("$.current.name").value("Offline Plan"));
    }

    @Test
    void usersCannotSeeOrOverwriteEachOthersData() throws Exception {
        String id = UUID.randomUUID().toString();
        call(tokenA, post("/api/plans"), plan(id, "Private Plan", "BEGINNER", "2026-11-20T10:00:00Z"))
                .andExpect(status().isCreated());
        call(tokenB, get("/api/plans/" + id), null).andExpect(status().isNotFound());
        call(tokenB, get("/api/plans"), null).andExpect(jsonPath("$.length()").value(0));
        call(tokenB, put("/api/plans/" + id), plan(id, "Hijack", "BEGINNER", "2026-11-23T10:00:00Z"))
                .andExpect(status().isConflict());
        call(tokenB, delete("/api/plans/" + id), null).andExpect(status().isNoContent());
        call(tokenA, get("/api/plans/" + id), null).andExpect(jsonPath("$.name").value("Private Plan"));
    }

    @Test
    void planValidationErrorsAreReported() throws Exception {
        call(tokenA, post("/api/plans"),
                "{\"name\":\"\",\"category\":\"FLYING\",\"difficulty\":\"EASY\",\"durationMinutes\":1,\"exercises\":[{\"name\":\"\",\"sets\":0,\"reps\":1,\"restSeconds\":0}]}")
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.fieldErrors.name").exists())
                .andExpect(jsonPath("$.fieldErrors.category").exists())
                .andExpect(jsonPath("$.fieldErrors.difficulty").exists())
                .andExpect(jsonPath("$.fieldErrors.durationMinutes").exists());
    }

    // ---------- other features ----------

    @Test
    void sessionLinksToPlanAndSurvivesPlanDeletion() throws Exception {
        String planId = UUID.randomUUID().toString();
        call(tokenA, post("/api/plans"), plan(planId, "Run Club", "BEGINNER", "2026-11-20T10:00:00Z"));
        String sessionId = UUID.randomUUID().toString();
        call(tokenA, post("/api/sessions"), body("id", sessionId, "planId", planId, "workoutType", "RUNNING",
                "durationMinutes", 35, "calories", 320, "performedAt", "2026-11-22T06:30:00Z", "notes", "Easy pace"))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.planName").value("Run Club"));

        call(tokenA, get("/api/sessions?from=2026-11-22T00:00:00Z&to=2026-11-23T00:00:00Z"), null)
                .andExpect(jsonPath("$.length()").value(1));
        call(tokenA, delete("/api/plans/" + planId), null).andExpect(status().isNoContent());
        call(tokenA, get("/api/sessions/" + sessionId), null)
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.planId").doesNotExist());
    }

    @Test
    void hydrationCrudAndValidation() throws Exception {
        String id = UUID.randomUUID().toString();
        call(tokenA, post("/api/hydration"), body("id", id, "amountMl", 250, "drinkType", "WATER",
                "loggedAt", "2026-11-22T08:00:00Z", "updatedAt", "2026-11-22T08:00:00Z"))
                .andExpect(status().isCreated());
        call(tokenA, put("/api/hydration/" + id), body("id", id, "amountMl", 500, "drinkType", "TEA",
                "loggedAt", "2026-11-22T08:00:00Z", "updatedAt", "2026-11-22T09:00:00Z"))
                .andExpect(jsonPath("$.amountMl").value(500));
        call(tokenA, post("/api/hydration"), body("amountMl", 10, "drinkType", "WATER", "loggedAt", "2026-11-22T08:00:00Z"))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.fieldErrors.amountMl").exists());
        call(tokenA, delete("/api/hydration/" + id), null).andExpect(status().isNoContent());
    }

    @Test
    void wellnessAndGoalValidation() throws Exception {
        call(tokenA, post("/api/wellness"), body("entryDate", "2026-11-22", "weightKg", 70.5, "sleepHours", 7.5, "mood", 4))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.id").isNotEmpty());
        call(tokenA, post("/api/wellness"), body("entryDate", "2026-11-22", "mood", 6, "sleepHours", 30))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.fieldErrors.mood").exists())
                .andExpect(jsonPath("$.fieldErrors.sleepHours").exists());

        call(tokenA, post("/api/goals"), body("title", "Run 10 times", "goalType", "SESSIONS", "targetValue", 10,
                "currentValue", 0, "unit", "sessions", "startDate", "2026-11-01", "targetDate", "2026-12-01"))
                .andExpect(status().isCreated());
        call(tokenA, post("/api/goals"), body("title", "Backwards", "goalType", "CUSTOM", "targetValue", 5,
                "currentValue", 0, "unit", "km", "startDate", "2026-12-01", "targetDate", "2026-11-01"))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.fieldErrors.dateRangeValid").exists());
        call(tokenA, post("/api/goals"), body("title", "Impossible", "goalType", "WEIGHT", "targetValue", 500,
                "currentValue", 0, "unit", "kg", "startDate", "2026-11-01", "targetDate", "2026-12-01"))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.fieldErrors.targetWeightValid").exists());
    }

    @Test
    void sriLankanDrinksAndActivitiesAreAccepted() throws Exception {
        for (String drink : new String[]{"THAMBILI", "KENDA"}) {
            call(tokenA, post("/api/hydration"), body("amountMl", 300, "drinkType", drink, "loggedAt", "2026-11-22T08:00:00Z"))
                    .andExpect(status().isCreated())
                    .andExpect(jsonPath("$.drinkType").value(drink));
        }
        for (String type : new String[]{"CRICKET", "VOLLEYBALL", "ELLE"}) {
            call(tokenA, post("/api/sessions"), body("workoutType", type, "durationMinutes", 60, "performedAt", "2026-11-22T08:00:00Z"))
                    .andExpect(status().isCreated())
                    .andExpect(jsonPath("$.workoutType").value(type));
        }
    }

    @Test
    void profileUpdateChangesWaterGoal() throws Exception {
        call(tokenA, put("/api/users/me"), body("fullName", "Alice P", "dailyWaterGoalMl", 3000))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.dailyWaterGoalMl").value(3000));
        call(tokenA, put("/api/users/me"), body("fullName", "Alice P", "dailyWaterGoalMl", 100))
                .andExpect(status().isBadRequest());
    }

    // ---------- helpers ----------

    private String register(String name, String email, String password) throws Exception {
        String res = mvc.perform(post("/api/auth/register").contentType(MediaType.APPLICATION_JSON)
                        .content(body("fullName", name, "email", email, "password", password)))
                .andExpect(status().isCreated())
                .andReturn().getResponse().getContentAsString();
        JsonNode node = json.readTree(res);
        return node.get("token").asText();
    }

    private ResultActions call(String token, MockHttpServletRequestBuilder req, String content) throws Exception {
        req.header("Authorization", "Bearer " + token);
        if (content != null) req.contentType(MediaType.APPLICATION_JSON).content(content);
        return mvc.perform(req);
    }

    private String plan(String id, String name, String difficulty, String updatedAt) throws Exception {
        return json.writeValueAsString(new java.util.LinkedHashMap<String, Object>() {{
            put("id", id);
            put("name", name);
            put("description", "Test plan");
            put("category", "STRENGTH");
            put("difficulty", difficulty);
            put("durationMinutes", 45);
            put("exercises", java.util.List.of(
                    java.util.Map.of("name", "Squat", "sets", 3, "reps", 10, "restSeconds", 60),
                    java.util.Map.of("name", "Lunge", "sets", 3, "reps", 12, "restSeconds", 45)));
            put("updatedAt", updatedAt);
        }});
    }

    private String body(Object... kv) throws Exception {
        java.util.Map<String, Object> m = new java.util.LinkedHashMap<>();
        for (int i = 0; i < kv.length; i += 2) m.put((String) kv[i], kv[i + 1]);
        return json.writeValueAsString(m);
    }

    private static String unique(String prefix) {
        return prefix + "." + UUID.randomUUID().toString().substring(0, 8) + "@test.lk";
    }
}

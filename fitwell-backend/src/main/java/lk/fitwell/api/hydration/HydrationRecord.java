package lk.fitwell.api.hydration;

import jakarta.persistence.*;
import lk.fitwell.api.common.OwnedEntity;

import java.time.Instant;

@Entity
@Table(name = "hydration_records")
public class HydrationRecord extends OwnedEntity {

    @Column(name = "amount_ml", nullable = false)
    private int amountMl;

    @Column(name = "drink_type", nullable = false, length = 20)
    private String drinkType;

    @Column(name = "logged_at", nullable = false)
    private Instant loggedAt;

    public int getAmountMl() { return amountMl; }
    public void setAmountMl(int amountMl) { this.amountMl = amountMl; }
    public String getDrinkType() { return drinkType; }
    public void setDrinkType(String drinkType) { this.drinkType = drinkType; }
    public Instant getLoggedAt() { return loggedAt; }
    public void setLoggedAt(Instant loggedAt) { this.loggedAt = loggedAt; }
}

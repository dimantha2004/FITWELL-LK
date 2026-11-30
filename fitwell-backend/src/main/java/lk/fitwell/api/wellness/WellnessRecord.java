package lk.fitwell.api.wellness;

import jakarta.persistence.*;
import lk.fitwell.api.common.OwnedEntity;

import java.time.LocalDate;

/** Personal tracking entry (weight, sleep, mood). Not medical data or advice. */
@Entity
@Table(name = "wellness_records")
public class WellnessRecord extends OwnedEntity {

    @Column(name = "entry_date", nullable = false)
    private LocalDate entryDate;

    @Column(name = "weight_kg")
    private Double weightKg;

    @Column(name = "sleep_hours")
    private Double sleepHours;

    @Column(nullable = false)
    private int mood;

    @Column(length = 1000)
    private String notes;

    public LocalDate getEntryDate() { return entryDate; }
    public void setEntryDate(LocalDate entryDate) { this.entryDate = entryDate; }
    public Double getWeightKg() { return weightKg; }
    public void setWeightKg(Double weightKg) { this.weightKg = weightKg; }
    public Double getSleepHours() { return sleepHours; }
    public void setSleepHours(Double sleepHours) { this.sleepHours = sleepHours; }
    public int getMood() { return mood; }
    public void setMood(int mood) { this.mood = mood; }
    public String getNotes() { return notes; }
    public void setNotes(String notes) { this.notes = notes; }
}

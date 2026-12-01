import 'package:flutter/material.dart';

/// Workout category, shared by plans and logged sessions. `name.toUpperCase()` is the API value.
enum WorkoutCategory {
  strength('Strength', Icons.fitness_center),
  cardio('Cardio', Icons.monitor_heart_outlined),
  hiit('HIIT', Icons.local_fire_department_outlined),
  yoga('Yoga', Icons.self_improvement),
  running('Running', Icons.directions_run),
  walking('Walking', Icons.directions_walk),
  cycling('Cycling', Icons.directions_bike),
  cricket('Cricket', Icons.sports_cricket),
  volleyball('Volleyball', Icons.sports_volleyball),
  elle('Elle', Icons.sports_baseball),
  sports('Other sport', Icons.sports),
  other('Other', Icons.bolt);

  const WorkoutCategory(this.label, this.icon);
  final String label;
  final IconData icon;

  String get api => name.toUpperCase();
  static WorkoutCategory fromApi(String v) =>
      values.firstWhere((e) => e.api == v, orElse: () => WorkoutCategory.other);
}

enum Difficulty {
  beginner('Beginner', Color(0xFF16A34A)),
  intermediate('Intermediate', Color(0xFFEA8A0C)),
  advanced('Advanced', Color(0xFFDC2626));

  const Difficulty(this.label, this.color);
  final String label;
  final Color color;

  String get api => name.toUpperCase();
  static Difficulty fromApi(String v) =>
      values.firstWhere((e) => e.api == v, orElse: () => Difficulty.beginner);
}

enum DrinkType {
  water('Water', Icons.water_drop),
  tea('Tea', Icons.emoji_food_beverage_outlined),
  coffee('Coffee', Icons.coffee_outlined),
  juice('Juice', Icons.local_drink_outlined),
  milk('Milk', Icons.local_cafe_outlined),
  thambili('King coconut', Icons.forest_outlined), // thambili
  kenda('Kola kenda', Icons.soup_kitchen_outlined), // herbal rice porridge
  other('Other', Icons.liquor_outlined);

  const DrinkType(this.label, this.icon);
  final String label;
  final IconData icon;

  String get api => name.toUpperCase();
  static DrinkType fromApi(String v) => values.firstWhere((e) => e.api == v, orElse: () => DrinkType.other);
}

/// How a goal's progress is measured. Everything except [custom] is calculated from logged data.
enum GoalType {
  sessions('Workout sessions', 'sessions', Icons.event_available, 'SESSIONS'),
  activeMinutes('Active minutes', 'min', Icons.timer_outlined, 'ACTIVE_MINUTES'),
  hydrationDays('Days hitting water goal', 'days', Icons.water_drop_outlined, 'HYDRATION_DAYS'),
  weight('Target body weight', 'kg', Icons.monitor_weight_outlined, 'WEIGHT'),
  custom('Custom (manual progress)', 'units', Icons.flag_outlined, 'CUSTOM');

  const GoalType(this.label, this.defaultUnit, this.icon, this.api);
  final String label;
  final String defaultUnit;
  final IconData icon;
  final String api;

  bool get isAutomatic => this != GoalType.custom;
  static GoalType fromApi(String v) => values.firstWhere((e) => e.api == v, orElse: () => GoalType.custom);
}

/// Mood scale 1-5 used by the wellness journal.
const moodEmojis = ['😞', '😕', '😐', '🙂', '😄'];
const moodLabels = ['Very low', 'Low', 'Okay', 'Good', 'Great'];

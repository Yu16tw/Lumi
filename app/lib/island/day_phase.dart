enum DayPhase { dawn, day, dusk, night }

const dayPhaseNames = {DayPhase.dawn: '清晨', DayPhase.day: '白天', DayPhase.dusk: '黃昏', DayPhase.night: '星空'};

DayPhase phaseForHour(int h) => h >= 5 && h < 8
    ? DayPhase.dawn
    : h >= 8 && h < 17
        ? DayPhase.day
        : h >= 17 && h < 19
            ? DayPhase.dusk
            : DayPhase.night;

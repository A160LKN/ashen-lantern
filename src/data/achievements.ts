export interface AchievementDef {
  id: string;
  title: string;
  desc: string;
}

export const ACHIEVEMENTS: AchievementDef[] = [
  { id: 'first_blood', title: 'Первая искра', desc: 'Победить первого врага' },
  { id: 'slime_bane', title: 'Гроза слизней', desc: 'Уничтожить 15 слизней' },
  { id: 'bone_breaker', title: 'Костолом', desc: 'Разбить 15 скелетов' },
  { id: 'exorcist', title: 'Изгоняющий', desc: 'Развеять 10 пепельных духов' },
  { id: 'treasure', title: 'Кладоискатель', desc: 'Открыть 8 сундуков' },
  { id: 'rich', title: 'Звон монет', desc: 'Иметь 150 монет одновременно' },
  { id: 'tempered', title: 'Закалённый', desc: 'Купить 6 улучшений' },
  { id: 'veteran', title: 'Ветеран', desc: 'Достичь 6 уровня персонажа' },
  { id: 'first_beacon', title: 'Первый свет', desc: 'Зажечь первый маяк' },
  { id: 'untouchable', title: 'Неуязвимый', desc: 'Пройти уровень, не получив урона' },
  { id: 'broodbane', title: 'Выжигатель тлени', desc: 'Одолеть Матку Тлени' },
  { id: 'silence', title: 'Тишина в склепе', desc: 'Заставить умолкнуть Хор Летописцев' },
  { id: 'kingslayer', title: 'Цареубийца', desc: 'Сразить Пепельного Короля' },
  { id: 'ashen_peace', title: 'Пепельный Покой', desc: 'Погасить свой фонарь у пустого трона' },
  { id: 'swift', title: 'Быстрый свет', desc: 'Пройти игру быстрее чем за 25 минут' },
  { id: 'steel', title: 'Сталь о сталь', desc: 'Парировать 25 ударов' },
  { id: 'ash_to_ash', title: 'Пепел к пеплу', desc: 'Вернуть свой пепел с места гибели' },
  { id: 'full_vessel', title: 'Полный сосуд', desc: 'Собрать все осколки сосуда' },
  { id: 'lampless', title: 'Без глотка', desc: 'Сразить Короля, ни разу не выпив из флакона' },
  { id: 'armory', title: 'Оружейная Носителя', desc: 'Найти все клинки и фонари' },
];

/** Парирований для «Сталь о сталь». */
export const PARRY_GOAL = 25;
/** Всего осколков сосуда: тайники `h` на картах + награды двух мини-боссов (проверяется тестом). */
export const TOTAL_VESSELS = 7;

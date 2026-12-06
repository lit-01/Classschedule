#include "sectiontimes.h"

#include <QSettings>
#include <QVariantList>

namespace {

// 存 QSettings 用的键。只存一份（不再按学校分），改完就是全表生效。
const char *const kKey = "timetable/sectionTimes";

// 兜底用的作息。宁师大这套是 pony 自己调的，跟默认值一样就先这么写；
// 真不对在界面上改，改完全局记住。
QStringList defaultTimes()
{
    return QStringList{
        QStringLiteral("8:00-9:40"),
        QStringLiteral("10:00-11:40"),
        QStringLiteral("14:00-15:40"),
        QStringLiteral("16:00-17:40"),
        QStringLiteral("19:00-20:40"),
    };
}

} // namespace

SectionTimes::SectionTimes(QObject *parent)
    : QObject(parent)
{
    QSettings settings;
    QStringList saved = settings.value(QLatin1String(kKey)).toStringList();
    if (saved.size() != kSlots)
        saved = defaultTimes();
    m_times = saved;
}

QVariantList SectionTimes::times() const
{
    QVariantList list;
    list.reserve(m_times.size());
    for (const QString &t : m_times)
        list.append(t);
    return list;
}

QString SectionTimes::timeAt(int index) const
{
    if (index < 0 || index >= m_times.size())
        return {};
    return m_times.at(index);
}

void SectionTimes::setTime(int index, const QString &text)
{
    if (index < 0 || index >= m_times.size())
        return;

    const QString clean = text.trimmed();
    if (clean == m_times.at(index))
        return;

    m_times[index] = clean;
    store();
    emit timesChanged();
}

void SectionTimes::reset()
{
    m_times = defaultTimes();
    store();
    emit timesChanged();
}

void SectionTimes::store()
{
    QSettings settings;
    settings.setValue(QLatin1String(kKey), m_times);
}

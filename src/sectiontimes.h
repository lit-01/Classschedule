#pragma once

#include <QObject>
#include <QString>
#include <QStringList>
#include <QVariantList>

// 每大节的上课时间（"8:00-9:40"）。
//
// 为什么要单独一个类：教务系统的课表 PDF 里只有「上午 / 下午」和节次号，
// **没有任何钟点**（整份 PDF 里搜不到 "8:00" 这种串），所以时间只能另存。
// 存 QSettings（HKCU\Software\pony\CourseTable\timetable\sectionTimes），
// 换学校 / 换作息就在界面上改，改完左侧节次栏立刻跟着变。
class SectionTimes : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantList times READ times NOTIFY timesChanged)

public:
    // 一天 5 个大节，跟 CourseModel::kMaxSections 对齐
    static constexpr int kSlots = 5;

    explicit SectionTimes(QObject *parent = nullptr);

    QVariantList times() const;

    // QML 里按下标取，越界给空串（别让 Repeater 报 undefined）
    Q_INVOKABLE QString timeAt(int index) const;

    Q_INVOKABLE void setTime(int index, const QString &text);
    Q_INVOKABLE void reset();

signals:
    void timesChanged();

private:
    void store();
    QStringList m_times;
};

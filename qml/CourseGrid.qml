import QtQuick

// 一周课表网格：左边节次栏 + 7 列星期，课程卡片按 day / 节次范围绝对定位
Item {
    id: grid

    property int currentWeek: 1
    property int maxSections: 5

    // 学期起始日改了之后，靠它把表头日期重算一遍
    property int revision: 0

    // 长按左边节次栏 —— 改这套作息（整个学期通用，不是单天单节）
    signal sectionTimesLongPressed()

    // 一次课 = 两小节，所以一天只有 5 大节。
    // 每行左边标上这堂课的起止时间 —— 这份时间存在 sectionTimes 里（QSettings），
    // 点顶栏年月进的「课表设置」能改，改完全表立刻跟着变。
    readonly property int sectionColWidth: 52
    readonly property int headerHeight: 46

    // 行高跟着可视高度走：5 行正好铺满一屏，屏幕太矮时才滚动
    readonly property real rowHeight: Math.max(92, flick.height / maxSections)

    readonly property real colWidth: (width - sectionColWidth) / 7

    readonly property var dayNames: ["一", "二", "三", "四", "五", "六", "日"]

    // 今天是周几：1 = 周一 …… 7 = 周日
    readonly property int todayIndex: {
        const d = new Date().getDay()
        return d === 0 ? 7 : d
    }

    signal courseTapped(int courseId)
    signal emptyCellTapped(int day, int section)

    // 手指落在哪一格。给的是「相对课表左上角的坐标」——
    // 点的时候从 TapEvent 里拿 position，长按的时候从 handler 自己的 point 里拿
    // （onLongPressed 这个信号不带参数，照 onTapped 那样去读 eventPoint 会报
    //  "Cannot read property 'position' of undefined"，按下去就完全没反应）。
    function openEmptyCell(pos) {
        const day = Math.floor(pos.x / colWidth) + 1
        const section = Math.floor(pos.y / rowHeight) + 1
        const d = Math.min(Math.max(day, 1), 7)
        const s = Math.min(Math.max(section, 1), maxSections)
        if (courseModel.hasCourseAt(d, s, currentWeek))
            return
        emptyCellTapped(d, s)
    }

    // ---------- 整块课表的底图（星期表头那一行也盖到） ----------
    // 原图是竖构图，按高度铺满、左右各裁掉一点点
    Image {
        anchors.fill: parent
        source: backgrounds.tableImage
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
    }

    // ---------- 星期表头：星期几 + 当天日期 ----------
    Row {
        id: headerRow
        x: grid.sectionColWidth
        y: 0

        Repeater {
            model: grid.dayNames

            delegate: Item {
                id: headCell

                width: grid.colWidth
                height: grid.headerHeight

                readonly property var info: {
                    grid.revision
                    return calendarData.dayInfo(grid.currentWeek, index + 1)
                }
                readonly property bool isToday: (index + 1) === grid.todayIndex
                readonly property bool isHoliday: info.holiday === true
                // 调休补班那天也算特殊日子，但颜色跟真放假区分开
                readonly property bool isWorkday: info.workday === true

                Column {
                    anchors.centerIn: parent
                    spacing: 0

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: qsTr("周") + modelData
                        font.pixelSize: 10
                        font.bold: headCell.isToday
                        color: headCell.isHoliday ? "#E53935"
                               : (headCell.isWorkday ? "#F57C00"
                                                     : (headCell.isToday ? "#3F51B5" : "#78909C"))
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: headCell.info.day
                        font.pixelSize: 14
                        font.bold: true
                        color: headCell.isHoliday ? "#E53935"
                               : (headCell.isWorkday ? "#F57C00"
                                                     : (headCell.isToday ? "#3F51B5" : "#37474F"))
                    }
                }
            }
        }
    }

    // ---------- 可滚动区域 ----------
    Flickable {
        id: flick

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.topMargin: grid.headerHeight
        anchors.bottom: parent.bottom

        contentWidth: width
        contentHeight: grid.maxSections * grid.rowHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Row {
            // 左侧节次：第 N 大节 + 这堂课的起止时间
            Column {
                id: sectionColumn

                Repeater {
                    model: grid.maxSections

                    delegate: Item {
                        width: grid.sectionColWidth
                        height: grid.rowHeight

                        Column {
                            anchors.centerIn: parent
                            spacing: 2

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: index + 1
                                font.pixelSize: 12
                                font.bold: true
                                color: "#546E7A"
                            }

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: sectionTimes.timeAt(index)
                                font.pixelSize: 8
                                color: "#78909C"
                            }
                        }
                    }
                }

                // 长按这一列进「本学期作息」。点一下不改，防误触。
                TapHandler {
                    onLongPressed: grid.sectionTimesLongPressed()
                }
            }

            // 课程区
            Item {
                id: board

                width: flick.width - grid.sectionColWidth
                height: grid.maxSections * grid.rowHeight

                // 今天那一列的淡底色（QML 的 8 位颜色是 #AARRGGBB）
                Rectangle {
                    x: (grid.todayIndex - 1) * grid.colWidth
                    width: grid.colWidth
                    height: board.height
                    color: "#143F51B5"
                }

                // 横向网格线（底图是彩色的，线条用半透明白更服帖）
                Repeater {
                    model: grid.maxSections + 1

                    delegate: Rectangle {
                        width: board.width
                        height: 1
                        y: index * grid.rowHeight
                        color: index === 0 ? "transparent" : "#4DFFFFFF"
                    }
                }

                // 纵向网格线
                Repeater {
                    model: 8

                    delegate: Rectangle {
                        width: 1
                        height: board.height
                        x: index * grid.colWidth
                        color: index === 0 ? "transparent" : "#4DFFFFFF"
                    }
                }

                // 空格子 → 直接在这个位置加课。点一下、长按都算：
                // 卡片那边是长按进的编辑，手上一个手势习惯了，在空格子上按着不放
                // 也是正常反应，不能让它石沉大海。
                // 用 TapHandler 而不是 MouseArea：MouseArea 会把 Flickable
                // 的滑动一并吃掉，课表就滚不动了。
                // 这格已经挂着课就别开「加课」框 —— 那种情况交给卡片的长按。
                TapHandler {
                    id: emptyCellTap

                    onTapped: function (eventPoint) {
                        grid.openEmptyCell(eventPoint.position)
                    }
                    // 长按这个信号不带参数，位置从 handler 自己的 point 取
                    onLongPressed: grid.openEmptyCell(emptyCellTap.point.position)
                }

                // 课程卡片
                Repeater {
                    model: courseModel

                    delegate: Item {
                        id: cell

                        // 这周上不上。判断统一交给 C++ —— 从课表 PDF 导进来的课
                        // 周次可能是不连续的（4-8周,10-16周），QML 这边那套
                        // startWeek/endWeek/weekType 算不对。
                        readonly property bool inThisWeek: {
                            grid.revision
                            return courseModel.isActive(model.courseId, grid.currentWeek)
                        }

                        // 这一周，这个格子里同时要显示几门课、我是第几门。
                        // 只有真撞上（同一周两门课都上）才横向排开；单双周分开上的
                        // 两门课虽然占同一格，但每周只有一门有效，就该占满整格。
                        readonly property int liveCount: {
                            grid.revision
                            return courseModel.liveSlotCount(model.day, model.startSection,
                                                             grid.currentWeek)
                        }
                        readonly property int liveIndex: {
                            grid.revision
                            return courseModel.liveSlotIndex(model.courseId, grid.currentWeek)
                        }
                        readonly property int slotStart: liveCount > 1
                                ? Math.round(grid.colWidth / liveCount * liveIndex) : 0
                        readonly property int slotEnd: liveCount > 1
                                ? Math.round(grid.colWidth / liveCount * (liveIndex + 1))
                                : grid.colWidth

                        // 这天是不是放假 / 调休 —— 是的话整块课变灰
                        readonly property bool grayDay: {
                            grid.revision
                            return calendarData.dayInfo(grid.currentWeek, model.day).gray === true
                        }

                        visible: inThisWeek
                        x: (model.day - 1) * grid.colWidth + slotStart
                        y: (model.startSection - 1) * grid.rowHeight
                        width: slotEnd - slotStart
                        height: (model.endSection - model.startSection + 1) * grid.rowHeight

                        CourseCard {
                            anchors.fill: parent
                            anchors.margins: 1

                            courseName: model.name
                            courseTeacher: model.teacher
                            courseRoom: model.room
                            courseCategory: model.category
                            cardColor: model.color
                            grayDay: cell.grayDay

                            onLongPressed: grid.courseTapped(model.courseId)
                        }
                    }
                }
            }
        }
    }
}

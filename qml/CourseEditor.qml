import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

// 课程编辑：新建 / 修改 / 删除都在这一个框里。
// 点空格子进来是新建，点已有的卡片进来是修改（下面会多出一个「删除」）。
Dialog {
    id: editor

    // 正在改哪一门。-1 = 新建
    property int editId: -1

    // 由 Main.qml 传进来：整学期到第几周、现在第几周（「仅这一天」要用）
    property int totalWeeks: 20
    property int currentWeek: 1

    // 原来这门课带的精确周次（导课导进来的可能是 4-8周,10-16周 这种断开的）。
    // 进来时先记着，用户没动范围就原样存回去，别把数据改坏。
    property var originalWeeks: []
    // 原文（"1-16周" / "4-8周,10-16周"），界面上直接摆这句比列一串数字短
    property string originalWeeksLabel: ""
    property bool rangeTouched: false

    // 删除要按两下：第一下变「确认删除」，3 秒内没再按就复位
    property bool confirmDelete: false

    // 校验没过的提示。不用改 placeholderText 是因为那样会把绑定打断，
    // 之后新建/编辑切换时那行提示就乱了。
    property string errorText: ""

    // 一天 5 大节（一次课 = 两小节）
    readonly property var sectionOptions: [1, 2, 3, 4, 5]

    // 下拉里顺手把时间写出来。时间来自 sectionTimes（长按左侧栏能改），
    // 不写死在这儿，改了作息这里跟着变。
    readonly property var sectionLabels: {
        const t = sectionTimes.times
        const out = []
        for (let i = 0; i < t.length; ++i)
            out.push((i + 1) + "  " + t[i])
        return out
    }

    // 0 = 表里没给周次（卡片不显示那一行，每周都上）
    readonly property var weekOptions: [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14,
                                        15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25]

    readonly property var rangeOptions: [
        qsTr("本学期（每周）"),
        qsTr("本学期 · 单周"),
        qsTr("本学期 · 双周"),
        qsTr("仅这一天"),
        qsTr("自定义周次")
    ]

    readonly property bool customRange: rangeBox.currentIndex === 4

    modal: true
    anchors.centerIn: parent
    width: 340
    padding: 16
    title: qsTr("编辑课程")

    onClosed: {
        editor.confirmDelete = false
    }

    function openNew(day, section) {
        editor.editId = -1
        editor.errorText = ""
        editor.originalWeeks = []
        editor.originalWeeksLabel = ""
        editor.rangeTouched = false
        editor.confirmDelete = false

        nameField.text = ""
        teacherField.text = ""
        roomField.text = ""
        dayBox.currentIndex = (day >= 1 && day <= 7) ? day - 1 : 0
        const s = (section >= 1 && section <= editor.sectionOptions.length) ? section - 1 : 0
        startSectionBox.currentIndex = s
        endSectionBox.currentIndex = s
        // 新建默认就按「本学期」排，跟大多数课一样
        rangeBox.currentIndex = 0
        startWeekBox.currentIndex = 1
        endWeekBox.currentIndex = Math.max(1, Math.min(25, editor.totalWeeks))
        weekTypeBox.currentIndex = 0
        editor.open()
    }

    function openEdit(courseId) {
        const c = courseModel.getCourse(courseId)
        if (!c || c.name === undefined)
            return

        editor.editId = courseId
        editor.errorText = ""
        editor.confirmDelete = false
        editor.rangeTouched = false
        editor.originalWeeks = (c.weeks && c.weeks.length > 0) ? c.weeks.slice() : []
        editor.originalWeeksLabel = c.weeksLabel !== undefined ? c.weeksLabel : ""

        nameField.text = c.name
        teacherField.text = c.teacher
        roomField.text = c.room
        dayBox.currentIndex = c.day - 1
        startSectionBox.currentIndex = c.startSection - 1
        endSectionBox.currentIndex = c.endSection - 1
        startWeekBox.currentIndex = Math.max(0, Math.min(25, c.startWeek))
        endWeekBox.currentIndex = Math.max(0, Math.min(25, c.endWeek))
        weekTypeBox.currentIndex = c.weekType

        // 反推该落在哪个范围档上，让用户一眼看懂这门课是怎么排的
        rangeBox.currentIndex = editor.detectRange(c)

        editor.open()
    }

    // 把一门课反推成「范围」下拉的下标
    function detectRange(c) {
        const tw = Math.max(1, editor.totalWeeks)
        const wt = c.weekType

        // 精确周次优先 —— 导课进来的那种断开的周次要单独认
        const ws = (c.weeks && c.weeks.length > 0) ? c.weeks : []

        if (ws.length === 0) {
            // 老字段表达的那种：1 到总周数就是整学期，否则算自定义
            if (c.startWeek === 1 && c.endWeek >= tw && wt === 0)
                return 0
            if (c.startWeek === 1 && c.endWeek >= tw && wt === 1)
                return 1
            if (c.startWeek === 1 && c.endWeek >= tw && wt === 2)
                return 2
            if (c.startWeek === c.endWeek && c.startWeek === editor.currentWeek)
                return 3
            return 4
        }

        if (ws.length === 1 && ws[0] === editor.currentWeek)
            return 3

        // 连续的 1..totalWeeks，再看单双
        let fromOne = true
        for (let i = 0; i < ws.length; ++i) {
            if (ws[i] !== i + 1) {
                fromOne = false
                break
            }
        }
        if (fromOne && ws.length === tw) {
            const odd = ws.every(function (w) { return w % 2 === 1 })
            const even = ws.every(function (w) { return w % 2 === 0 })
            return odd ? 1 : (even ? 2 : 0)
        }

        return 4
    }

    function submit() {
        if (nameField.text.trim().length === 0) {
            editor.errorText = qsTr("课程名得填一个")
            return
        }
        editor.errorText = ""

        const range = rangeBox.currentIndex
        let startWeek = 0
        let endWeek = 0
        let weekType = 0
        let weeks = []

        if (range === 0) {
            startWeek = 1
            endWeek = Math.max(1, editor.totalWeeks)
        } else if (range === 1) {
            startWeek = 1
            endWeek = Math.max(1, editor.totalWeeks)
            weekType = 1
        } else if (range === 2) {
            startWeek = 1
            endWeek = Math.max(1, editor.totalWeeks)
            weekType = 2
        } else if (range === 3) {
            // 只上这一周这一次
            startWeek = editor.currentWeek
            endWeek = editor.currentWeek
        } else {
            // 自定义：可能带「—」表示不限周次
            startWeek = editor.weekOptions[startWeekBox.currentIndex]
            endWeek = editor.weekOptions[endWeekBox.currentIndex]
            if (startWeek <= 0 || endWeek <= 0) {
                startWeek = 0
                endWeek = 0
            }
            weekType = weekTypeBox.currentIndex

            // 原来就是断开的周次，而且用户没动范围也没动起止周 —— 原样保留，
            // 别拿 start/end 重算把中间那段丢了
            if (!editor.rangeTouched && editor.originalWeeks.length > 0) {
                weeks = editor.originalWeeks
                startWeek = weeks[0]
                endWeek = weeks[weeks.length - 1]
            }
        }

        const data = {
            "name": nameField.text.trim(),
            "teacher": teacherField.text.trim(),
            "room": roomField.text.trim(),
            "day": dayBox.currentIndex + 1,
            "startSection": editor.sectionOptions[startSectionBox.currentIndex],
            "endSection": editor.sectionOptions[endSectionBox.currentIndex],
            "startWeek": startWeek,
            "endWeek": endWeek,
            "weekType": weekType,
            "weeks": weeks
        }

        if (editor.editId > 0)
            courseModel.updateCourse(editor.editId, data)
        else
            courseModel.addCourse(data)

        editor.close()
    }

    contentItem: GridLayout {
        columns: 2
        columnSpacing: 10
        rowSpacing: 10
        width: editor.availableWidth

        Label {
            text: qsTr("课程名")
            Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
        }
        TextField {
            id: nameField
            Layout.fillWidth: true
            // Material 会把 placeholder 当浮动标签顶在框上方，编辑已有课程时
            // 值已经填着，那句提示就多余了 —— 只在新建时给
            placeholderText: editor.editId > 0 ? "" : qsTr("例如：高等数学")
        }

        Label {
            text: qsTr("老师")
            Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
        }
        TextField {
            id: teacherField
            Layout.fillWidth: true
            placeholderText: editor.editId > 0 ? "" : qsTr("选填")
        }

        Label {
            text: qsTr("地点")
            Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
        }
        TextField {
            id: roomField
            Layout.fillWidth: true
            placeholderText: editor.editId > 0 ? "" : qsTr("选填")
        }

        Label {
            text: qsTr("星期")
            Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
        }
        ComboBox {
            id: dayBox
            Layout.fillWidth: true
            model: [qsTr("周一"), qsTr("周二"), qsTr("周三"), qsTr("周四"),
                    qsTr("周五"), qsTr("周六"), qsTr("周日")]
        }

        Label {
            text: qsTr("节次")
            Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
        }
        RowLayout {
            Layout.fillWidth: true
            spacing: 4

            // 下拉列表里带上时间，省得记第几大节是几点；
            // 收起时只显示序号，不然 74 px 放不下整行
            ComboBox {
                id: startSectionBox
                Layout.preferredWidth: 74
                model: editor.sectionLabels
                displayText: String(editor.sectionOptions[currentIndex])
                popup.width: 170
            }
            Label {
                text: "—"
                color: "#90A4AE"
            }
            ComboBox {
                id: endSectionBox
                Layout.preferredWidth: 74
                model: editor.sectionLabels
                displayText: String(editor.sectionOptions[currentIndex])
                popup.width: 170
            }
            Item { Layout.fillWidth: true }
        }

        // ---------- 上课范围：整学期 / 单双周 / 本日 / 自定义 ----------
        Label {
            text: qsTr("范围")
            Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
        }
        ComboBox {
            id: rangeBox
            Layout.fillWidth: true
            model: editor.rangeOptions
            onActivated: editor.rangeTouched = true
        }

        // 只有选「自定义」才露出起止周和单双周
        Label {
            text: qsTr("周次")
            Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
            visible: editor.customRange
        }
        RowLayout {
            Layout.fillWidth: true
            spacing: 4
            visible: editor.customRange

            ComboBox {
                id: startWeekBox
                Layout.preferredWidth: 74
                model: editor.weekOptions
                displayText: editor.weekOptions[currentIndex] === 0
                             ? "—" : String(editor.weekOptions[currentIndex])
            }
            Label {
                text: "—"
                color: "#90A4AE"
            }
            ComboBox {
                id: endWeekBox
                Layout.preferredWidth: 74
                model: editor.weekOptions
                displayText: editor.weekOptions[currentIndex] === 0
                             ? "—" : String(editor.weekOptions[currentIndex])
            }
            Item { Layout.fillWidth: true }
        }

        Label {
            text: qsTr("单双周")
            Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
            visible: editor.customRange
        }
        ComboBox {
            id: weekTypeBox
            Layout.fillWidth: true
            visible: editor.customRange
            model: [qsTr("每周"), qsTr("单周"), qsTr("双周")]
        }

        // 断开的周次（导课进来的）在自定义档下说一句，免得用户以为被改了
        Label {
            Layout.columnSpan: 2
            Layout.fillWidth: true
            visible: editor.customRange && editor.originalWeeks.length > 0
                     && !editor.rangeTouched
            text: qsTr("原课表周次：%1（不动上面就会原样保留）")
                      .arg(editor.originalWeeksLabel.length > 0
                           ? editor.originalWeeksLabel
                           : editor.originalWeeks.join("、"))
            font.pixelSize: 11
            color: "#90A4AE"
            wrapMode: Text.WordWrap
        }

        Label {
            Layout.columnSpan: 2
            Layout.fillWidth: true
            visible: editor.errorText.length > 0
            text: editor.errorText
            font.pixelSize: 12
            color: "#E53935"
            wrapMode: Text.WordWrap
        }
    }

    footer: RowLayout {
        spacing: 8

        Button {
            objectName: "deleteButton"
            text: editor.confirmDelete ? qsTr("确认删除") : qsTr("删除")
            visible: editor.editId > 0
            flat: true
            Material.foreground: "#E53935"
            onClicked: {
                if (!editor.confirmDelete) {
                    // 第一下只是抬手问一句，3 秒内不点就复位
                    editor.confirmDelete = true
                    confirmTimer.restart()
                    return
                }
                courseModel.removeCourse(editor.editId)
                editor.close()
            }
        }

        Timer {
            id: confirmTimer
            interval: 3000
            onTriggered: editor.confirmDelete = false
        }

        Item { Layout.fillWidth: true }

        Button {
            text: qsTr("取消")
            flat: true
            onClicked: editor.close()
        }

        Button {
            text: qsTr("保存")
            highlighted: true
            onClicked: editor.submit()
        }
    }
}

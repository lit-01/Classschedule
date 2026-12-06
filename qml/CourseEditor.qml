import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

// 课程编辑：新建 / 修改 / 删除都在这一个框里。
//   - 点课表上没课的地方进来 → 新建，位置（星期 + 大节）已经定好，只要填课的内容
//   - 长按已有的卡片进来 → 修改，内容全都填好了，下面会多出一个「删除」
// 节次不给选：它由手指落在哪一格决定，框里只把结果告诉你。
Dialog {
    id: editor

    // 正在改哪一门。-1 = 新建
    property int editId: -1

    // 由 Main.qml 传进来：整学期到第几周、现在第几周（「仅这一天」要用）
    property int totalWeeks: 20
    property int currentWeek: 1

    // 这门课占哪几个大节。新建时由点中的格子给，改课时照搬原来的。
    // 界面上只读 —— 位置是手指点出来的，不是在下拉里挑的。
    property int anchorStart: 1
    property int anchorEnd: 1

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

    // 类型：课表 PDF 里用 ★ ☆ ◆ ■ 标的那几种，加上「未标注」（存空串）
    readonly property var categoryOptions: [
        qsTr("未标注"), qsTr("理论"), qsTr("实验"), qsTr("上机"), qsTr("实践")
    ]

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

    // 只读的节次说明：「第 2 大节 · 10:00-11:40」。
    // 时间来自 sectionTimes（长按左侧栏能改），不写死在这儿。
    readonly property string sectionText: {
        const a = editor.anchorStart
        const b = editor.anchorEnd
        const span = (a === b) ? String(a) : (a + "—" + b)
        const slots = sectionTimes.times
        const t = (slots && slots[a - 1]) ? (" · " + slots[a - 1]) : ""
        return qsTr("第 %1 大节%2").arg(span).arg(t)
    }

    modal: true
    anchors.centerIn: parent
    width: 340
    padding: 16
    title: editor.editId > 0 ? qsTr("编辑课程") : qsTr("添加课程")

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

        const s = Math.max(1, Math.min(courseModel.maxSections, section))
        editor.anchorStart = s
        editor.anchorEnd = s

        nameField.text = ""
        teacherField.text = ""
        roomField.text = ""
        dayBox.currentIndex = (day >= 1 && day <= 7) ? day - 1 : 0
        // 默认「理论」——绝大多数课都是，实验 / 上机自己切
        categoryBox.currentIndex = 1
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

        editor.anchorStart = c.startSection
        editor.anchorEnd = c.endSection

        nameField.text = c.name
        teacherField.text = c.teacher
        roomField.text = c.room
        dayBox.currentIndex = c.day - 1
        categoryBox.currentIndex = editor.categoryIndex(c.category)
        startWeekBox.currentIndex = Math.max(0, Math.min(25, c.startWeek))
        endWeekBox.currentIndex = Math.max(0, Math.min(25, c.endWeek))
        weekTypeBox.currentIndex = c.weekType

        // 反推该落在哪个范围档上，让用户一眼看懂这门课是怎么排的
        rangeBox.currentIndex = editor.detectRange(c)

        editor.open()
    }

    // 类别字符串 → 下拉下标。认不出来的（老数据里可能有别的写法）就先算「未标注」
    function categoryIndex(cat) {
        if (!cat || cat.length === 0)
            return 0
        for (let i = 1; i < editor.categoryOptions.length; ++i) {
            if (editor.categoryOptions[i] === cat)
                return i
        }
        return 0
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
        let weeksLabel = ""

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

            // 原来就是断开的周次，而且用户没动范围 —— 原样保留，
            // 别拿 start/end 重算把中间那段丢了
            if (!editor.rangeTouched && editor.originalWeeks.length > 0) {
                weeks = editor.originalWeeks
                startWeek = weeks[0]
                endWeek = weeks[weeks.length - 1]
                weeksLabel = editor.originalWeeksLabel
            }
        }

        const catIndex = categoryBox.currentIndex
        const data = {
            "name": nameField.text.trim(),
            "teacher": teacherField.text.trim(),
            "room": roomField.text.trim(),
            "category": catIndex > 0 ? editor.categoryOptions[catIndex] : "",
            // 节次是点出来的，不是选的：原样带回去，只可能被星期改掉横向位置
            "day": dayBox.currentIndex + 1,
            "startSection": editor.anchorStart,
            "endSection": editor.anchorEnd,
            "startWeek": startWeek,
            "endWeek": endWeek,
            "weekType": weekType,
            "weeks": weeks,
            "weeksLabel": weeksLabel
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
            text: qsTr("类型")
            Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
        }
        ComboBox {
            id: categoryBox
            Layout.fillWidth: true
            model: editor.categoryOptions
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

        // ---------- 节次：只读，位置由点在哪一格决定 ----------
        Label {
            text: qsTr("节次")
            Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
        }
        Label {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            text: editor.sectionText
            font.pixelSize: 13
            color: "#37474F"
            elide: Text.ElideRight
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

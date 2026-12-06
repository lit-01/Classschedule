import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

// 课程编辑：新建 / 修改 / 删除都在这一个框里。
//   - 点课表上没课的地方进来 → 新建，位置（星期 + 大节）已经定好，只要填课的内容
//   - 长按已有的卡片进来 → 修改，内容全都填好了，下面会多出一个「删除」
// 星期和节次都不给选：由手指落在哪一格决定，写在标题旁边告诉你。
Dialog {
    id: editor

    // 正在改哪一门。-1 = 新建
    property int editId: -1

    // 由 Main.qml 传进来：整学期到第几周、现在第几周（「仅这一天」要用）
    property int totalWeeks: 20
    property int currentWeek: 1

    // 这门课排在哪。新建时由点中的格子给，改课时照搬原来的。
    // 界面上只读、也不占表单的行 —— 位置是手指点出来的，不是在下拉里挑的，
    // 所以跟节次一起挂在标题旁边（见 positionText）。
    property int anchorDay: 1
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

    // 删除只作用在「哪几周」这个范围上，默认就是本周 ——
    // 想停一周课，进来按两下就完事；想一次删一段，把两个框改了再删。
    // weekOptions 的下标正好等于周号（0 那个是「—」），所以直接拿下标当周号。
    readonly property int deleteFromWeek: Math.max(1, Math.min(delFromBox.currentIndex,
                                                               delToBox.currentIndex))
    readonly property int deleteToWeek: Math.max(1, Math.max(delFromBox.currentIndex,
                                                             delToBox.currentIndex))

    // 删完 3 秒内给个回执（还剩下几周要上），免得看不出倒底删掉没有
    property string statusText: ""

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

    readonly property var dayNames: [qsTr("周一"), qsTr("周二"), qsTr("周三"), qsTr("周四"),
                                    qsTr("周五"), qsTr("周六"), qsTr("周日")]

    // 星期 + 节次合成一句话：「周一 · 第 2 大节 · 10:00-11:40」。
    // 这两样都是手指点出来的、进来就定了，所以不占表单的行，直接挂在标题旁边。
    // 时间来自 sectionTimes（长按左侧栏能改），不写死在这儿。
    readonly property string positionText: {
        const a = editor.anchorStart
        const b = editor.anchorEnd
        const span = (a === b) ? String(a) : (a + "—" + b)
        const day = editor.dayNames[Math.max(0, Math.min(6, editor.anchorDay - 1))]
        const slots = sectionTimes.times
        const t = (slots && slots[a - 1]) ? (" · " + slots[a - 1]) : ""
        return qsTr("%1 · 第 %2 大节%3").arg(day).arg(span).arg(t)
    }

    // 删除范围写成人话：「第 14 周」/「第 5—8 周」
    readonly property string deleteRangeText: editor.deleteFromWeek === editor.deleteToWeek
        ? qsTr("第 %1 周").arg(editor.deleteFromWeek)
        : qsTr("第 %1—%2 周").arg(editor.deleteFromWeek).arg(editor.deleteToWeek)

    // 起止框拖反了也不会删错：真要动手时上下自动对调
    function resetDeleteRange() {
        const w = Math.max(1, Math.min(25, editor.currentWeek))
        if (delFromBox) {
            delFromBox.currentIndex = w
            delToBox.currentIndex = w
        }
        editor.statusText = ""
    }

    // 按现在两个框的值，真正把这一段周次从课里摘掉
    function removeRange() {
        const from = editor.deleteFromWeek
        const to = editor.deleteToWeek

        const left = courseModel.removeWeeks(editor.editId, from, to, editor.totalWeeks)

        if (left <= 0) {
            // 一周都不剩了 —— 整门课已经从表上消失，框也该关掉
            editor.close()
            return
        }

        // 还有别的周要上：把框里的数据重新读一遍（周次已经变了），
        // 顺便告诉用户还剩几周，别让他以为只删了名字
        const keepId = editor.editId
        editor.openEdit(keepId)
        editor.statusText = from === to
            ? qsTr("已删掉第 %1 周，这门课还剩 %2 周要上").arg(from).arg(left)
            : qsTr("已删掉第 %1—%2 周，这门课还剩 %3 周要上").arg(from).arg(to).arg(left)
        statusTimer.restart()
    }

    modal: true
    anchors.centerIn: parent
    width: 340
    padding: 16

    // 标题和「星期 · 第几大节 · 时间」挤在一行。
    // 这两样都是点哪一格就定了的，没必要在表单里各占一行占位置。
    header: Item {
        implicitHeight: 64

        RowLayout {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            spacing: 10

            Label {
                text: editor.editId > 0 ? qsTr("编辑课程") : qsTr("添加课程")
                font.pixelSize: 20
                color: "#1C1B1F"
            }

            Label {
                Layout.fillWidth: true
                text: editor.positionText
                font.pixelSize: 11
                color: "#78909C"
                elide: Text.ElideRight
            }
        }
    }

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
        editor.statusText = ""

        const s = Math.max(1, Math.min(courseModel.maxSections, section))
        editor.anchorStart = s
        editor.anchorEnd = s

        nameField.text = ""
        teacherField.text = ""
        roomField.text = ""
        editor.anchorDay = (day >= 1 && day <= 7) ? day : 1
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
        editor.statusText = ""
        editor.originalWeeks = (c.weeks && c.weeks.length > 0) ? c.weeks.slice() : []
        editor.originalWeeksLabel = c.weeksLabel !== undefined ? c.weeksLabel : ""

        editor.anchorDay = c.day
        editor.anchorStart = c.startSection
        editor.anchorEnd = c.endSection

        nameField.text = c.name
        teacherField.text = c.teacher
        roomField.text = c.room
        categoryBox.currentIndex = editor.categoryIndex(c.category)
        startWeekBox.currentIndex = Math.max(0, Math.min(25, c.startWeek))
        endWeekBox.currentIndex = Math.max(0, Math.min(25, c.endWeek))
        weekTypeBox.currentIndex = c.weekType

        // 反推该落在哪个范围档上，让用户一眼看懂这门课是怎么排的
        rangeBox.currentIndex = editor.detectRange(c)

        // 删除范围默认落在本周：想停这一周的课，进来按两下删除就完了
        editor.resetDeleteRange()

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
            // 星期和节次都是点出来的，不是在下拉里挑的：原样带回去
            "day": editor.anchorDay,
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

    // 内容最多能占多高。行数一多（改已有课会多出周次 / 单双周 / 删除范围三行），
    // 小屏上整框会顶出窗口、底部按钮被切掉，所以超过这个高度就让它滚动。
    readonly property real maxContentHeight:
        Math.max(260, (editor.parent ? editor.parent.height : 820) - 220)

    contentItem: ScrollView {
        id: contentScroll

        width: editor.availableWidth
        contentWidth: availableWidth
        implicitHeight: Math.min(content.implicitHeight, editor.maxContentHeight)
        ScrollBar.horizontal.policy: ScrollBar.AlwaysOff

        ColumnLayout {
            id: content
            width: contentScroll.availableWidth
            spacing: 0

            GridLayout {
                columns: 2
                columnSpacing: 10
                rowSpacing: 8
                width: content.width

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

            // 星期和节次不在表单里 —— 它们跟标题一起写在上面那行了，
            // 因为改课的时候这两样本来就该跟着课走，不留一行下拉给人乱挪。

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

            // 只有选「自定义」才露出起止周。单双周挤在同一行 ——
            // 编辑框本来就长，多一行小屏上就得滚动才看得见「删除范围」。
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
                    Layout.preferredWidth: 70
                    // Material 的 ComboBox 左右各留一大截给浮动标签，
                    // 不压下来的话「16」会被箭头挤掉一半只剩「1」
                    leftPadding: 6
                    rightPadding: 0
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
                    Layout.preferredWidth: 70
                    leftPadding: 5
                    rightPadding: 8
                    model: editor.weekOptions
                    displayText: editor.weekOptions[currentIndex] === 0
                                 ? "—" : String(editor.weekOptions[currentIndex])
                }
                ComboBox {
                    id: weekTypeBox
                    Layout.fillWidth: true
                    Layout.minimumWidth: 74
                    leftPadding: 5
                    rightPadding: 8
                    model: [qsTr("每周"), qsTr("单周"), qsTr("双周")]
                }
            }

            // ---------- 删除范围：只删这一段的课，别的周照上 ----------
            // 默认本周。停一周课不用改这里，直接按「删除」；
            // 想一次删一段，把两个框改成想要的起止再删。
            Label {
                text: qsTr("删除范围")
                Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                visible: editor.editId > 0
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 4
                visible: editor.editId > 0

                ComboBox {
                    id: delFromBox
                    Layout.preferredWidth: 94
                    leftPadding: 5
                    rightPadding: 8
                    model: editor.weekOptions
                    displayText: qsTr("%1 周").arg(editor.weekOptions[currentIndex])
                }
                Label {
                    text: "—"
                    color: "#90A4AE"
                }
                ComboBox {
                    id: delToBox
                    Layout.preferredWidth: 94
                    leftPadding: 5
                    rightPadding: 8
                    model: editor.weekOptions
                    displayText: qsTr("%1 周").arg(editor.weekOptions[currentIndex])
                }
                Item { Layout.fillWidth: true }
            }

            Label {
                Layout.columnSpan: 2
                Layout.fillWidth: true
                visible: editor.editId > 0
                text: qsTr("只会删掉 %1 的课，其他周照旧；删空才整门消失。")
                          .arg(editor.deleteRangeText)
                font.pixelSize: 11
                color: "#90A4AE"
                wrapMode: Text.WordWrap
            }

            // 删完的回执
            Label {
                Layout.columnSpan: 2
                Layout.fillWidth: true
                visible: editor.statusText.length > 0
                text: editor.statusText
                font.pixelSize: 11
                color: "#2E7D32"
                wrapMode: Text.WordWrap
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
                // 第二下才真删 —— 只删「删除范围」里那几周，不是整门课
                editor.removeRange()
            }
        }

        Timer {
            id: confirmTimer
            interval: 3000
            onTriggered: editor.confirmDelete = false
        }

        Timer {
            id: statusTimer
            interval: 5000
            onTriggered: editor.statusText = ""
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

import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import QtQuick.Controls as QQC
import org.kde.plasma.plasmoid
import org.kde.plasma.plasma5support as Support

PlasmoidItem {
    id: app
    property var stats: [{rows:[]},{rows:[]}]
    property bool busy: false
    property bool failed: false
    property double now: Date.now()
    function reading(i) {
        return stats[i].rows.find(r => Number.isFinite(r.left) && (!r.reset || r.reset*1000 > now))
    }
    function pct(i) {
        const row = reading(i)
        return row ? row.left + "%" : ""
    }
    function refresh(force) {
        if(busy)return
        busy=true
        reader.connectSource('python3 "$HOME/.local/share/plasma/plasmoids/local.pocket.autousage/contents/scripts/usage.py" '+(force?'refresh':'read'))
    }
    Support.DataSource {
        id: reader
        engine: "executable"
        onNewData: function(source,data) {
            disconnectSource(source)
            try {
                const result=JSON.parse(data.stdout)
                if(result.length!==2)throw Error()
                app.stats=result
                app.failed=false
            } catch(e){app.failed=true}
            app.now=Date.now()
            app.busy=false
        }
    }
    Timer {interval:60000; running:true; repeat:true; triggeredOnStart:true; onTriggered:app.refresh(false)}
    onExpandedChanged: if(app.expanded)refresh(false)
    preferredRepresentation: compactRepresentation
    toolTipMainText:"Pocket Usage"
    function summary(i) {
        const value = pct(i)
        const name = i === 0 ? "Codex" : "Claude Code"
        return value ? name + " · " + reading(i).label + " · " + value + " left" : ""
    }
    toolTipSubText: [summary(0), summary(1)].filter(Boolean).join("\n")
    compactRepresentation: MouseArea {
        Layout.minimumWidth: indicators.implicitWidth
        Layout.preferredWidth: indicators.implicitWidth
        Layout.maximumWidth: indicators.implicitWidth
        onClicked: app.expanded = !app.expanded
        Row {
            id: indicators
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 12
            Repeater {
                model: 2
                Row {
                    required property int index
                    readonly property string percentage: app.pct(index)
                    visible: percentage.length > 0
                    spacing: 4
                    height: 20
                    Image {
                        anchors.verticalCenter: parent.verticalCenter
                        source: index ? "claude.svg" : "codex.svg"
                        sourceSize: Qt.size(13,13)
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: parent.percentage
                        color: Kirigami.Theme.textColor
                        font.pixelSize: 12
                        font.weight: Font.Medium
                    }
                }
            }
        }
    }
    fullRepresentation: Rectangle {
        id: popup
        implicitWidth:344;implicitHeight:body.implicitHeight+body.y+12
        Layout.minimumWidth:344
        Layout.preferredWidth:344
        Layout.maximumWidth:344
        Layout.minimumHeight:body.implicitHeight+body.y+12
        Layout.preferredHeight:Layout.minimumHeight
        Layout.maximumHeight:Layout.minimumHeight
        color:"#252729"
        radius:18
        Dots {anchors.fill:parent}
        Rectangle {anchors.fill:parent;radius:18;color:"transparent";border.color:"#505456"}
        Column {
            id:body
            width:parent.width-24
            x:12; y:16
            spacing:12
            Text {x:16;height:24;verticalAlignment:Text.AlignVCenter;text:"Usage remaining";color:"#edf0ed";font.family:"Noto Sans";font.pixelSize:16;font.weight:Font.DemiBold}
            Repeater {
                model:2
                Provider {
                    required property int index
                    width:body.width
                    claude:index===1
                    account:app.stats[index]
                    now:app.now
                }
            }
            RowLayout {
                x:16; width:parent.width-32; height:20; spacing:8
                Text {
                    Layout.fillWidth:true
                    font.family:"Noto Sans";color:"#d9dfdc";font.pixelSize:12
                    text:app.busy?"Checking usage…":app.failed?"Could not update":app.stats[0].offline?"Codex offline": "Checked "+Qt.formatTime(new Date(app.now),"h:mm AP")
                }
                QQC.AbstractButton {
                    implicitWidth:contentItem.implicitWidth; implicitHeight:20; padding:0
                    enabled:!app.busy
                    contentItem: Text {text:"↻  Refresh";font.family:"Noto Sans";color:"#edf0ed";font.pixelSize:12;horizontalAlignment:Text.AlignHCenter;verticalAlignment:Text.AlignVCenter}
                    onClicked:app.refresh(true)
                }
            }
        }
    }
}

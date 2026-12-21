import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC

Rectangle {
    id: card
    required property bool claude
    required property var account
    required property double now
    readonly property string name:claude?"Claude Code":"Codex"
    readonly property string plan:(claude?"":"ChatGPT ")+(account.plan||"")
    readonly property string url:claude?"https://claude.ai/settings/billing":"https://chatgpt.com/#settings/Subscription"
    readonly property var windows: account.rows.filter(row => row.left != null)
    readonly property int inset:16
    readonly property int gap:12
    readonly property int billingHeight:36
    height:stack.y+stack.implicitHeight+1
    color:"#1c1e20";radius:14;border.color:"#434647"
    component Label: Text {font.family:"Noto Sans";color:"#edf0ed";font.pixelSize:12}
    component Link: QQC.AbstractButton {
        padding:0;implicitHeight:28
        implicitWidth:contentItem.implicitWidth
        contentItem: Label {text:parent.text;verticalAlignment:Text.AlignVCenter;font.underline:parent.hovered || text==="Billing";color:"#d4dfda"}
    }
    Rectangle {
        anchors.bottom:parent.bottom;anchors.bottomMargin:1
        x:1;width:parent.width-2;height:card.billingHeight
        bottomLeftRadius:13;bottomRightRadius:13;color:"#252729"
        Rectangle {width:parent.width;height:1;color:"#373a3b"}
    }
    Column {
        id:stack
        x:card.inset;y:card.inset;width:parent.width-2*card.inset;spacing:card.gap
        RowLayout {
            width:parent.width;spacing:8;height:20
            Image {source:card.claude?"claude.svg":"codex.svg";sourceSize:Qt.size(16,16)}
            Label {text:card.name;font.pixelSize:14;font.weight:Font.DemiBold}
            Label {text:card.account.plan?card.plan:"";color:"#b5bab9"}
            Item {Layout.fillWidth:true}
            Label {color:"#b5bab9";font.pixelSize:11
                text:card.account.stamp && card.now-card.account.stamp*1000>360000 ?
                    Qt.formatDateTime(new Date(card.account.stamp*1000),"MMM d, h:mm AP"):""}
        }
        Label {
            visible: card.windows.length === 0
            color: "#b3baba"
            text: card.claude ? "Waiting for Claude Code usage" : "Usage unavailable"
        }
        Repeater {
            model:card.windows
            Column {
                required property var modelData
                width:stack.width;spacing:4
                RowLayout {
                    width:parent.width;height:16;spacing:8
                    Label {text:modelData.label+" allowance";Layout.fillWidth:true}
                    Label {text:modelData.left+"% left";font.weight:Font.DemiBold}
                }
                Rectangle {
                    width:parent.width;height:8;radius:4;color:"#3b3e40"
                    Dots {meter:true;width:Math.round(parent.width*(modelData.left||0)/100);height:8;visible:width>0}
                }
                Label {
                    height:16;verticalAlignment:Text.AlignVCenter
                    color:"#b3baba";font.pixelSize:12
                    text: {
                        if(!modelData.reset)return "Refresh time unavailable"
                        const d=new Date(modelData.reset*1000)
                        const day=d.toDateString()===new Date(card.now).toDateString()?"today":Qt.formatDate(d,"dddd")
                        return "Refreshes "+day+" at "+Qt.formatTime(d,"h:mm AP")
                    }
                }
            }
        }
        RowLayout {
            width:parent.width;height:card.billingHeight;spacing:8
            Label {
                Layout.fillWidth:true
                color:"#d4dfda"
                text: {
                    const date=card.account.periodEnd || card.account.estimate
                    if (!date) return "View subscription details"
                    const prefix=card.account.periodEnd?"Period ends ":"Estimated renewal "
                    return prefix+Qt.formatDate(new Date(date*1000),"MMM d, yyyy")
                }
            }
            Link {text:"Billing";onClicked:Qt.openUrlExternally(card.url)}
        }
    }
}

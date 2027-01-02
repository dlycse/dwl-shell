import QtQuick 2.15
import QtQml 2.15
import SddmComponents 2.0

Rectangle {
    id: root
    width: 1280
    height: 800
    color: "#101018"

    property date now: new Date()
    property string message: ""

    function login() {
        if (username.text.length === 0) {
            message = "Escribe tu usuario para continuar";
            username.forceActiveFocus();
            return;
        }
        message = "";
        sddm.login(username.text, password.text, session.index);
    }

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: root.now = new Date()
    }

    Image {
        anchors.fill: parent
        source: "background.svg"
        fillMode: Image.PreserveAspectCrop
        smooth: true
    }

    Rectangle {
        anchors.fill: parent
        color: "#101018"
        opacity: 0.24
    }

    Rectangle {
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        width: parent.width * 0.52
        gradient: Gradient {
            GradientStop { position: 0.0; color: "#101018" }
            GradientStop { position: 1.0; color: "#101018" }
        }
        opacity: 0.18
    }

    Text {
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.margins: 54
        text: "MANGO / OBSIDIAN"
        color: "#8b7cf6"
        font.family: "JetBrainsMono Nerd Font"
        font.pixelSize: 14
        font.bold: true
        font.letterSpacing: 2
    }

    Column {
        anchors.left: parent.left
        anchors.leftMargin: Math.max(32, parent.width * 0.056)
        anchors.verticalCenter: parent.verticalCenter
        width: Math.min(570, parent.width * 0.45)
        spacing: 12

        Text {
            width: parent.width
            text: root.now.toLocaleTimeString(Qt.locale("es_ES"), "hh:mm ap")
            color: "#d8dce8"
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: Math.min(92, Math.max(48, parent.width * 0.16))
            font.bold: true
        }
        Text {
            width: parent.width
            text: root.now.toLocaleDateString(Qt.locale("es_ES"), "dddd, d 'de' MMMM 'de' yyyy")
            color: "#a6adc8"
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: 18
            elide: Text.ElideRight
        }
        Item {
            width: 1
            height: 18
        }
        Rectangle {
            width: 74
            height: 4
            radius: 2
            color: "#39c6d6"
        }
        Item {
            width: 1
            height: 12
        }
        Text {
            width: parent.width
            text: "Un escritorio rápido y moderno"
            color: "#d8dce8"
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: Math.min(24, Math.max(16, parent.width * 0.042))
            lineHeight: 1.25
            wrapMode: Text.WordWrap
        }
    }

    Rectangle {
        id: card
        width: Math.min(430, parent.width * 0.36)
        height: Math.min(620, parent.height - 80)
        anchors.right: parent.right
        anchors.rightMargin: Math.max(32, parent.width * 0.056)
        anchors.verticalCenter: parent.verticalCenter
        radius: 26
        color: "#181824"
        opacity: 0.96
        border.color: "#3b3b52"
        border.width: 1
        clip: true

        Rectangle {
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.right: parent.right
            height: 4
            radius: 2
            color: "#8b7cf6"
        }

        Flickable {
            anchors.fill: parent
            anchors.margins: 28
            contentWidth: width
            contentHeight: loginColumn.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            Column {
                id: loginColumn
                width: parent.width
                spacing: 10

                Text {
                    width: parent.width
                    text: "Lycs shell"
                    color: "#8b7cf6"
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 13
                    font.bold: true
                    font.letterSpacing: 2
                }
                Text {
                    width: parent.width
                    text: "Tu espacio. Tu ritmo."
                    color: "#d8dce8"
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 25
                    font.bold: true
                    elide: Text.ElideRight
                }
                Item { width: 1; height: 8 }

                Text {
                    width: parent.width
                    text: "USUARIO"
                    color: "#a6adc8"
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 11
                }
                Rectangle {
                    width: parent.width
                    height: 48
                    radius: 12
                    color: "#101018"
                    border.color: username.activeFocus ? "#8b7cf6" : "#3b3b52"
                    border.width: 1
                    TextInput {
                        id: username
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14
                        anchors.verticalCenter: parent.verticalCenter
                        text: userModel.lastUser
                        color: "#d8dce8"
                        selectedTextColor: "#101018"
                        selectionColor: "#8b7cf6"
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: 16
                        selectByMouse: true
                        clip: true
                        focus: true
                        KeyNavigation.tab: password
                        Keys.onReturnPressed: password.forceActiveFocus()
                        Keys.onEnterPressed: password.forceActiveFocus()
                    }
                }

                Text {
                    width: parent.width
                    text: "CONTRASEÑA"
                    color: "#a6adc8"
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 11
                }
                Rectangle {
                    width: parent.width
                    height: 48
                    radius: 12
                    color: "#101018"
                    border.color: password.activeFocus ? "#8b7cf6" : "#3b3b52"
                    border.width: 1
                    TextInput {
                        id: password
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14
                        anchors.verticalCenter: parent.verticalCenter
                        color: "#d8dce8"
                        selectedTextColor: "#101018"
                        selectionColor: "#8b7cf6"
                        echoMode: TextInput.Password
                        passwordCharacter: "•"
                        selectByMouse: true
                        clip: true
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: 16
                        KeyNavigation.tab: session
                        Keys.onReturnPressed: root.login()
                        Keys.onEnterPressed: root.login()
                        Keys.onEscapePressed: password.text = ""
                    }
                }

                Text {
                    width: parent.width
                    height: root.message.length > 0 ? implicitHeight : 0
                    visible: root.message.length > 0
                    text: root.message
                    color: "#f07178"
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 12
                    wrapMode: Text.WordWrap
                }

                Rectangle {
                    width: parent.width
                    height: 50
                    radius: 12
                    color: "#8b7cf6"
                    Text {
                        anchors.centerIn: parent
                        text: "Entrar  →"
                        color: "#101018"
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: 16
                        font.bold: true
                    }
                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: parent.color = "#a493ff"
                        onExited: parent.color = "#8b7cf6"
                        onClicked: root.login()
                    }
                }

                Row {
                    width: parent.width
                    spacing: 10
                    Text {
                        width: 62
                        height: 42
                        text: "SESIÓN"
                        color: "#a6adc8"
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: 11
                        verticalAlignment: Text.AlignVCenter
                    }
                    ComboBox {
                        id: session
                        width: parent.width - 72
                        height: 42
                        model: sessionModel
                        index: sessionModel.lastIndex
                        color: "#101018"
                        borderColor: "#3b3b52"
                        focusColor: "#8b7cf6"
                        hoverColor: "#565568"
                        menuColor: "#181824"
                        textColor: "#d8dce8"
                        font.pixelSize: 13
                        KeyNavigation.tab: username
                    }
                }

                Row {
                    width: parent.width
                    spacing: 8

                    Rectangle {
                        width: (parent.width - 16) / 3
                        height: 34
                        radius: 9
                        color: "#292938"
                        visible: sddm.canSuspend
                        Text {
                            anchors.centerIn: parent
                            text: "Suspender"
                            color: "#d8dce8"
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 11
                            elide: Text.ElideRight
                        }
                        MouseArea {
                            anchors.fill: parent
                            onClicked: sddm.suspend()
                        }
                    }
                    Rectangle {
                        width: (parent.width - 16) / 3
                        height: 34
                        radius: 9
                        color: "#292938"
                        visible: sddm.canReboot
                        Text {
                            anchors.centerIn: parent
                            text: "Reiniciar"
                            color: "#d8dce8"
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 11
                            elide: Text.ElideRight
                        }
                        MouseArea {
                            anchors.fill: parent
                            onClicked: sddm.reboot()
                        }
                    }
                    Rectangle {
                        width: (parent.width - 16) / 3
                        height: 34
                        radius: 9
                        color: "#292938"
                        visible: sddm.canPowerOff
                        Text {
                            anchors.centerIn: parent
                            text: "Apagar"
                            color: "#f07178"
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 11
                            elide: Text.ElideRight
                        }
                        MouseArea {
                            anchors.fill: parent
                            onClicked: sddm.powerOff()
                        }
                    }
                }
            }
        }
    }

    Text {
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        anchors.margins: 54
        text: "MangoWM · Wayland"
        color: "#6c7086"
        font.family: "JetBrainsMono Nerd Font"
        font.pixelSize: 12
    }

    Text {
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: 54
        width: Math.min(600, parent.width * 0.45)
        text: __sddm_errors
        visible: __sddm_errors !== ""
        color: "#f07178"
        font.family: "JetBrainsMono Nerd Font"
        font.pixelSize: 11
        wrapMode: Text.WordWrap
        horizontalAlignment: Text.AlignRight
    }

    Connections {
        target: sddm
        onLoginFailed: {
            root.message = "Usuario o contraseña incorrectos";
            password.text = "";
            password.forceActiveFocus();
        }
    }
}

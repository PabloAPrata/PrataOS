import QtQuick

QtObject {
    id: simulation
    enum Scenario { Normal, NoDisks, Incompatible, Busy, TooSmall, Failure, Interrupted, Disconnected, Indeterminate }
    readonly property var scenarios: [Simulation.Normal, Simulation.NoDisks, Simulation.Incompatible,
        Simulation.Busy, Simulation.TooSmall, Simulation.Failure, Simulation.Interrupted,
        Simulation.Disconnected, Simulation.Indeterminate]
    property int scenario: Simulation.Normal
    property int tick: 0
    property int tickInterval: 650
    property string outcome: ""
    signal finished()
    readonly property var disks: {
        if (scenario === Simulation.NoDisks)
            return []
        return [
            { name: "Fanxiang S660", size: "2 TB", bus: "NVMe", kind: "nvme", key: "64F2", state: "ready" },
            { name: scenario === Simulation.Busy ? "Seagate BarraCuda" : "Crucial MX500",
              size: scenario === Simulation.Busy ? "1 TB" : scenario === Simulation.TooSmall ? "4 GB" : "500 GB",
              bus: "SATA", kind: scenario === Simulation.Busy ? "hdd" : "ssd", key: "A19C",
              state: scenario === Simulation.Busy ? "busy"
                    : scenario === Simulation.TooSmall ? "small" : "ready" },
            { name: "PrataOS Live", size: "32 GB", bus: "USB", kind: "usb", key: "LIVE", state: "media" }
        ]
    }
    readonly property bool indeterminate: scenario === Simulation.Indeterminate || tick === 0 || disconnected
    readonly property bool disconnected: scenario === Simulation.Disconnected && tick >= 3 && tick < 7
    readonly property bool canCancel: timer.running && tick < 3
    readonly property int stage: tick < 3 ? 0 : tick < 5 ? 1 : tick < 9 ? 2 : 3
    readonly property real progress: Math.min(1, tick / 12)

    function start() {
        tick = 0
        outcome = ""
        timer.restart()
    }

    function cancel() {
        if (!canCancel)
            return
        finish("cancelled")
    }

    function finish(result: string) {
        timer.stop()
        outcome = result
        finished()
    }

    property Timer timer: Timer {
        interval: simulation.tickInterval
        repeat: true
        onTriggered: {
            simulation.tick += 1
            if (simulation.tick === 6 && simulation.scenario === Simulation.Failure)
                simulation.finish("failed")
            else if (simulation.tick === 6 && simulation.scenario === Simulation.Interrupted)
                simulation.finish("interrupted")
            else if (simulation.tick >= 12)
                simulation.finish("success")
        }
    }
}

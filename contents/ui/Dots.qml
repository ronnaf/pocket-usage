import QtQuick
Canvas {
    property bool meter: false
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()
    onPaint: {
        const c=getContext("2d"), step=meter?1:2
        const b=[0,8,2,10,12,4,14,6,3,11,1,9,15,7,13,5]
        c.fillStyle=meter?"#3b3e40":"#252729"
        c.clearRect(0,0,width,height)
        const radius=meter?4:18
        c.save()
        c.beginPath()
        c.roundedRect(0,0,width,height,radius,radius)
        c.clip()
        c.fillRect(0,0,width,height)
        c.fillStyle="#c7d4cd"
        function star(a,d){return Math.max(0,1-Math.sqrt(Math.abs(a))-Math.sqrt(Math.abs(d)))*5}
        function bell(x){return Math.exp(-x*x)}
        for(let y=0;y<height/step;y++) for(let x=0;x<width/step;x++){
            const u=x*step/width,v=y*step/height
            const arc=Math.sqrt(Math.pow((u-.94)*1.55,2)+Math.pow((v-.24)*1.8,2))
            const fold=bell((u-.12-.23*Math.cos(v*9+1.55))/.105)*bell((v-.52)/.21)*Math.min(1,Math.max(0,(height-y*step-44)/32))
            const tone=meter ? .34+u*1.25:star((u-.83)/.103,(v-.056)/.052)+star((u-.933)/.045,(v-.035)/.024)+.75*bell((arc-.408)/.065)+.38*fold+.17*bell((arc-.4)/.16)
            if(tone>(b[(y%4)*4+x%4]+.5)/16)c.fillRect(x*step,y*step,step,step)
        }
        c.restore()
    }
}

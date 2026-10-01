Extension { #name : 'OSWorldRenderer' }

{ #category : '*OpenPonk-ClassEditor' }
OSWorldRenderer >> windowScaleFactor [
	^ osWindow
		ifNil: [
			(OSEnvironment current at: 'OPENPONK_SCALE' ifAbsent: [ nil ])
				ifNotNil: [ :str | str asNumber max: 1 ]
				ifNil: [
					| scale |
					scale := 1.
					SDL2 initVideo.
					ExternalAddress allocateMemoryOfSizes: #(4 4 4) during: [ :d :h :v |
						(SDL2 getDisplay: 0 ddpi: d hdpi: h vdpi: v) = 0 ifTrue: [
							| maxDpi |
							maxDpi := (d floatAt: 1) max: ((h floatAt: 1) max: (v floatAt: 1)).
							scale := (maxDpi / OSSDL2BackendWindow screenScaleFactorBaseDPI roundTo: 0.05) max: 1 ] ].
					scale ] ]
		ifNotNil: [ osWindow screenScaleFactor max: 1 ]
]

{ #category : '*OpenPonk-ClassEditor' }
OSWorldRenderer >> doActivate [
	| attributes initialExtent scale |
	scale := self windowScaleFactor.
	self class canvasScaleFactor: scale.
	initialExtent := world worldState realWindowExtent ifNil: [
		                 self class defaultExtent ].

	attributes := OSWindowAttributes new.
	attributes
		extent: (initialExtent * scale) rounded;
		title: self defaultWindowTitle;
		windowCentered: true;
		icon: self defaultWindowIcon.

	display := Form extent: (initialExtent * scale) rounded depth: 32.
	world extent: initialExtent.

	driver := self pickMostSuitableWindowDriver.
	attributes preferableDriver: driver.
	osWindow := OSWindow
		            createWithAttributes: attributes
		            eventHandler: (OSWindowMorphicEventHandler for: world).

	driver afterMainPharoWindowCreated: osWindow.
	driver
		afterSetWindowTitle: self defaultWindowTitle
		onWindow: osWindow.
	driver startUp: true.

	world worldState doFullRepaint.
	world displayWorld.

	OSWindowClipboard new beDefault.

	osWindow focus
]

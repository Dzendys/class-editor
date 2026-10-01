Extension { #name : 'OSSDL2BackendWindow' }

{ #category : '*OpenPonk-ClassEditor' }
OSSDL2BackendWindow >> fetchDPI [
	| displayIndex newDiagonalDPI newScreenScaleFactor |
	"In OS X disable the computation of a DPI based scale factor. These values
	are completely wrong and we are getting scale factors that are very large
	even in non-retina display. This workaround does not affect the support for
	retina display because that is handled by fetching the size of the drawing surface."
	OSPlatform current isMacOSX ifTrue: [
		diagonalDPI := verticalDPI := horizontalDPI := self screenScaleFactorBaseDPI.
		screenScaleFactor := 1.0.
		^ false
	].

	displayIndex := sdl2Window getDisplayIndex.
	displayIndex < 0 ifTrue: [ ^ false ].

	ExternalAddress 
		allocateMemoryOfSizes: #(4 4 4)
		during: [ :ddpi :hdpi :vdpi |
			| hdpiVal vdpiVal ddpiVal maxDpi |
			(SDL2 getDisplay: displayIndex ddpi: ddpi hdpi: hdpi vdpi: vdpi) = 0 
				ifFalse: [ ^ false ].

			ddpiVal := ddpi floatAt: 1.
			hdpiVal := hdpi floatAt: 1.
			vdpiVal := vdpi floatAt: 1.
			maxDpi := ddpiVal max: (hdpiVal max: vdpiVal).
			newDiagonalDPI := maxDpi.
			"Allow automatic scale of factor increments of 5%. We need to
			round due to precision issues which may result in an almost 1 scale factor, but not exactly one.
			This has to be at least a divisor of 25% which are normal scale factor increments that are selectable in Windows.
			"
			newScreenScaleFactor := (OSEnvironment current at: 'OPENPONK_SCALE' ifAbsent: [ nil ])
				ifNotNil: [ :str | str asNumber ]
				ifNil: [ newDiagonalDPI / self screenScaleFactorBaseDPI roundTo: 0.05 ].
			(screenScaleFactor closeTo: newScreenScaleFactor) ifTrue: [ ^ false ].

			horizontalDPI := hdpiVal.
			verticalDPI := vdpiVal.
			diagonalDPI := newDiagonalDPI.
			screenScaleFactor := newScreenScaleFactor			
	].

	^ true
]

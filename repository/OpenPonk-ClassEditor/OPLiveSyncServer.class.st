"
I am an embedded HTTP server providing a hardened live JSON REST API for external tools and AI agents (such as MCP servers) to inspect, query, verify, and inject elements into the running OpenPonk GUI at runtime.
"
Class {
	#name : 'OPLiveSyncServer',
	#superclass : 'Object',
	#instVars : [
		'server',
		'port',
		'activeHighlighters'
	],
	#classVars : [
		'Default',
		'RestartAfterSnapshot'
	],
	#category : 'OpenPonk-ClassEditor-LiveSync',
	#package : 'OpenPonk-ClassEditor',
	#tag : 'LiveSync'
}

{ #category : 'lifecycle' }
OPLiveSyncServer class >> cleanupOrphanedServers [

	| targetPorts |
	targetPorts := Set with: 9099 with: self configuredPort.
	Default ifNotNil: [ :d | targetPorts add: d port ].
	OPLiveSyncZnServer allSubInstances do: [ :srv |
		[ srv stop: true ] on: Error do: [ :e | ] ].
	ZnServer allSubInstances do: [ :srv |
		(targetPorts includes: srv port) ifTrue: [
			[ srv stop: true ] on: Error do: [ :e | ] ] ]
]

{ #category : 'accessing' }
OPLiveSyncServer class >> configuredPort [

	| envVal parsed |
	envVal := OSEnvironment current at: 'OPENPONK_LIVESYNC_PORT' ifAbsent: [ nil ].
	envVal ifNil: [ ^ 9099 ].
	envVal trimBoth ifEmpty: [ ^ 9099 ].
	parsed := [ envVal trimBoth asInteger ] on: Error do: [ :e | nil ].
	^ (parsed notNil and: [ parsed > 0 ])
		  ifTrue: [ parsed ]
		  ifFalse: [ 9099 ]
]

{ #category : 'accessing' }
OPLiveSyncServer class >> default [

	^ Default ifNil: [ Default := self new ]
]

{ #category : 'class initialization' }
OPLiveSyncServer class >> initialize [

	SessionManager default registerToolClassNamed: self name
]

{ #category : 'testing' }
OPLiveSyncServer class >> isPortAvailable: aPort [

	| testSocket |
	testSocket := nil.
	^ [
		[
			testSocket := Socket newTCP.
			[ testSocket setOption: 'SO_REUSEADDR' value: (OSPlatform current isWindows ifTrue: [ 0 ] ifFalse: [ 1 ]) ] on: Error do: [ :e | ].
			testSocket bindTo: #[ 127 0 0 1 ] port: aPort.
			true ]
			on: Error
			do: [ :ex | false ] ]
		ensure: [
			testSocket ifNotNil: [
				[ testSocket closeAndDestroy ] on: Error do: [ :e | ] ] ]
]

{ #category : 'lifecycle' }
OPLiveSyncServer class >> isRunning [

	^ Default isNotNil and: [ Default isRunning ]
]

{ #category : 'testing' }
OPLiveSyncServer class >> shouldAutoStart [

	| autostart |
	autostart := OSEnvironment current
		             at: 'OPENPONK_LIVESYNC_AUTOSTART'
		             ifAbsent: [ nil ].
	autostart ifNotNil: [ :raw |
		| normalized |
		normalized := raw trimBoth asLowercase.
		(normalized = '1' or: [ normalized = 'true' ]) ifTrue: [ ^ true ].
		(normalized = '0' or: [ normalized = 'false' ]) ifTrue: [ ^ false ] ].
	^ Smalltalk isInteractive
]

{ #category : 'system startup' }
OPLiveSyncServer class >> shutDown: quitting [

	| wasRunning |
	wasRunning := self isRunning.
	RestartAfterSnapshot := quitting not and: [ wasRunning ].
	self stop.
	self cleanupOrphanedServers
]

{ #category : 'lifecycle' }
OPLiveSyncServer class >> start [

	^ self default start
]

{ #category : 'lifecycle' }
OPLiveSyncServer class >> startOn: aPort [

	^ self default startOn: aPort
]

{ #category : 'lifecycle' }
OPLiveSyncServer class >> startOnImageStartup [

	| targetPort |
	targetPort := self configuredPort.
	self default port: targetPort.
	(self isPortAvailable: targetPort)
		ifTrue: [
			[ self start ]
				on: Error
				do: [ :ex |
					NonInteractiveTranscript stdout
						show: 'OPLiveSyncServer startup failed: ';
						show: ex messageText;
						cr ] ]
		ifFalse: [
			NonInteractiveTranscript stdout
				show: 'OPLiveSyncServer: port ';
				show: targetPort asString;
				show: ' already in use, skipping startup.';
				cr ]
]

{ #category : 'system startup' }
OPLiveSyncServer class >> startUp: resuming [

	self cleanupOrphanedServers.
	resuming ifFalse: [
		RestartAfterSnapshot == true ifTrue: [
			RestartAfterSnapshot := false.
			self startOnImageStartup ].
		^ self ].
	self shouldAutoStart ifTrue: [ self startOnImageStartup ]
]

{ #category : 'lifecycle' }
OPLiveSyncServer class >> stop [

	Default ifNotNil: [
		[ Default stop ] on: Error do: [ :e | ].
		Default := nil ]
]

{ #category : 'accessing' }
OPLiveSyncServer >> activeHighlighters [

	^ activeHighlighters ifNil: [ activeHighlighters := IdentityDictionary new ]
]

{ #category : 'helpers' }
OPLiveSyncServer >> addAttributes: attrList toClassifier: cls inModel: model [

	attrList ifNil: [ ^ OrderedCollection new ].
	^ attrList collect: [ :eachAttr |
		  | attrName typeName multStr prop resolvedType |
		  (eachAttr isKindOf: Dictionary)
			  ifTrue: [
				  attrName := (eachAttr at: 'name' ifAbsent: [ '' ]) asString trimBoth.
				  typeName := eachAttr at: 'type' ifAbsent: [ nil ].
				  multStr := eachAttr at: 'multiplicity' ifAbsent: [ nil ].
				  (multStr isNil and: [
					   (eachAttr includesKey: 'lower') or: [ eachAttr includesKey: 'upper' ] ])
					  ifTrue: [
						  | lo hi |
						  lo := eachAttr at: 'lower' ifAbsent: [ 1 ].
						  hi := eachAttr at: 'upper' ifAbsent: [ 1 ].
						  multStr := lo asString , '..' , hi asString ] ]
			  ifFalse: [
				  | str |
				  str := eachAttr asString.
				  (str includes: $:)
					  ifTrue: [
						  | rhs |
						  attrName := (str copyUpTo: $:) trimBoth.
						  rhs := (str copyAfter: $:) trimBoth.
						  (rhs includes: $[)
							  ifTrue: [
								  typeName := (rhs copyUpTo: $[) trimBoth.
								  multStr := ((rhs copyAfter: $[) copyUpTo: $]) trimBoth ]
							  ifFalse: [ typeName := rhs ] ]
					  ifFalse: [ attrName := str trimBoth ] ].
		  prop := OPUMLProperty new name: attrName.
		  (typeName notNil and: [ typeName isNotEmpty ]) ifTrue: [
			  resolvedType := self resolveTypeNamed: typeName inModel: model.
			  prop type: resolvedType ].
		  multStr ifNotNil: [ self setMultiplicity: multStr on: prop ].
		  (cls isKindOf: OPUMLDataType)
			  ifTrue: [ prop datatype: cls ]
			  ifFalse: [ prop owningClass: cls ].
		  cls ownedAttributes addIfNotPresent: prop.
		  prop ]
]

{ #category : 'helpers' }
OPLiveSyncServer >> aggregationKindFor: aString [

	| normalized |
	aString ifNil: [ ^ OPUMLAggregationKind none ].
	normalized := aString asString trimBoth asLowercase.
	normalized = 'composite' ifTrue: [ ^ OPUMLAggregationKind composite ].
	normalized = 'shared' ifTrue: [ ^ OPUMLAggregationKind shared ].
	^ OPUMLAggregationKind none
]

{ #category : 'helpers' }
OPLiveSyncServer >> aggregationStringFor: aProperty [

	aProperty ifNil: [ ^ 'none' ].
	^ aProperty aggregation
		  ifNil: [ 'none' ]
		  ifNotNil: [ :agg | agg asString ]
]

{ #category : 'helpers' }
OPLiveSyncServer >> applyModalTagsFrom: aDictionary toStereotype: aStereotype [

	| tagsDict readFlag |
	tagsDict := aDictionary at: 'tags' ifAbsent: [ nil ].
	readFlag := [ :keys |
		| found |
		found := nil.
		keys do: [ :k |
			found ifNil: [
				(aDictionary includesKey: k)
					ifTrue: [ found := aDictionary at: k ]
					ifFalse: [
						(tagsDict notNil and: [ tagsDict includesKey: k ]) ifTrue: [
							found := tagsDict at: k ] ] ] ].
		found == true ].

	(readFlag value: #( 'essential' )) ifTrue: [
		(aStereotype respondsTo: #essential:)
			ifTrue: [ aStereotype essential: true ]
			ifFalse: [ (aStereotype respondsTo: #isEssential:) ifTrue: [ aStereotype isEssential: true ] ] ].
	(readFlag value: #( 'inseparable' )) ifTrue: [
		(aStereotype respondsTo: #inseparable:)
			ifTrue: [ aStereotype inseparable: true ]
			ifFalse: [ (aStereotype respondsTo: #isInseparable:) ifTrue: [ aStereotype isInseparable: true ] ] ].
	(readFlag value: #( 'immutablePart' 'immutable_part' )) ifTrue: [
		(aStereotype respondsTo: #immutablePart:)
			ifTrue: [ aStereotype immutablePart: true ]
			ifFalse: [ (aStereotype respondsTo: #isImmutablePart:) ifTrue: [ aStereotype isImmutablePart: true ] ] ].
	(readFlag value: #( 'immutableWhole' 'immutable_whole' )) ifTrue: [
		(aStereotype respondsTo: #immutableWhole:)
			ifTrue: [ aStereotype immutableWhole: true ]
			ifFalse: [ (aStereotype respondsTo: #isImmutableWhole:) ifTrue: [ aStereotype isImmutableWhole: true ] ] ]
]

{ #category : 'helpers' }
OPLiveSyncServer >> clearHighlightsFor: aDiagramController [

	aDiagramController ifNil: [ ^ self ].
	OPValidationRegistry default clearHighlightsFor: aDiagramController.
	self activeHighlighters
		at: aDiagramController
		ifPresent: [ :highlighter |
			highlighter clearAll.
			self activeHighlighters removeKey: aDiagramController ifAbsent: [ ] ].
	aDiagramController updateCanvas.
	aDiagramController canvas signalUpdate
]

{ #category : 'helpers' }
OPLiveSyncServer >> elementsCountForModel: aModel [

	aModel ifNil: [ ^ 0 ].
	(aModel respondsTo: #packagedElements) ifTrue: [
		^ aModel packagedElements size ].
	(aModel respondsTo: #elements) ifTrue: [ ^ aModel elements size ].
	^ 0
]

{ #category : 'helpers' }
OPLiveSyncServer >> errorResponse: aMessage status: aStatusCode [

	^ self
		  jsonResponse: (Dictionary new
				   at: 'status' put: 'error';
				   at: 'error' put: aMessage;
				   yourself)
		  status: aStatusCode
]

{ #category : 'accessing' }
OPLiveSyncServer >> findActiveDiagramController [

	| wb |
	wb := self findActiveWorkbench.
	wb ifNil: [ ^ nil ].
	wb focusedEditor ifNotNil: [ :fe |
		fe diagramController ifNotNil: [ :dc | ^ dc ] ].
	wb projectController ifNotNil: [ :pc |
		pc controllers ifNotEmpty: [ :ctrls | ^ ctrls first ] ].
	^ nil
]

{ #category : 'accessing' }
OPLiveSyncServer >> findActiveModel [

	| wb models |
	self findActiveDiagramController ifNotNil: [ :dc |
		dc model ifNotNil: [ :m | ^ m ] ].
	wb := self findActiveWorkbench.
	wb ifNil: [ ^ nil ].
	wb projectController ifNil: [ ^ nil ].
	wb projectController project ifNil: [ ^ nil ].
	models := wb projectController project models.
	models ifEmpty: [ ^ nil ].
	^ models
		  detect: [ :m | m isKindOf: OPUMLPackage ]
		  ifNone: [ models first ]
]

{ #category : 'accessing' }
OPLiveSyncServer >> findActiveUMLModel [

	| model |
	model := self findActiveModel.
	(model notNil and: [ model respondsTo: #packagedElements ]) ifTrue: [
		^ model ].
	^ nil
]

{ #category : 'accessing' }
OPLiveSyncServer >> findActiveWorkbench [

	| openWorkbenches |
	openWorkbenches := OPWorkbench allInstances select: [ :wb |
		                   wb hasWindow and: [ wb window isOpen ] ].
	openWorkbenches ifEmpty: [ ^ nil ].
	^ openWorkbenches reversed
		  detect: [ :wb |
			  wb projectController notNil and: [
				  wb projectController project notNil and: [
					  wb projectController project models anySatisfy: [ :m |
						  m isKindOf: OPUMLPackage ] ] ] ]
		  ifNone: [ openWorkbenches last ]
]

{ #category : 'helpers' }
OPLiveSyncServer >> findClassifierNamedOrId: aKey inModel: aModel [

	| keyStr |
	aKey ifNil: [ ^ nil ].
	keyStr := aKey asString.
	^ aModel packagedElements
		  detect: [ :e |
			  ((e isKindOf: OPUMLClass) or: [ e isKindOf: OPUMLDataType ]) and: [
				  e uuid asString = keyStr or: [ e name = keyStr ] ] ]
		  ifNone: [ nil ]
]

{ #category : 'helpers' }
OPLiveSyncServer >> findElementNamedOrId: aKey inModel: aModel [

	| keyStr |
	aKey ifNil: [ ^ nil ].
	keyStr := aKey asString.
	^ aModel packagedElements
		  detect: [ :e |
			  e uuid asString = keyStr or: [
				  (e respondsTo: #name) and: [ e name = keyStr ] ] ]
		  ifNone: [ nil ]
]

{ #category : 'helpers' }
OPLiveSyncServer >> findGeneralizationBetween: specificClassifier and: generalClassifier inModel: aModel [

	specificClassifier ifNil: [ ^ nil ].
	(specificClassifier respondsTo: #generalizations) ifFalse: [ ^ nil ].
	^ specificClassifier generalizations
		  detect: [ :g | g general == generalClassifier ]
		  ifNone: [ nil ]
]

{ #category : 'helpers' }
OPLiveSyncServer >> findOntoUMLStereotypeClassNamed: aString [

	| normalized targetClassName |
	aString ifNil: [ ^ nil ].
	normalized := aString asString trimBoth asLowercase.
	normalized ifEmpty: [ ^ nil ].
	targetClassName := 'ontouml' , normalized.
	^ OntoUMLElement allSubclasses
		  detect: [ :cls | cls name asLowercase = targetClassName ]
		  ifNone: [ nil ]
]

{ #category : 'handling' }
OPLiveSyncServer >> handleRequest: aRequest [

	| path method |
	path := aRequest uri pathSegments.
	method := aRequest method.

	method = #OPTIONS ifTrue: [
		^ self jsonResponse: Dictionary new status: 200 ].

	[
	(method = #GET and: [
		 path isEmpty or: [
			 path first = 'status' or: [ path first = 'health' ] ] ]) ifTrue: [
		^ self responseForStatus ].

	(method = #GET and: [ path first = 'model' ]) ifTrue: [
		^ self responseForModel ].

	(method = #GET and: [ path first = 'verify' ]) ifTrue: [
		^ self responseForVerify: aRequest ].

	(method = #GET and: [ path first = 'antipatterns' ]) ifTrue: [
		^ self responseForAntipatterns: aRequest ].

	(method = #POST and: [
		 path first = 'class' or: [ path first = 'add_class' ] ]) ifTrue: [
		^ self responseForAddClass: (self parseJsonBody: aRequest) ].

	(method = #POST and: [ path first = 'update_class' ]) ifTrue: [
		^ self responseForUpdateClass: (self parseJsonBody: aRequest) ].

	(method = #POST and: [
		 path first = 'association' or: [ path first = 'add_association' ] ])
		ifTrue: [
			^ self responseForAddAssociation: (self parseJsonBody: aRequest) ].

	(method = #POST and: [
		 path first = 'generalization' or: [ path first = 'add_generalization' ] ])
		ifTrue: [
			^ self responseForAddGeneralization: (self parseJsonBody: aRequest) ].

	(method = #POST and: [
		 path first = 'generalization_set' or: [
			 path first = 'add_generalization_set' ] ]) ifTrue: [
		^ self responseForAddGeneralizationSet: (self parseJsonBody: aRequest) ].

	(method = #POST and: [ path first = 'delete' ]) ifTrue: [
		^ self responseForDelete: (self parseJsonBody: aRequest) ].

	(method = #POST and: [ path first = 'load_xmi' ]) ifTrue: [
		^ self responseForLoadXmi: (self parseJsonBody: aRequest) ].

	(method = #POST and: [ path first = 'clear_highlights' ]) ifTrue: [
		^ self responseForClearHighlights ].

	(method = #POST and: [ path first = 'layout' ]) ifTrue: [
		^ self responseForLayout ].

	(method = #POST and: [ path first = 'save' ]) ifTrue: [
		^ self responseForSave ].

	(method = #POST and: [ path first = 'export_png' ]) ifTrue: [
		^ self responseForExportPng: (self parseJsonBody: aRequest) ].

	(method = #POST and: [ path first = 'eval' ]) ifTrue: [
		^ self responseForEval: (self parseJsonBody: aRequest) ].

	^ self errorResponse: 'Endpoint not found' status: 404 ]
		on: Error
		do: [ :ex |
			| errDict |
			errDict := Dictionary new.
			errDict at: 'status' put: 'error'.
			errDict at: 'message' put: ex messageText.
			errDict at: 'exception' put: ex class name.
			^ self jsonResponse: errDict status: 500 ]
]

{ #category : 'helpers' }
OPLiveSyncServer >> highlighterFor: aDiagramController [

	^ self activeHighlighters
		  at: aDiagramController
		  ifAbsentPut: [ OPDiagramHighlighter on: aDiagramController ]
]

{ #category : 'initialization' }
OPLiveSyncServer >> initialize [

	super initialize.
	port := 9099.
	activeHighlighters := IdentityDictionary new
]

{ #category : 'testing' }
OPLiveSyncServer >> isRunning [

	^ server isNotNil and: [ server isRunning ]
]

{ #category : 'helpers' }
OPLiveSyncServer >> jsonResponse: aDictionary status: aStatusCode [

	| resp jsonString |
	jsonString := STONJSON toString: aDictionary.
	resp := aStatusCode = 200
		        ifTrue: [ ZnResponse ok: (ZnEntity json: jsonString) ]
		        ifFalse: [
			        (ZnResponse statusCode: aStatusCode)
				        entity: (ZnEntity json: jsonString);
				        yourself ].
	resp headers at: 'Access-Control-Allow-Origin' put: '*'.
	resp headers at: 'Access-Control-Allow-Methods' put: 'GET, POST, OPTIONS'.
	resp headers at: 'Access-Control-Allow-Headers' put: 'Content-Type'.
	^ resp
]

{ #category : 'helpers' }
OPLiveSyncServer >> modalTagsDictionaryFor: aStereotype [

	| tags |
	tags := Dictionary new.
	aStereotype ifNil: [ ^ tags ].
	#( #essential #inseparable #immutablePart #immutableWhole ) do: [ :sel |
		(aStereotype respondsTo: sel) ifTrue: [
			(aStereotype perform: sel) == true ifTrue: [
				tags at: sel asString put: true ] ] ].
	^ tags
]

{ #category : 'helpers' }
OPLiveSyncServer >> multiplicityStringFor: aProperty [

	| lo hi |
	aProperty ifNil: [ ^ '1' ].
	lo := aProperty lower.
	hi := aProperty upper.
	^ lo = hi
		  ifTrue: [ lo asString ]
		  ifFalse: [ lo asString , '..' , hi asString ]
]

{ #category : 'helpers' }
OPLiveSyncServer >> nextNonOverlappingOriginIn: aDiagramController width: aWidth height: aHeight [

	| existingBounds col stepX stepY startX startY candidate |
	existingBounds := OrderedCollection new.
	aDiagramController controllers do: [ :ctrl |
		(ctrl respondsTo: #diagramElement) ifTrue: [
			(ctrl diagramElement isKindOf: OPBoundNode) ifTrue: [
				ctrl diagramElement bounds ifNotNil: [ :b |
					existingBounds add: (b origin extent: b extent) ] ] ] ].
	stepX := 220.
	stepY := 150.
	startX := 60.
	startY := 60.
	col := 0.
	[ col < 200 ] whileTrue: [
		| px py |
		px := startX + ((col \\ 4) * stepX).
		py := startY + ((col // 4) * stepY).
		candidate := px @ py extent: aWidth @ aHeight.
		(existingBounds anySatisfy: [ :r | r intersects: candidate ])
			ifFalse: [ ^ px @ py ].
		col := col + 1 ].
	^ startX @ startY
]

{ #category : 'helpers' }
OPLiveSyncServer >> parseJsonBody: aRequest [

	| raw |
	aRequest entity ifNil: [ ^ Dictionary new ].
	raw := aRequest entity contents.
	(raw isNil or: [ raw trimBoth isEmpty ]) ifTrue: [ ^ Dictionary new ].
	^ STONJSON fromString: raw
]

{ #category : 'accessing' }
OPLiveSyncServer >> port [

	^ port ifNil: [ 9099 ]
]

{ #category : 'accessing' }
OPLiveSyncServer >> port: anInteger [

	port := anInteger
]

{ #category : 'helpers' }
OPLiveSyncServer >> resolveTypeNamed: aName inModel: aModel [

	| trimmed commonPkg newType |
	trimmed := aName trimBoth.
	OPUMLXMISpecsStorage primitivesMap
		at: trimmed
		ifPresent: [ :primitive | ^ primitive ].
	OPUMLXMISpecsStorage primitivesMap keysAndValuesDo: [ :k :v |
		k asLowercase = trimmed asLowercase ifTrue: [ ^ v ] ].
	(self findClassifierNamedOrId: trimmed inModel: aModel) ifNotNil: [ :found |
		^ found ].
	commonPkg := aModel packagedElements
		             detect: [ :e |
			             (e isKindOf: OPUMLPackage) and: [
				             e name = OPUmlCommonTypesFactory commonTypesPackageName ] ]
		             ifNone: [
			             | createdPkg |
			             createdPkg := OPUmlCommonTypesFactory new commonTypesPackage.
			             aModel packagedElements add: createdPkg.
			             createdPkg ].
	commonPkg packagedElements
		detect: [ :e | (e respondsTo: #name) and: [ e name = trimmed ] ]
		ifFound: [ :existing | ^ existing ].
	newType := OPUMLDataType new name: trimmed.
	commonPkg packagedElements add: newType.
	^ newType
]

{ #category : 'responses' }
OPLiveSyncServer >> responseForAddAssociation: aDictionary [

	| fromName toName stereoName fromMult toMult fromRole toRole fromAgg toAgg wb model dc fromClass toClass assoc pFrom pTo stClass resultDict |
	wb := self findActiveWorkbench.
	wb ifNil: [ ^ self errorResponse: 'No active workbench' status: 400 ].
	model := self findActiveUMLModel.
	model ifNil: [ ^ self errorResponse: 'No active UML/OntoUML model' status: 400 ].
	dc := self findActiveDiagramController.

	fromName := aDictionary
		            at: 'from'
		            ifAbsent: [ aDictionary at: 'from_class' ifAbsent: [ nil ] ].
	toName := aDictionary
		          at: 'to'
		          ifAbsent: [ aDictionary at: 'to_class' ifAbsent: [ nil ] ].
	stereoName := aDictionary at: 'stereotype' ifAbsent: [ 'Mediation' ].
	fromMult := aDictionary
		            at: 'from_mult'
		            ifAbsent: [
			            aDictionary at: 'from_multiplicity' ifAbsent: [ '1' ] ].
	toMult := aDictionary
		          at: 'to_mult'
		          ifAbsent: [
			          aDictionary at: 'to_multiplicity' ifAbsent: [ '1' ] ].
	fromRole := aDictionary at: 'from_role' ifAbsent: [ nil ].
	toRole := aDictionary at: 'to_role' ifAbsent: [ nil ].
	fromAgg := aDictionary at: 'from_aggregation' ifAbsent: [ 'none' ].
	toAgg := aDictionary at: 'to_aggregation' ifAbsent: [ 'none' ].

	fromClass := self findClassifierNamedOrId: fromName inModel: model.
	toClass := self findClassifierNamedOrId: toName inModel: model.
	(fromClass isNil or: [ toClass isNil ]) ifTrue: [
		^ self errorResponse: 'Source or Target class not found in model' status: 400 ].

	assoc := OPUMLAssociation new
		         name: (aDictionary at: 'name' ifAbsent: [ '' ]);
		         yourself.
	pFrom := OPUMLProperty new
		         name: (fromRole ifNil: [ '' ]);
		         owningAssociation: assoc;
		         aggregation: (self aggregationKindFor: fromAgg);
		         type: fromClass.
	pTo := OPUMLProperty new
		       name: (toRole ifNil: [ '' ]);
		       owningAssociation: assoc;
		       aggregation: (self aggregationKindFor: toAgg);
		       type: toClass.
	self setMultiplicity: fromMult on: pFrom.
	self setMultiplicity: toMult on: pTo.
	"OpenPonk and OntoUMLModelQuery treat memberEnds first as source and second as target."
	assoc memberEnds
		add: pFrom;
		add: pTo.
	model packagedElements add: assoc.

	stereoName ifNotNil: [
		stClass := self findOntoUMLStereotypeClassNamed: stereoName.
		stClass ifNotNil: [
			| stInstance |
			stInstance := stClass new.
			self applyModalTagsFrom: aDictionary toStereotype: stInstance.
			assoc applyStereotype: stInstance ] ].

	dc ifNotNil: [
		self runOnUIAndWait: [
			(dc hasSupportForModel: fromClass) ifTrue: [ dc showInDiagramModel: fromClass ].
			(dc hasSupportForModel: toClass) ifTrue: [ dc showInDiagramModel: toClass ].
			((dc hasSupportForModel: assoc) and: [
				 (dc hasControllerForModel: fromClass) and: [
					 dc hasControllerForModel: toClass ] ]) ifTrue: [
				dc showInDiagramModel: assoc ].
			dc updateCanvas.
			dc canvas signalUpdate ] ].

	resultDict := Dictionary new.
	resultDict at: 'status' put: 'ok'.
	resultDict at: 'id' put: assoc uuid asString.
	resultDict at: 'from' put: fromClass name.
	resultDict at: 'to' put: toClass name.
	resultDict at: 'tags' put: (self modalTagsDictionaryFor: (assoc appliedStereotypes ifNotEmpty: [ :s | s first ] ifEmpty: [ nil ])).
	resultDict at: 'rendered' put: dc isNotNil.
	^ self jsonResponse: resultDict status: 200
]

{ #category : 'responses' }
OPLiveSyncServer >> responseForAddClass: aDictionary [

	| name stereoName isAbstract isDataType attrList extName x y w h autoLayout wb model dc cls gen stClass resultDict |
	wb := self findActiveWorkbench.
	wb ifNil: [ ^ self errorResponse: 'No active workbench' status: 400 ].
	model := self findActiveUMLModel.
	model ifNil: [ ^ self errorResponse: 'No active UML/OntoUML model' status: 400 ].
	dc := self findActiveDiagramController.

	name := aDictionary at: 'name'.
	stereoName := aDictionary at: 'stereotype' ifAbsent: [ nil ].
	isAbstract := (aDictionary
		               at: 'is_abstract'
		               ifAbsent: [ aDictionary at: 'isAbstract' ifAbsent: [ false ] ]) == true.
	attrList := aDictionary at: 'attributes' ifAbsent: [ #(  ) ].
	extName := aDictionary at: 'extends' ifAbsent: [ nil ].
	x := aDictionary at: 'x' ifAbsent: [ nil ].
	y := aDictionary at: 'y' ifAbsent: [ nil ].
	w := aDictionary at: 'width' ifAbsent: [ 120 ].
	h := aDictionary at: 'height' ifAbsent: [ 60 ].
	autoLayout := (aDictionary at: 'auto_layout' ifAbsent: [ false ]) == true.

	isDataType := stereoName notNil and: [
		              stereoName asString trimBoth asLowercase = 'datatype' ].
	cls := isDataType
		       ifTrue: [ OPUMLDataType new ]
		       ifFalse: [ OPUMLClass new ].
	cls
		name: name;
		isAbstract: isAbstract.

	self addAttributes: attrList toClassifier: cls inModel: model.

	(stereoName notNil and: [ isDataType not ]) ifTrue: [
		stClass := self findOntoUMLStereotypeClassNamed: stereoName.
		stClass ifNotNil: [ cls applyStereotype: stClass new ] ].

	model packagedElements add: cls.

	gen := nil.
	extName ifNotNil: [
		(self findClassifierNamedOrId: extName inModel: model) ifNotNil: [ :parentClass |
			gen := OPUMLGeneralization new
				       general: parentClass;
				       specific: cls ] ].

	dc ifNotNil: [
		self runOnUIAndWait: [
			(dc hasSupportForModel: cls) ifTrue: [
				| ctrl |
				ctrl := dc showInDiagramModel: cls.
				autoLayout
					ifTrue: [ dc layouter defaultLayout ]
					ifFalse: [
						| posX posY |
						(x notNil and: [ y notNil ])
							ifTrue: [
								posX := x.
								posY := y ]
							ifFalse: [
								| pt |
								pt := self nextNonOverlappingOriginIn: dc width: w height: h.
								posX := pt x.
								posY := pt y ].
						ctrl diagramElement bounds: (OPNodeBounds withPosition: posX @ posY extent: w @ h).
						ctrl roassalShape translateTo: (posX + (w / 2)) @ (posY + (h / 2)) ] ].
			(gen notNil and: [
				 (dc hasSupportForModel: gen) and: [
					 (dc hasControllerForModel: cls) and: [
						 dc hasControllerForModel: gen general ] ] ]) ifTrue: [
				dc showInDiagramModel: gen ].
			dc updateCanvas.
			dc canvas signalUpdate ] ].

	resultDict := Dictionary new.
	resultDict at: 'status' put: 'ok'.
	resultDict at: 'name' put: name.
	resultDict at: 'id' put: cls uuid asString.
	resultDict at: 'isDataType' put: isDataType.
	resultDict at: 'rendered' put: (dc notNil and: [ dc hasControllerForModel: cls ]).
	^ self jsonResponse: resultDict status: 200
]

{ #category : 'responses' }
OPLiveSyncServer >> responseForAddGeneralization: aDictionary [

	| specName genName wb model dc specClass genClass existing gen resultDict |
	wb := self findActiveWorkbench.
	wb ifNil: [ ^ self errorResponse: 'No active workbench' status: 400 ].
	model := self findActiveUMLModel.
	model ifNil: [ ^ self errorResponse: 'No active UML/OntoUML model' status: 400 ].
	dc := self findActiveDiagramController.

	specName := aDictionary
		            at: 'specific'
		            ifAbsent: [ aDictionary at: 'child' ifAbsent: [ nil ] ].
	genName := aDictionary
		           at: 'general'
		           ifAbsent: [ aDictionary at: 'parent' ifAbsent: [ nil ] ].

	specClass := self findClassifierNamedOrId: specName inModel: model.
	genClass := self findClassifierNamedOrId: genName inModel: model.
	(specClass isNil or: [ genClass isNil ]) ifTrue: [
		^ self errorResponse: 'Specific or General class not found in model' status: 400 ].

	existing := self findGeneralizationBetween: specClass and: genClass inModel: model.
	gen := existing ifNil: [
		       OPUMLGeneralization new
			       general: genClass;
			       specific: specClass ].

	dc ifNotNil: [
		self runOnUIAndWait: [
			(dc hasSupportForModel: specClass) ifTrue: [ dc showInDiagramModel: specClass ].
			(dc hasSupportForModel: genClass) ifTrue: [ dc showInDiagramModel: genClass ].
			(dc hasSupportForModel: gen) ifTrue: [ dc showInDiagramModel: gen ].
			dc updateCanvas.
			dc canvas signalUpdate ] ].

	resultDict := Dictionary new.
	resultDict at: 'status' put: 'ok'.
	resultDict at: 'id' put: gen uuid asString.
	resultDict at: 'specific' put: specClass name.
	resultDict at: 'general' put: genClass name.
	resultDict at: 'created' put: existing isNil.
	resultDict at: 'rendered' put: (dc notNil and: [ dc hasControllerForModel: gen ]).
	^ self jsonResponse: resultDict status: 200
]

{ #category : 'responses' }
OPLiveSyncServer >> responseForAddGeneralizationSet: aDictionary [

	| name parentName childNames isDisjoint isComplete wb model dc parentClass genSet createdGens affectedGens resultDict |
	wb := self findActiveWorkbench.
	wb ifNil: [ ^ self errorResponse: 'No active workbench' status: 400 ].
	model := self findActiveUMLModel.
	model ifNil: [ ^ self errorResponse: 'No active UML/OntoUML model' status: 400 ].
	dc := self findActiveDiagramController.

	name := aDictionary at: 'name' ifAbsent: [ 'GS' ].
	parentName := aDictionary
		              at: 'general'
		              ifAbsent: [ aDictionary at: 'general_classifier' ifAbsent: [ nil ] ].
	childNames := aDictionary
		              at: 'specifics'
		              ifAbsent: [ aDictionary at: 'specific_classifiers' ifAbsent: [ #(  ) ] ].
	isDisjoint := (aDictionary
		               at: 'is_disjoint'
		               ifAbsent: [ aDictionary at: 'isDisjoint' ifAbsent: [ true ] ]) == true.
	isComplete := (aDictionary
		               at: 'is_complete'
		               ifAbsent: [ aDictionary at: 'isCovering' ifAbsent: [ true ] ]) == true.

	parentClass := self findClassifierNamedOrId: parentName inModel: model.

	genSet := model packagedElements
		          detect: [ :e |
			          (e isKindOf: OPUMLGeneralizationSet) and: [ e name = name ] ]
		          ifNone: [
			          | newSet |
			          newSet := OPUMLGeneralizationSet new name: name.
			          model packagedElements add: newSet.
			          newSet ].
	genSet
		isDisjoint: isDisjoint;
		isCovering: isComplete.

	createdGens := OrderedCollection new.
	affectedGens := OrderedCollection new.
	childNames do: [ :cName |
		(self findClassifierNamedOrId: cName inModel: model) ifNotNil: [ :cClass |
			| existingGen |
			existingGen := parentClass
				               ifNotNil: [
					               self findGeneralizationBetween: cClass and: parentClass inModel: model ]
				               ifNil: [
					               cClass generalizations
						               detect: [ :g | g general notNil and: [ g general name = parentName ] ]
						               ifNone: [ nil ] ].
			(existingGen isNil and: [ parentClass notNil ]) ifTrue: [
				existingGen := OPUMLGeneralization new
					               general: parentClass;
					               specific: cClass.
				createdGens add: existingGen ].
			existingGen ifNotNil: [
				affectedGens add: existingGen.
				genSet generalizations addIfNotPresent: existingGen.
				existingGen generalizationSets addIfNotPresent: genSet ] ] ].

	dc ifNotNil: [
		self runOnUIAndWait: [
			createdGens do: [ :g |
				(dc hasSupportForModel: g) ifTrue: [ dc showInDiagramModel: g ] ].
			(genSet generalizations , affectedGens) asSet do: [ :g |
				(wb projectController notNil and: [
					 wb projectController viewModelRegistry hasViewModelFor: g ]) ifTrue: [
					(wb projectController viewModelRegistry viewModelFor: g) modelChanged ].
				(dc controllerForModel: g ifNone: [ nil ]) ifNotNil: [ :ctrl |
					ctrl modelChanged ] ].
			dc updateCanvas.
			dc canvas signalUpdate ] ].

	resultDict := Dictionary new.
	resultDict at: 'status' put: 'ok'.
	resultDict at: 'name' put: genSet name.
	resultDict at: 'id' put: genSet uuid asString.
	resultDict at: 'disjoint' put: isDisjoint.
	resultDict at: 'complete' put: isComplete.
	resultDict at: 'count' put: genSet generalizations size.
	^ self jsonResponse: resultDict status: 200
]

{ #category : 'responses' }
OPLiveSyncServer >> responseForAntipatterns: aRequest [

	| wb model highlightParam highlight |
	wb := self findActiveWorkbench.
	wb ifNil: [ ^ self errorResponse: 'No active workbench' status: 400 ].
	model := self findActiveUMLModel.
	model ifNil: [ ^ self errorResponse: 'No active UML/OntoUML model' status: 400 ].

	highlightParam := aRequest uri queryAt: 'highlight' ifAbsent: [ nil ].
	highlight := highlightParam notNil and: [
		             | norm |
		             norm := highlightParam asString trimBoth asLowercase.
		             norm = 'true' or: [ norm = '1' ] ].

	^ self
		  runValidator: OPOntoUMLValidator forAntipatterns
		  on: model
		  highlight: highlight
]

{ #category : 'responses' }
OPLiveSyncServer >> responseForClearHighlights [

	| wb dc |
	wb := self findActiveWorkbench.
	wb ifNil: [ ^ self errorResponse: 'No active workbench' status: 400 ].
	dc := self findActiveDiagramController.
	dc ifNotNil: [
		self runOnUIAndWait: [ self clearHighlightsFor: dc ] ].
	^ self
		  jsonResponse: (Dictionary new
				   at: 'status' put: 'ok';
				   at: 'cleared' put: dc isNotNil;
				   yourself)
		  status: 200
]

{ #category : 'responses' }
OPLiveSyncServer >> responseForDelete: aDictionary [

	| wb model dc key kind target specificName generalName |
	wb := self findActiveWorkbench.
	wb ifNil: [ ^ self errorResponse: 'No active workbench' status: 400 ].
	model := self findActiveUMLModel.
	model ifNil: [ ^ self errorResponse: 'No active UML/OntoUML model' status: 400 ].
	dc := self findActiveDiagramController.

	key := aDictionary at: 'id' ifAbsent: [ aDictionary at: 'name' ifAbsent: [ nil ] ].
	kind := (aDictionary at: 'kind' ifAbsent: [ nil ]) ifNotNil: [ :k | k asString trimBoth asLowercase ].
	specificName := aDictionary at: 'specific' ifAbsent: [ nil ].
	generalName := aDictionary at: 'general' ifAbsent: [ nil ].

	target := nil.
	(key notNil and: [ kind ~= 'generalization' ]) ifTrue: [
		target := model packagedElements
			          detect: [ :e |
				          (e uuid asString = key asString or: [
					           (e respondsTo: #name) and: [ e name = key asString ] ]) and: [
					          kind isNil or: [
						          (kind = 'class' and: [
							           (e isKindOf: OPUMLClass) or: [ e isKindOf: OPUMLDataType ] ]) or: [
							          (kind = 'association' and: [ e isKindOf: OPUMLAssociation ]) or: [
								          kind = 'generalization_set' and: [ e isKindOf: OPUMLGeneralizationSet ] ] ] ] ] ]
			          ifNone: [ nil ] ].

	(target isNil and: [ kind isNil or: [ kind = 'generalization' ] ]) ifTrue: [
		model packagedElements do: [ :e |
			(e respondsTo: #generalizations) ifTrue: [
				e generalizations do: [ :g |
					(target isNil and: [
						 (key notNil and: [ g uuid asString = key asString ]) or: [
							 specificName notNil and: [
								 generalName notNil and: [
									 e name = specificName and: [
										 g general notNil and: [ g general name = generalName ] ] ] ] ] ])
						ifTrue: [ target := g ] ] ] ] ].

	target ifNil: [
		^ self errorResponse: 'Element not found for deletion' status: 404 ].

	self runOnUIAndWait: [
		(target isKindOf: OPUMLGeneralizationSet)
			ifTrue: [
				| affected |
				affected := target generalizations copy.
				affected do: [ :g |
					g generalizationSets remove: target ifAbsent: [ ].
					target generalizations remove: g ifAbsent: [ ].
					dc ifNotNil: [
						(dc controllerForModel: g ifNone: [ nil ]) ifNotNil: [ :c | c modelChanged ] ] ].
				model packagedElements remove: target ifAbsent: [ ] ]
			ifFalse: [
				(dc notNil and: [ dc hasControllerForModel: target ])
					ifTrue: [ (dc controllerForModel: target) removeControllerAndModel ]
					ifFalse: [
						(target isKindOf: OPUMLGeneralization)
							ifTrue: [
								target generalizationSets copy do: [ :gs | gs generalizations remove: target ifAbsent: [ ] ].
								target specific ifNotNil: [ :s | s generalizations remove: target ifAbsent: [ ] ].
								target general: nil.
								target specific: nil ]
							ifFalse: [ model packagedElements remove: target ifAbsent: [ ] ] ] ].
		dc ifNotNil: [
			dc updateCanvas.
			dc canvas signalUpdate ] ].

	^ self
		  jsonResponse: (Dictionary new
				   at: 'status' put: 'ok';
				   at: 'deleted' put: true;
				   at: 'id' put: target uuid asString;
				   yourself)
		  status: 200
]

{ #category : 'responses' }
OPLiveSyncServer >> responseForEval: aDictionary [

	| expr result |
	expr := aDictionary at: 'expression'.
	result := self runOnUIAndWait: [ OpalCompiler new evaluate: expr ].
	^ self
		  jsonResponse: (Dictionary new
				   at: 'status' put: 'ok';
				   at: 'result' put: result printString;
				   yourself)
		  status: 200
]

{ #category : 'responses' }
OPLiveSyncServer >> responseForExportPng: aDictionary [

	| dc pathString zoom rect |
	dc := self findActiveDiagramController.
	dc ifNil: [ ^ self errorResponse: 'No active diagram controller' status: 400 ].
	pathString := aDictionary at: 'path' ifAbsent: [ nil ].
	(pathString isNil or: [ pathString asString trimBoth isEmpty ]) ifTrue: [
		^ self errorResponse: 'Missing export path' status: 400 ].
	zoom := aDictionary at: 'zoom' ifAbsent: [ 1.0 ].

	dc canvas shapes ifEmpty: [
		^ self errorResponse: 'Cannot export empty canvas' status: 400 ].
	rect := dc canvas encompassingRectangle.
	(rect extent x <= 0 or: [ rect extent y <= 0 ]) ifTrue: [
		^ self errorResponse: 'Cannot export zero-extent canvas' status: 400 ].

	self runOnUIAndWait: [
		OPCanvasPNGExporter
			exportSilentlyDiagramController: dc
			to: pathString asFileReference
			zoom: zoom ].

	^ self
		  jsonResponse: (Dictionary new
				   at: 'status' put: 'ok';
				   at: 'path' put: pathString asFileReference fullName;
				   yourself)
		  status: 200
]

{ #category : 'responses' }
OPLiveSyncServer >> responseForLayout [

	| dc |
	dc := self findActiveDiagramController.
	dc ifNotNil: [
		self runOnUIAndWait: [
			dc layouter defaultLayout.
			dc updateCanvas.
			dc canvas signalUpdate ] ].
	^ self
		  jsonResponse: (Dictionary new
				   at: 'status' put: 'ok';
				   at: 'relayout' put: dc isNotNil;
				   yourself)
		  status: 200
]

{ #category : 'responses' }
OPLiveSyncServer >> responseForLoadXmi: aDictionary [

	| xmiString modelName shouldLayout parsedModel wb project oldModel newDiagram dc |
	xmiString := aDictionary at: 'xmi' ifAbsent: [ nil ].
	(xmiString isNil or: [ xmiString asString trimBoth isEmpty ]) ifTrue: [
		^ self errorResponse: 'Missing XMI content' status: 400 ].
	modelName := aDictionary at: 'name' ifAbsent: [ nil ].
	shouldLayout := (aDictionary at: 'layout' ifAbsent: [ true ]) == true.

	parsedModel := OPUMLXMIReader read: xmiString readStream.
	((parsedModel isKindOf: OPUMLPackage) and: [
		 (parsedModel name isNil or: [ parsedModel name isEmpty ]) and: [
			 parsedModel packagedElements size = 1 and: [
				 parsedModel packagedElements first isKindOf: OPUMLPackage ] ] ])
		ifTrue: [ parsedModel := parsedModel packagedElements first ].
	(modelName notNil and: [ modelName asString trimBoth isNotEmpty ]) ifTrue: [
		parsedModel name: modelName ].

	wb := self findActiveWorkbench.
	wb
		ifNil: [
			self runOnUIAndWait: [
				project := OPProject named: (parsedModel name ifNil: [ 'Imported Model' ]).
				project addModel: parsedModel.
				wb := OPWorkbench openProject: project.
				shouldLayout
					ifTrue: [ wb showAllElementsInAllDiagrams ]
					ifFalse: [
						wb projectController controllers do: [ :eachDc |
							eachDc showAllElements ] ] ] ]
		ifNotNil: [
			self runOnUIAndWait: [
				project := wb projectController project.
				oldModel := self findActiveModel.
				oldModel ifNotNil: [
					(project diagramsOf: oldModel) copy do: [ :diag |
						wb closeEditorOfDiagram: diag ].
					wb projectController removeModel: oldModel ].
				project addModel: parsedModel.
				newDiagram := OPOpenPonkDiagram forModelElement: parsedModel.
				project addDiagram: newDiagram.
				wb openEditorOnDiagram: newDiagram.
				shouldLayout
					ifTrue: [ wb showAllElementsInAllDiagrams ]
					ifFalse: [
						wb projectController controllers do: [ :eachDc |
							eachDc showAllElements ] ].
				dc := self findActiveDiagramController.
				dc ifNotNil: [
					dc updateCanvas.
					dc canvas signalUpdate ] ] ].

	dc := self findActiveDiagramController.
	^ self
		  jsonResponse: (Dictionary new
				   at: 'status' put: 'ok';
				   at: 'id' put: parsedModel uuid asString;
				   at: 'modelName' put: parsedModel name;
				   at: 'elementsCount' put: parsedModel packagedElements size;
				   at: 'diagramShapesCount' put: (dc ifNotNil: [ dc controllers size ] ifNil: [ 0 ]);
				   yourself)
		  status: 200
]

{ #category : 'responses' }
OPLiveSyncServer >> responseForModel [

	| dict model dc classesList assocsList gensList genSetsList wb |
	wb := self findActiveWorkbench.
	wb ifNil: [ ^ self errorResponse: 'No active workbench' status: 400 ].
	model := self findActiveUMLModel.
	model ifNil: [ ^ self errorResponse: 'No active UML/OntoUML model' status: 400 ].
	dc := self findActiveDiagramController.

	dict := Dictionary new.
	dict at: 'id' put: model uuid asString.
	dict at: 'projectName' put: wb projectController project name.
	dict at: 'modelName' put: model name.

	classesList := OrderedCollection new.
	assocsList := OrderedCollection new.
	gensList := OrderedCollection new.
	genSetsList := OrderedCollection new.

	model packagedElements do: [ :elem |
		((elem isKindOf: OPUMLClass) or: [ elem isKindOf: OPUMLDataType ]) ifTrue: [
			classesList add: (self serializeClassifier: elem inDiagramController: dc).
			elem generalizations do: [ :g |
				gensList add: (self serializeGeneralization: g specific: elem) ] ].
		(elem isKindOf: OPUMLAssociation) ifTrue: [
			assocsList add: (self serializeAssociation: elem) ].
		(elem isKindOf: OPUMLGeneralizationSet) ifTrue: [
			genSetsList add: (self serializeGeneralizationSet: elem) ] ].

	dict at: 'classes' put: classesList asArray.
	dict at: 'associations' put: assocsList asArray.
	dict at: 'generalizations' put: gensList asArray.
	dict at: 'generalizationSets' put: genSetsList asArray.
	dict at: 'notes' put: (self serializeNotesIn: dc).

	^ self jsonResponse: dict status: 200
]

{ #category : 'responses' }
OPLiveSyncServer >> responseForSave [

	| wb |
	wb := self findActiveWorkbench.
	wb ifNil: [ ^ self errorResponse: 'No active workbench' status: 400 ].
	self runOnUIAndWait: [ wb projectController saveProject ].
	^ self
		  jsonResponse: (Dictionary new
				   at: 'status' put: 'ok';
				   at: 'saved' put: true;
				   yourself)
		  status: 200
]

{ #category : 'responses' }
OPLiveSyncServer >> responseForStatus [

	| dict wb dc model |
	dict := Dictionary new.
	dict at: 'status' put: 'ok'.
	dict at: 'server' put: 'OPLiveSyncServer'.
	dict at: 'port' put: self port.
	dict at: 'isInteractive' put: Smalltalk isInteractive.

	wb := self findActiveWorkbench.
	dict at: 'hasWorkbench' put: wb isNotNil.
	wb ifNotNil: [
		wb projectController ifNotNil: [ :pc |
			pc project ifNotNil: [ :proj |
				dict at: 'projectName' put: proj name.
				dict at: 'modelsCount' put: proj models size ] ].
		model := self findActiveModel.
		model ifNotNil: [
			(model respondsTo: #name) ifTrue: [
				dict at: 'modelName' put: model name ].
			dict at: 'elementsCount' put: (self elementsCountForModel: model) ].
		dc := self findActiveDiagramController.
		(dc notNil and: [ dc respondsTo: #controllers ]) ifTrue: [
			dict at: 'diagramShapesCount' put: dc controllers size ] ]
	ifNil: [
		dict at: 'modelsCount' put: 0 ].

	^ self jsonResponse: dict status: 200
]

{ #category : 'responses' }
OPLiveSyncServer >> responseForUpdateClass: aDictionary [

	| key wb model dc cls stereoName newAttrs appendMode stClass |
	wb := self findActiveWorkbench.
	wb ifNil: [ ^ self errorResponse: 'No active workbench' status: 400 ].
	model := self findActiveUMLModel.
	model ifNil: [ ^ self errorResponse: 'No active UML/OntoUML model' status: 400 ].
	dc := self findActiveDiagramController.

	key := aDictionary at: 'id' ifAbsent: [ aDictionary at: 'name' ifAbsent: [ nil ] ].
	cls := self findClassifierNamedOrId: key inModel: model.
	cls ifNil: [ ^ self errorResponse: 'Class not found in model' status: 404 ].

	self runOnUIAndWait: [
		| removedProps addedProps |
		removedProps := OrderedCollection new.
		addedProps := OrderedCollection new.
		(aDictionary includesKey: 'is_abstract') ifTrue: [
			cls isAbstract: (aDictionary at: 'is_abstract') == true ].
		(aDictionary includesKey: 'isAbstract') ifTrue: [
			cls isAbstract: (aDictionary at: 'isAbstract') == true ].

		(aDictionary includesKey: 'stereotype') ifTrue: [
			stereoName := aDictionary at: 'stereotype'.
			cls appliedStereotypes copy do: [ :existingStereo |
				(existingStereo isKindOf: OntoUMLElement) ifTrue: [
					cls unapplyStereotype: existingStereo ] ].
			(stereoName notNil and: [ stereoName asString trimBoth asLowercase ~= 'datatype' ]) ifTrue: [
				stClass := self findOntoUMLStereotypeClassNamed: stereoName.
				stClass ifNotNil: [ cls applyStereotype: stClass new ] ] ].

		(aDictionary includesKey: 'attributes') ifTrue: [
			newAttrs := aDictionary at: 'attributes'.
			appendMode := (aDictionary at: 'append' ifAbsent: [ false ]) == true
				              or: [ (aDictionary at: 'mode' ifAbsent: [ 'replace' ]) = 'append' ].
			appendMode ifFalse: [
				cls ownedAttributes copy do: [ :oldProp |
					removedProps add: oldProp.
					(cls isKindOf: OPUMLDataType)
						ifTrue: [ oldProp datatype: nil ]
						ifFalse: [ oldProp owningClass: nil ] ] ].
			addedProps addAll: (self addAttributes: newAttrs toClassifier: cls inModel: model) ].

		dc ifNotNil: [
			removedProps do: [ :p |
				(dc controllerForModel: p ifNone: [ nil ]) ifNotNil: [ :attrCtrl |
					attrCtrl removeControllerAndDiagramElement ] ].
			(dc hasControllerForModel: cls) ifTrue: [
				addedProps do: [ :p |
					(dc hasSupportForModel: p) ifTrue: [ dc showInDiagramModel: p ] ] ].
			(wb projectController notNil and: [
				 wb projectController viewModelRegistry hasViewModelFor: cls ]) ifTrue: [
				(wb projectController viewModelRegistry viewModelFor: cls) modelChanged ].
			(dc controllerForModel: cls ifNone: [ nil ]) ifNotNil: [ :ctrl |
				ctrl modelChanged ].
			dc updateCanvas.
			dc canvas signalUpdate ] ].

	^ self
		  jsonResponse: (Dictionary new
				   at: 'status' put: 'ok';
				   at: 'id' put: cls uuid asString;
				   at: 'name' put: cls name;
				   at: 'class' put: (self serializeClassifier: cls inDiagramController: dc);
				   yourself)
		  status: 200
]

{ #category : 'responses' }
OPLiveSyncServer >> responseForVerify: aRequest [

	| wb model highlightParam highlight |
	wb := self findActiveWorkbench.
	wb ifNil: [ ^ self errorResponse: 'No active workbench' status: 400 ].
	model := self findActiveUMLModel.
	model ifNil: [ ^ self errorResponse: 'No active UML/OntoUML model' status: 400 ].

	highlightParam := aRequest uri queryAt: 'highlight' ifAbsent: [ nil ].
	highlight := highlightParam notNil and: [
		             | norm |
		             norm := highlightParam asString trimBoth asLowercase.
		             norm = 'true' or: [ norm = '1' ] ].

	^ self
		  runValidator: OPOntoUMLValidator forVerifications
		  on: model
		  highlight: highlight
]

{ #category : 'helpers' }
OPLiveSyncServer >> runOnUIAndWait: aBlock [

	| uiProcess sem result caughtError |
	uiProcess := UIManager default uiProcess.
	(uiProcess isNil or: [ Processor activeProcess == uiProcess ]) ifTrue: [
		^ aBlock value ].

	sem := Semaphore new.
	caughtError := nil.
	UIManager default defer: [
		[ result := aBlock value ]
			on: Error
			do: [ :ex | caughtError := ex class -> ex messageText ].
		sem signal ].
	(sem waitTimeoutSeconds: 10) ifTrue: [
		Error signal: 'Timed out waiting for UI thread execution' ].
	caughtError ifNotNil: [ caughtError key signal: caughtError value ].
	^ result
]

{ #category : 'helpers' }
OPLiveSyncServer >> runValidator: aValidator on: aModel highlight: shouldHighlight [

	| results issues dc |
	results := aValidator validate: aModel.
	issues := results messages collect: [ :msg |
		          | obj elemName elemId |
		          obj := msg objectReference.
		          elemName := obj ifNotNil: [
			                      (obj respondsTo: #name)
				                      ifTrue: [ obj name ]
				                      ifFalse: [ obj printString ] ].
		          elemId := obj ifNotNil: [
			                    (obj respondsTo: #uuid)
				                    ifTrue: [ obj uuid asString ]
				                    ifFalse: [ nil ] ].
		          Dictionary new
			          at: 'code' put: (msg ruleIdentity
					           ifNotNil: [ :r | r name asString ]
					           ifNil: [ 'UnknownRule' ]);
			          at: 'severity' put: msg severity asString;
			          at: 'message' put: msg messageText asString;
			          at: 'element' put: elemName;
			          at: 'elementId' put: elemId;
			          at: 'documentationUrl' put: (msg documentationReference ifNil: [ '' ]);
			          yourself ].

	dc := self findActiveDiagramController.
	(shouldHighlight and: [ dc notNil ]) ifTrue: [
		self runOnUIAndWait: [
			| highlighter |
			self clearHighlightsFor: dc.
			highlighter := self highlighterFor: dc.
			highlighter replaceHighlightsDuring: [
				dc controllers do: [ :ctrl |
					(results highestSeverityFor: ctrl model) ifNotNil: [ :sev |
						| color |
						color := sev == #error
							         ifTrue: [ Color red ]
							         ifFalse: [
								         sev == #warning
									         ifTrue: [ Color orange ]
									         ifFalse: [ Color blue ] ].
						highlighter highlightStrokeOfController: ctrl color: color ] ] ].
			dc updateCanvas.
			dc canvas signalUpdate ] ].

	^ self
		  jsonResponse: (Dictionary new
				   at: 'status' put: 'ok';
				   at: 'count' put: issues size;
				   at: 'engine' put: 'openponk';
				   at: 'issues' put: issues asArray;
				   yourself)
		  status: 200
]

{ #category : 'serialization' }
OPLiveSyncServer >> serializeAssociation: elem [

	| aDict stereo stInstance |
	aDict := Dictionary new.
	aDict at: 'id' put: elem uuid asString.
	aDict at: 'name' put: elem name.
	stInstance := elem appliedStereotypes ifNotEmpty: [ :s | s first ] ifEmpty: [ nil ].
	stereo := stInstance ifNotNil: [ stInstance umlMetaClass name asString ] ifNil: [ nil ].
	aDict at: 'stereotype' put: stereo.
	elem memberEnds size >= 2 ifTrue: [
		| sourceEnd targetEnd |
		sourceEnd := elem memberEnds first.
		targetEnd := elem memberEnds second.
		aDict at: 'from' put: (sourceEnd type ifNotNil: [ :t | t name ] ifNil: [ nil ]).
		aDict at: 'to' put: (targetEnd type ifNotNil: [ :t | t name ] ifNil: [ nil ]).
		aDict at: 'from_mult' put: (self multiplicityStringFor: sourceEnd).
		aDict at: 'to_mult' put: (self multiplicityStringFor: targetEnd).
		aDict at: 'from_role' put: (sourceEnd name ifNil: [ '' ]).
		aDict at: 'to_role' put: (targetEnd name ifNil: [ '' ]).
		aDict at: 'from_aggregation' put: (self aggregationStringFor: sourceEnd).
		aDict at: 'to_aggregation' put: (self aggregationStringFor: targetEnd) ].
	aDict at: 'tags' put: (self modalTagsDictionaryFor: stInstance).
	^ aDict
]

{ #category : 'serialization' }
OPLiveSyncServer >> serializeClassifier: elem inDiagramController: dc [

	| cDict stereo isDataType attrs |
	cDict := Dictionary new.
	isDataType := elem isKindOf: OPUMLDataType.
	cDict at: 'id' put: elem uuid asString.
	cDict at: 'name' put: elem name.
	cDict at: 'isAbstract' put: elem isAbstract.
	cDict at: 'isDataType' put: isDataType.
	stereo := elem appliedStereotypes
		          ifNotEmpty: [ :s | s first umlMetaClass name asString ]
		          ifEmpty: [
			          isDataType
				          ifTrue: [ 'DataType' ]
				          ifFalse: [ nil ] ].
	cDict at: 'stereotype' put: stereo.
	attrs := elem ownedAttributes collect: [ :a |
		         Dictionary new
			         at: 'id' put: a uuid asString;
			         at: 'name' put: a name;
			         at: 'type' put: (a type ifNotNil: [ :t | t name ] ifNil: [ nil ]);
			         at: 'lower' put: a lower;
			         at: 'upper' put: a upper;
			         yourself ].
	cDict at: 'attributes' put: attrs asArray.
	dc ifNotNil: [
		(dc controllerForModel: elem ifNone: [ nil ]) ifNotNil: [ :c |
			c diagramElement ifNotNil: [ :de |
				de bounds ifNotNil: [ :b |
					cDict at: 'bounds' put: (Dictionary new
							 at: 'x' put: b origin x;
							 at: 'y' put: b origin y;
							 at: 'width' put: b extent x;
							 at: 'height' put: b extent y;
							 yourself) ] ] ] ].
	^ cDict
]

{ #category : 'serialization' }
OPLiveSyncServer >> serializeGeneralization: aGeneralization specific: aSpecificElement [

	^ Dictionary new
		  at: 'id' put: aGeneralization uuid asString;
		  at: 'specific' put: aSpecificElement name;
		  at: 'general' put: (aGeneralization general
				   ifNotNil: [ :gen | gen name ]
				   ifNil: [ nil ]);
		  yourself
]

{ #category : 'serialization' }
OPLiveSyncServer >> serializeGeneralizationSet: aGeneralizationSet [

	| generalName specifics |
	generalName := aGeneralizationSet generalizations
		               ifNotEmpty: [ :gs |
			               gs first general
				               ifNotNil: [ :g | g name ]
				               ifNil: [ nil ] ]
		               ifEmpty: [ nil ].
	specifics := (aGeneralizationSet generalizations
		              collect: [ :g |
			              g specific ifNotNil: [ :s | s name ] ifNil: [ nil ] ]
		              thenSelect: #isNotNil) asArray.
	^ Dictionary new
		  at: 'id' put: aGeneralizationSet uuid asString;
		  at: 'name' put: aGeneralizationSet name;
		  at: 'general' put: generalName;
		  at: 'specifics' put: specifics;
		  at: 'isDisjoint' put: aGeneralizationSet isDisjoint;
		  at: 'isCovering' put: aGeneralizationSet isCovering;
		  yourself
]

{ #category : 'serialization' }
OPLiveSyncServer >> serializeNotesIn: aDiagramController [

	| notesList |
	aDiagramController ifNil: [ ^ #(  ) ].
	notesList := OrderedCollection new.
	aDiagramController controllers do: [ :ctrl |
		(ctrl isKindOf: OPNoteController) ifTrue: [
			| note nDict |
			note := ctrl diagramElement.
			nDict := Dictionary new.
			nDict at: 'id' put: ((ctrl model respondsTo: #uuid)
					 ifTrue: [ ctrl model uuid asString ]
					 ifFalse: [ note identityHash asString ]).
			nDict at: 'text' put: (note text ifNil: [ '' ]).
			note bounds ifNotNil: [ :b |
				nDict at: 'bounds' put: (Dictionary new
						 at: 'x' put: b origin x;
						 at: 'y' put: b origin y;
						 at: 'width' put: b extent x;
						 at: 'height' put: b extent y;
						 yourself) ].
			notesList add: nDict ] ].
	^ notesList asArray
]

{ #category : 'helpers' }
OPLiveSyncServer >> setMultiplicity: aString on: aProperty [

	| trimmed |
	aString ifNil: [ ^ self ].
	trimmed := aString asString trimBoth.
	trimmed ifEmpty: [ ^ self ].

	trimmed = '*' ifTrue: [
		aProperty lowerValue: (OPUMLLiteralInteger new value: 0).
		aProperty upperValue: (OPUMLLiteralUnlimitedNatural new value: '*').
		^ self ].

	(trimmed includesSubstring: '..') ifTrue: [
		| parts lowerStr upperStr lower upper |
		parts := trimmed splitOn: '..'.
		lowerStr := parts first trimBoth.
		upperStr := parts second trimBoth.
		lower := lowerStr asInteger ifNil: [ 0 ].
		upper := upperStr = '*'
			         ifTrue: [ '*' ]
			         ifFalse: [ upperStr asInteger ifNil: [ 1 ] ].
		aProperty lowerValue: (OPUMLLiteralInteger new value: lower).
		aProperty upperValue: (OPUMLLiteralUnlimitedNatural new value: upper).
		^ self ].

	(trimmed = '1' or: [ trimmed = '0' ]) ifTrue: [
		| val |
		val := trimmed asInteger.
		aProperty lowerValue: (OPUMLLiteralInteger new value: val).
		aProperty upperValue: (OPUMLLiteralUnlimitedNatural new value: val).
		^ self ].

	aProperty lowerValue: (OPUMLLiteralInteger new value: (trimmed asInteger ifNil: [ 1 ])).
	aProperty upperValue: (OPUMLLiteralUnlimitedNatural new value: (trimmed asInteger ifNil: [ 1 ]))
]

{ #category : 'lifecycle' }
OPLiveSyncServer >> start [

	^ self startOn: self port
]

{ #category : 'lifecycle' }
OPLiveSyncServer >> startOn: aPort [

	| newServer |
	self stop.
	newServer := OPLiveSyncZnServer on: aPort.
	newServer onRequestRespond: [ :req | self handleRequest: req ].
	newServer start.
	port := newServer port.
	server := newServer.
	^ server
]

{ #category : 'lifecycle' }
OPLiveSyncServer >> stop [

	activeHighlighters ifNotNil: [ activeHighlighters removeAll ].
	server ifNotNil: [ :activeServer |
		server := nil.
		[ activeServer stop: true ] on: Error do: [ :e | ] ]
]

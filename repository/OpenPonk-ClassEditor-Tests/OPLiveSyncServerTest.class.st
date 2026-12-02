"
I test OPLiveSyncServer and OPLiveSyncZnServer lifecycle, socket hardening, snapshot cleanup, headless startup gating, and full HTTP REST model/verification roundtrips.
"
Class {
	#name : 'OPLiveSyncServerTest',
	#superclass : 'TestCase',
	#instVars : [
		'liveServer',
		'workbench',
		'project',
		'model'
	],
	#category : 'OpenPonk-ClassEditor-Tests-LiveSync',
	#package : 'OpenPonk-ClassEditor-Tests',
	#tag : 'LiveSync'
}

{ #category : 'helpers' }
OPLiveSyncServerTest >> getJson: aPath [

	| client |
	client := ZnClient new.
	^ [
		  client
			  url: 'http://127.0.0.1:' , liveServer port asString , aPath;
			  get.
		  Dictionary new
			  at: 'statusCode' put: client response code;
			  at: 'body' put: (STONJSON fromString: client contents);
			  yourself ] ensure: [ client close ]
]

{ #category : 'helpers' }
OPLiveSyncServerTest >> openTestWorkbench [

	model := OPUMLPackage new name: 'LiveSyncTestModel'.
	project := OPProject named: 'LiveSyncTestProject'.
	project addModel: model.
	workbench := OPWorkbench new.
	workbench openProject: project.
	^ workbench
]

{ #category : 'helpers' }
OPLiveSyncServerTest >> postJson: aPath body: aDictionary [

	| client |
	client := ZnClient new.
	^ [
		  client
			  url: 'http://127.0.0.1:' , liveServer port asString , aPath;
			  entity: (ZnEntity json: (STONJSON toString: aDictionary));
			  post.
		  Dictionary new
			  at: 'statusCode' put: client response code;
			  at: 'body' put: (STONJSON fromString: client contents);
			  yourself ] ensure: [ client close ]
]

{ #category : 'running' }
OPLiveSyncServerTest >> setUp [

	super setUp.
	OPLiveSyncServer stop.
	OPLiveSyncServer cleanupOrphanedServers.
	liveServer := OPLiveSyncServer new
]

{ #category : 'running' }
OPLiveSyncServerTest >> tearDown [

	[
		liveServer ifNotNil: [
			liveServer stop.
			liveServer := nil ].
		OPLiveSyncServer stop.
		OPLiveSyncServer cleanupOrphanedServers.
		workbench ifNotNil: [
			[ workbench close ] on: Error do: [ :e | ].
			workbench := nil ].
		project := nil.
		model := nil ] ensure: [ super tearDown ]
]

{ #category : 'tests' }
OPLiveSyncServerTest >> testHeadlessStartupDoesNotBindPortByDefault [

	| autostartEnv |
	autostartEnv := OSEnvironment current at: 'OPENPONK_LIVESYNC_AUTOSTART' ifAbsent: [ nil ].
	(Smalltalk isInteractive not and: [ autostartEnv isNil ]) ifTrue: [
		self deny: OPLiveSyncServer shouldAutoStart.
		OPLiveSyncServer startUp: true.
		self deny: OPLiveSyncServer isRunning ]
]

{ #category : 'tests' }
OPLiveSyncServerTest >> testLoadXmiRoundtrip [

	| sourceModel xmi res modelRes classes |
	self openTestWorkbench.
	liveServer startOn: 0.

	sourceModel := OntoUMLExamples exampleBloodDonation.
	xmi := OPUmlModelWithAltSpecURIsSerializer new serializeModel: sourceModel.

	res := self postJson: '/load_xmi' body: (Dictionary new
			        at: 'xmi' put: xmi;
			        at: 'name' put: 'LoadedBloodDonation';
			        at: 'layout' put: true;
			        yourself).
	self assert: (res at: 'statusCode') equals: 200.
	self assert: ((res at: 'body') at: 'modelName') equals: 'LoadedBloodDonation'.
	self assert: ((res at: 'body') at: 'elementsCount') > 0.

	modelRes := self getJson: '/model'.
	self assert: (modelRes at: 'statusCode') equals: 200.
	classes := (modelRes at: 'body') at: 'classes'.
	self assert: (classes anySatisfy: [ :c | (c at: 'name') = 'Person' ])
]

{ #category : 'tests' }
OPLiveSyncServerTest >> testModelRoundtripUpdateDeleteAndVerify [

	| statusRes resPerson resMoney resOrg resEmployee resAssoc resGenSet modelBody classes assocs gens genSets personDict moneyDict assocDict updateRes verifyRes antiRes delRes pngFile exportRes |
	self openTestWorkbench.
	liveServer startOn: 0.

	statusRes := self getJson: '/status'.
	self assert: (statusRes at: 'statusCode') equals: 200.
	self assert: ((statusRes at: 'body') at: 'hasWorkbench') equals: true.
	self assert: ((statusRes at: 'body') at: 'port') equals: liveServer port.

	"1. Create classes, DataType, typed attributes, and extends generalization"
	resPerson := self postJson: '/class' body: (Dictionary new
			              at: 'name' put: 'Person';
			              at: 'stereotype' put: 'kind';
			              at: 'attributes' put: #( 'fullName: String' 'age: Integer' );
			              at: 'x' put: 100;
			              at: 'y' put: 80;
			              yourself).
	self assert: (resPerson at: 'statusCode') equals: 200.
	self assert: ((resPerson at: 'body') at: 'isDataType') equals: false.

	resMoney := self postJson: '/class' body: (Dictionary new
			             at: 'name' put: 'Money';
			             at: 'stereotype' put: 'DataType';
			             at: 'attributes' put: #( 'amount: Real' );
			             yourself).
	self assert: (resMoney at: 'statusCode') equals: 200.
	self assert: ((resMoney at: 'body') at: 'isDataType') equals: true.

	resOrg := self postJson: '/class' body: (Dictionary new
			           at: 'name' put: 'Contract';
			           at: 'stereotype' put: 'Relator';
			           at: 'x' put: 360;
			           at: 'y' put: 80;
			           yourself).
	self assert: (resOrg at: 'statusCode') equals: 200.

	resEmployee := self postJson: '/class' body: (Dictionary new
			                at: 'name' put: 'Employee';
			                at: 'stereotype' put: 'Role';
			                at: 'extends' put: 'Person';
			                at: 'x' put: 100;
			                at: 'y' put: 240;
			                yourself).
	self assert: (resEmployee at: 'statusCode') equals: 200.

	"2. Create association with multiplicities, roles, aggregation, and modal tags"
	resAssoc := self postJson: '/association' body: (Dictionary new
			             at: 'name' put: 'employs';
			             at: 'from' put: 'Contract';
			             at: 'to' put: 'Employee';
			             at: 'stereotype' put: 'ComponentOf';
			             at: 'from_mult' put: '1..1';
			             at: 'to_mult' put: '1..*';
			             at: 'from_role' put: 'contract';
			             at: 'to_role' put: 'worker';
			             at: 'from_aggregation' put: 'composite';
			             at: 'to_aggregation' put: 'none';
			             at: 'essential' put: true;
			             at: 'immutablePart' put: true;
			             yourself).
	self assert: (resAssoc at: 'statusCode') equals: 200.

	"3. Create GeneralizationSet"
	resGenSet := self postJson: '/generalization_set' body: (Dictionary new
			              at: 'name' put: 'PersonRoleGS';
			              at: 'general' put: 'Person';
			              at: 'specifics' put: #( 'Employee' );
			              at: 'is_disjoint' put: true;
			              at: 'is_complete' put: false;
			              yourself).
	self assert: (resGenSet at: 'statusCode') equals: 200.
	self assert: ((resGenSet at: 'body') at: 'count') equals: 1.

	"4. Verify full /model roundtrip"
	modelBody := (self getJson: '/model') at: 'body'.
	classes := modelBody at: 'classes'.
	assocs := modelBody at: 'associations'.
	gens := modelBody at: 'generalizations'.
	genSets := modelBody at: 'generalizationSets'.

	personDict := classes detect: [ :c | (c at: 'name') = 'Person' ].
	self assert: (personDict at: 'stereotype') equals: 'Kind'.
	self assert: (personDict at: 'isDataType') equals: false.
	self assert: (personDict at: 'attributes') size equals: 2.
	self assert: (((personDict at: 'attributes') first) at: 'type') equals: 'String'.
	self assert: (personDict includesKey: 'bounds').

	moneyDict := classes detect: [ :c | (c at: 'name') = 'Money' ].
	self assert: (moneyDict at: 'isDataType') equals: true.

	assocDict := assocs detect: [ :a | (a at: 'name') = 'employs' ].
	self assert: (assocDict at: 'from') equals: 'Contract'.
	self assert: (assocDict at: 'to') equals: 'Employee'.
	self assert: (assocDict at: 'from_mult') equals: '1'.
	self assert: (assocDict at: 'to_mult') equals: '1..*'.
	self assert: (assocDict at: 'from_role') equals: 'contract'.
	self assert: (assocDict at: 'to_role') equals: 'worker'.
	self assert: (assocDict at: 'from_aggregation') equals: 'composite'.
	self assert: ((assocDict at: 'tags') at: 'essential') equals: true.
	self assert: ((assocDict at: 'tags') at: 'immutablePart') equals: true.

	self assert: gens size equals: 1.
	self assert: (gens first at: 'specific') equals: 'Employee'.
	self assert: (gens first at: 'general') equals: 'Person'.
	self assert: genSets size equals: 1.
	self assert: (genSets first at: 'isDisjoint') equals: true.
	self assert: (genSets first at: 'isCovering') equals: false.

	"5. Update class"
	updateRes := self postJson: '/update_class' body: (Dictionary new
			              at: 'name' put: 'Person';
			              at: 'is_abstract' put: true;
			              at: 'attributes' put: #( 'taxId: String' );
			              yourself).
	self assert: (updateRes at: 'statusCode') equals: 200.
	self assert: (((updateRes at: 'body') at: 'class') at: 'isAbstract') equals: true.
	self assert: (((updateRes at: 'body') at: 'class') at: 'attributes') size equals: 1.

	"6. Verify & Antipatterns with highlight + clear_highlights"
	self postJson: '/class' body: (Dictionary new
			 at: 'name' put: 'OrphanRole';
			 at: 'stereotype' put: 'Role';
			 yourself).
	verifyRes := self getJson: '/verify?highlight=true'.
	self assert: (verifyRes at: 'statusCode') equals: 200.
	self assert: ((verifyRes at: 'body') at: 'engine') equals: 'openponk'.
	self assert: ((verifyRes at: 'body') at: 'count') >= 1.
	antiRes := self getJson: '/antipatterns?highlight=true'.
	self assert: (antiRes at: 'statusCode') equals: 200.
	self assert: ((self postJson: '/clear_highlights' body: Dictionary new) at: 'statusCode') equals: 200.

	"7. Export PNG"
	pngFile := FileLocator temp / ('livesync-test-' , UUID new asString , '.png').
	[
		exportRes := self postJson: '/export_png' body: (Dictionary new
				              at: 'path' put: pngFile fullName;
				              yourself).
		self assert: (exportRes at: 'statusCode') equals: 200.
		self assert: pngFile exists ] ensure: [ pngFile ensureDelete ].

	"8. Delete element"
	delRes := self postJson: '/delete' body: (Dictionary new
			           at: 'name' put: 'OrphanRole';
			           at: 'kind' put: 'class';
			           yourself).
	self assert: (delRes at: 'statusCode') equals: 200.
	modelBody := (self getJson: '/model') at: 'body'.
	self deny: ((modelBody at: 'classes') anySatisfy: [ :c | (c at: 'name') = 'OrphanRole' ])
]

{ #category : 'tests' }
OPLiveSyncServerTest >> testPortConflictFailsFastWithoutLingeringProcess [

	| conflictServer conflictPort elapsedMs procNameCountBefore procNameCountAfter |
	liveServer startOn: 0.
	conflictPort := liveServer port.

	procNameCountBefore := Process allSubInstances count: [ :p |
		                       p isTerminated not and: [
			                       p name includesSubstring: 'OPLiveSyncZnServer HTTP 127.0.0.1:' , conflictPort asString ] ].

	conflictServer := OPLiveSyncServer new.
	elapsedMs := Time millisecondsToRun: [
		             self
			             should: [ conflictServer startOn: conflictPort ]
			             raise: Error ].
	self assert: elapsedMs < 1500 description: 'Port conflict must fail fast in <1500ms'.
	self deny: conflictServer isRunning.

	procNameCountAfter := Process allSubInstances count: [ :p |
		                      p isTerminated not and: [
			                      p name includesSubstring: 'OPLiveSyncZnServer HTTP 127.0.0.1:' , conflictPort asString ] ].
	self assert: procNameCountAfter equals: procNameCountBefore
]

{ #category : 'tests' }
OPLiveSyncServerTest >> testRapidStartStopFiveTimesOnSamePort [

	| testPort statusRes |
	liveServer startOn: 0.
	testPort := liveServer port.
	liveServer stop.

	1 to: 5 do: [ :i |
		liveServer startOn: testPort.
		self assert: liveServer isRunning.
		statusRes := self getJson: '/status'.
		self assert: (statusRes at: 'statusCode') equals: 200.
		self assert: ((statusRes at: 'body') at: 'port') equals: testPort.
		liveServer stop.
		self deny: liveServer isRunning.
		self assert: (OPLiveSyncServer isPortAvailable: testPort) ]
]

{ #category : 'tests' }
OPLiveSyncServerTest >> testShutDownSnapshotStopsServerAndReleasesPort [

	| testPort |
	OPLiveSyncServer startOn: 0.
	testPort := OPLiveSyncServer default port.
	self assert: OPLiveSyncServer isRunning.
	self deny: (OPLiveSyncServer isPortAvailable: testPort).

	OPLiveSyncServer shutDown: false.
	self deny: OPLiveSyncServer isRunning.
	self assertEmpty: (OPLiveSyncZnServer allSubInstances select: [ :s | s isRunning ]).
	self assert: (OPLiveSyncServer isPortAvailable: testPort)
]

{ #category : 'tests' }
OPLiveSyncServerTest >> testStatusIgnoresClosedWorkbenchAndNonUMLModels [

	| closedWb statusRes |
	self openTestWorkbench.
	liveServer startOn: 0.

	statusRes := self getJson: '/status'.
	self assert: (statusRes at: 'statusCode') equals: 200.
	self assert: ((statusRes at: 'body') at: 'hasWorkbench') equals: true.

	closedWb := workbench.
	workbench := nil.
	closedWb close.

	statusRes := self getJson: '/status'.
	self assert: (statusRes at: 'statusCode') equals: 200.
	self assert: ((statusRes at: 'body') at: 'hasWorkbench') equals: false.

	self assert: (liveServer elementsCountForModel: Object new) equals: 0.
	self assert: (liveServer elementsCountForModel: nil) equals: 0.
	self assert: (liveServer elementsCountForModel: (OPUMLPackage new name: 'Empty')) equals: 0.

	self assert: closedWb notNil
]

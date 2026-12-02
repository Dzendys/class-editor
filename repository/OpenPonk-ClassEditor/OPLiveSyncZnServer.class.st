"
I am a hardened Zinc HTTP server subclass for OPLiveSyncServer.
I bind strictly to 127.0.0.1 synchronously before forking, run my accept loop at lowIOPriority to avoid starving the UI/OS thread, and release all sockets and client connections deterministically on stop.
"
Class {
	#name : 'OPLiveSyncZnServer',
	#superclass : 'ZnManagingMultiThreadedServer',
	#instVars : [
		'isStopping'
	],
	#category : 'OpenPonk-ClassEditor-LiveSync',
	#package : 'OpenPonk-ClassEditor',
	#tag : 'LiveSync'
}

{ #category : 'accessing' }
OPLiveSyncZnServer >> bindingAddress [

	^ self optionAt: #bindAddress ifAbsent: [ #[ 127 0 0 1 ] ]
]

{ #category : 'private' }
OPLiveSyncZnServer >> createBoundServerSocket [

	| socket bindPort |
	bindPort := self port.
	socket := Socket newTCP.
	[
		| bufferSize |
		[ socket setOption: 'SO_REUSEADDR' value: (OSPlatform current isWindows ifTrue: [ 0 ] ifFalse: [ 1 ]) ] on: Error do: [ :e | ].
		[ socket setOption: 'TCP_NODELAY' value: 1 ] on: Error do: [ :e | ].
		bufferSize := [ ZnNetworkingUtils socketBufferSize ] on: Error do: [ 4096 ].
		[ socket setOption: 'SO_SNDBUF' value: bufferSize ] on: Error do: [ :e | ].
		[ socket setOption: 'SO_RCVBUF' value: bufferSize ] on: Error do: [ :e | ].
		socket
			listenOn: bindPort
			backlogSize: ZnNetworkingUtils listenBacklogSize
			interface: self bindingAddress.
		socket isValid ifFalse: [ Error signal: 'Socket invalid after listen' ].
		bindPort isZero ifTrue: [ self optionAt: #port put: socket port ].
		^ socket ]
		on: Error
		do: [ :ex |
			[ socket closeAndDestroy ] on: Error do: [ :ignore | ].
			Error signal: 'OPLiveSyncZnServer failed to bind 127.0.0.1:' , bindPort asString ]
]

{ #category : 'initialization' }
OPLiveSyncZnServer >> initialize [

	super initialize.
	isStopping := false
]

{ #category : 'testing' }
OPLiveSyncZnServer >> isRunning [

	^ isStopping ~~ true and: [
		  process isNotNil and: [ serverSocket isNotNil and: [ serverSocket isValid ] ] ]
]

{ #category : 'testing' }
OPLiveSyncZnServer >> isStopping [

	^ isStopping == true
]

{ #category : 'private' }
OPLiveSyncZnServer >> releaseServerSocket [

	| sock address boundPort |
	sock := serverSocket.
	serverSocket := nil.
	sock ifNil: [ ^ self ].
	address := [ sock address ] on: Error do: [ nil ].
	boundPort := [ sock port ] on: Error do: [ nil ].
	[ sock closeAndDestroy ]
		on: Error
		do: [ [ sock destroy ] on: Error do: [ :ignore | ] ].
	self logServerSocketReleasedAddress: address port: boundPort
]

{ #category : 'private' }
OPLiveSyncZnServer >> safeListenLoop [

	| consecutiveFailures |
	consecutiveFailures := 0.
	[
		[ isStopping == true ] whileFalse: [
			(serverSocket isNil or: [ serverSocket isValid not ])
				ifTrue: [
					isStopping == true ifTrue: [ ^ self ].
					consecutiveFailures := consecutiveFailures + 1.
					consecutiveFailures > 3 ifTrue: [
						isStopping := true.
						NonInteractiveTranscript stdout
							show: 'OPLiveSyncZnServer: stopping after repeated socket failures on 127.0.0.1:';
							show: self port asString;
							cr.
						^ self ].
					(Delay forMilliseconds: 250) wait.
					isStopping == true ifTrue: [ ^ self ].
					[ serverSocket := self createBoundServerSocket ]
						on: Error
						do: [ :ex | serverSocket := nil ] ]
				ifFalse: [
					consecutiveFailures := 0.
					[ self serveConnectionsOn: serverSocket ]
						on: Error
						do: [ :ex |
							isStopping == true ifFalse: [ (Delay forMilliseconds: 100) wait ] ] ] ] ]
		ensure: [ self releaseServerSocket ]
]

{ #category : 'lifecycle' }
OPLiveSyncZnServer >> start [

	self stop: false.
	isStopping := false.
	serverSocket := self createBoundServerSocket.
	self logServerSocketBound.
	process := [ self safeListenLoop ]
		           forkAt: Processor lowIOPriority
		           named: 'OPLiveSyncZnServer HTTP 127.0.0.1:' , self port asString.
	self logStarted
]

{ #category : 'lifecycle' }
OPLiveSyncZnServer >> stop: unregister [

	| activeProcess |
	isStopping := true.
	self releaseServerSocket.
	(self respondsTo: #closeConnections) ifTrue: [
		[ self closeConnections ] on: Error do: [ :ignore | ] ].
	activeProcess := process.
	process := nil.
	activeProcess ifNotNil: [
		[ activeProcess terminate ] on: Error do: [ :ignore | ] ].
	unregister ifTrue: [ self unregister ].
	self closeDelegate.
	self logStopped
]

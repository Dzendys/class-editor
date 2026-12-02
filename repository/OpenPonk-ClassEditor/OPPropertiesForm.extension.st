Extension { #name : 'OPPropertiesForm' }

{ #category : '*OpenPonk-ClassEditor' }
OPPropertiesForm >> bindEditableDroplist: aLabel accessor: anAccessor description: aDescription configuration: aConfigBlock [
	| control binding |
	control := self addEditableDroplist: aLabel.
	aConfigBlock ifNotNil: [ aConfigBlock value: control ].
	binding := OPFormDropListBinding new
		form: self
		presenter: control
		accessor: anAccessor
		description: aDescription.
	self bindings add: binding.
	^ control
]

{ #category : '*OpenPonk-ClassEditor' }
OPPropertiesForm >> bindEditableDroplist: aLabel accessor: anAccessor description: aDescription [
	^ self
		bindEditableDroplist: aLabel
		accessor: anAccessor
		description: aDescription
		configuration: nil
]

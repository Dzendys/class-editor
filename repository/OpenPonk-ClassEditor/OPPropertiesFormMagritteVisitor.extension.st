Extension { #name : 'OPPropertiesFormMagritteVisitor' }

{ #category : '*OpenPonk-ClassEditor' }
OPPropertiesFormMagritteVisitor >> visitSingleOptionDescription: aSingleOptionDescription [
	| bindSelector |
	bindSelector := aSingleOptionDescription isExtensible
		ifTrue: [ #bindEditableDroplist:accessor:description:configuration: ]
		ifFalse: [ #bindDroplist:accessor:description:configuration: ].
	form
		perform: bindSelector
		withArguments: {
			aSingleOptionDescription label.
			aSingleOptionDescription accessor.
			aSingleOptionDescription.
			[ :dropList |
				dropList
					items: aSingleOptionDescription options;
					enabled: aSingleOptionDescription isReadOnly not;
					display: [ :each | aSingleOptionDescription labelForOption: each ];
					displayIcon: [ :each :item | aSingleOptionDescription iconForOption: each ] ] }
]

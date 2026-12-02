Extension { #name : 'OPMorphicEditableDropListAdapter' }

{ #category : '*OpenPonk-ClassEditor' }
OPMorphicEditableDropListAdapter >> addToList: anItem [
	self model addAndSelectItemLabeled: anItem asString do: [  ]
]

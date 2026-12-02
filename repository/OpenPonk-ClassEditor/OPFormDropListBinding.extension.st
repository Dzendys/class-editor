Extension { #name : 'OPFormDropListBinding' }

{ #category : '*OpenPonk-ClassEditor' }
OPFormDropListBinding >> applyModelValueToPresenter: aValue [
	presenter selectedItem = aValue ifTrue: [ ^ self ].
	aValue
		ifNotNil: [
			((presenter respondsTo: #items) and: [ presenter items includes: aValue ])
				ifTrue: [
					(presenter respondsTo: #selectItem:) ifTrue: [ presenter selectItem: aValue ] ]
				ifFalse: [
					((description ifNotNil: [ :d | d isExtensible ] ifNil: [ false ]) and: [
						presenter respondsTo: #addAndSelectItemLabeled:do: ])
							ifTrue: [ presenter addAndSelectItemLabeled: aValue do: [ ] ] ] ]
		ifNil: [
			(presenter respondsTo: #resetSelection)
				ifTrue: [ presenter resetSelection ]
				ifFalse: [
					(presenter respondsTo: #selectIndex:) ifTrue: [ presenter selectIndex: 0 ] ] ]
]

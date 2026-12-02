Extension { #name : 'OPEditableDropListMorph' }

{ #category : '*OpenPonk-ClassEditor' }
OPEditableDropListMorph >> newContentMorph [
	"Answer a new content morph"
	| pt |
	pt := RubPluggableTextFieldMorph new
		alwaysAccept: true;
		on: self
		text: #content
		accept: #content:
		readSelection: nil
		menu: nil;
		acceptOnCR: true;
		getEnabledSelector: nil;
		font: self theme textFont;
		cornerStyle: (self theme textEntryCornerStyleIn: self);
		hResizing: #spaceFill;
		setBalloonText: nil.
	pt announcer when: MorphLostFocus do: [ :ann | pt acceptTextInModel ] for: self.
	^ pt
]

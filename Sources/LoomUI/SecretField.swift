import LoomCore

public protocol LoomSecretInput: LoomNativeTextInput, LoomSecretHolder {}

extension CodeFieldLayer: LoomSecretHolder {
    var secretText: String { code }
    func submitSecretText() { invoke() }
}

extension LoomSecretField {
    func attach(_ input: LoomSecretInput, in owner: LoomView) {
        attach(input) { [weak owner, weak input] in owner?.focusSecret(input?.responder, in: input?.view) == true }
    }

    func attach(_ input: LoomFieldSecretInput, in owner: LoomView) {
        attach(input) { [weak owner, weak input] in owner?.focusSecret(input?.field, in: input?.field) == true }
    }

    func attach(_ field: CodeFieldLayer) {
        attach(field) { [weak field] in field?.view?.focusSecret(field?.responder, in: field?.view) == true }
    }
}

extension LoomView {
    public func bindSecretField(_ name: String, _ field: LoomSecretField) {
        let previous = secretFields.updateValue(field, forKey: name)
        for (id, control) in natives {
            guard let input = control as? LoomSecretInput, let e = renderer.controls[id], LoomSecretFieldPolicy.matchesBoundName(e.style.secretField, boundName: name) else { continue }
            previous?.detach(input)
            field.attach(input, in: self)
        }
        for (id, input) in fallbackSecrets {
            guard let e = renderer.controls[id], LoomSecretFieldPolicy.matchesBoundName(e.style.secretField, boundName: name) else { continue }
            previous?.detach(input)
            field.attach(input, in: self)
        }
        for (_, e) in renderer.controls where LoomSecretFieldPolicy.matchesBoundCodeField(isCodeField: e.kind == .codeField, elementSecretField: e.style.secretField, boundName: name) {
            guard let cells = e.renderObject as? CodeFieldLayer else { continue }
            cells.view = self
            previous?.detach(cells)
            cells.configure(e, theme: renderer.theme)
        }
    }

    public func secretField(_ name: String) -> LoomSecretField {
        if let field = secretFields[name] { return field }
        let field = LoomSecretField()
        bindSecretField(name, field)
        return field
    }

    func attachSecretField(_ e: Element, _ control: LoomNativeControl) {
        let name = e.style.secretField
        guard LoomSecretFieldPolicy.shouldAttachSecretField(named: name), let input = control as? LoomSecretInput else { return }
        secretField(name).attach(input, in: self)
    }

    func attachFallbackSecret(_ e: Element, _ field: LoomSecretTextHost, id: ObjectIdentifier) {
        guard LoomSecretFieldPolicy.shouldAttachSecretField(named: e.style.secretField) else { return }
        let input = LoomFieldSecretInput(field: field) { [weak self, weak e] text in
            guard let self, let e else { return }
            self.performSecretSubmit(e, text)
        }
        fallbackSecrets[id] = input
        secretField(e.style.secretField).attach(input, in: self)
    }

    func performSecretEdit(_ e: Element, _ value: Value) {
        guard let action = e.style.onChange else { return }
        runtime.perform(action: action, on: e, arguments: [LoomSecretEdit.report(value)])
    }

    func performSecretSubmit(_ e: Element, _ text: String) {
        secretFields[e.style.secretField]?.onSubmit?(text)
        if let action = e.style.onTap { runtime.perform(action: action, on: e) }
    }

    fileprivate func focusSecret(_ target: LoomFocusTarget?, in host: LoomHost?) -> Bool {
        guard !isPassivePreview, let target, let window = host?.appKitView?.window else { return false }
        return LoomSecretFieldPolicy.resolveFocus(
            isPassivePreview: isPassivePreview,
            isAlreadyFocused: window.focusTarget === target,
            requestFocus: window.makeFirstResponder(target)
        )
    }

    @_spi(LoomTools) public func automationTypeSecret(_ input: String, into element: Element) -> Bool {
        guard LoomSecretFieldPolicy.canAutomationType(
            isVisible: automationVisible(element),
            isDisabled: element.style.disabled,
            isTextField: element.kind == .textField,
            isCodeField: element.kind == .codeField
        ) else { return false }
        let holder: LoomSecretHolder?
        if element.kind == .codeField {
            holder = element.renderObject as? CodeFieldLayer
        } else {
            holder = (materialize(element) as? LoomSecretInput) ?? fallbackSecrets[ObjectIdentifier(element)]
        }
        guard let holder else { return false }
        holder.setSecretText(LoomSecretFieldPolicy.appendedSecretText(existing: holder.secretText, input: input))
        performSecretEdit(element, .string(holder.secretText))
        return true
    }
}

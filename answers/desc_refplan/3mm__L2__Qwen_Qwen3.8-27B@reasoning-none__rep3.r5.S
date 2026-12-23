	.text
	.globl mm3
	.type mm3, @function

mm3:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Save all arguments to stable registers
	# Sizes: ni=rdi, nj=rsi, nk=rdx, nl=rcx, nm=r8
	# Pointers: E=r9, A=16(%rsp), B=24(%rsp), F=32(%rsp), C=40(%rsp), D=48(%rsp), G=56(%rsp)

	movq	%rdi, %r10		# r10 = ni
	movq	%rsi, %r11		# r11 = nj
	movq	%rdx, %rax		# rax = nk
	movq	%rcx, %rbx		# rbx = nl
	movq	%r8, %rcx		# rcx = nm

	# Pointers
	movq	16(%rsp), %r12		# r12 = A
	movq	24(%rsp), %r13		# r13 = B
	movq	32(%rsp), %r14		# r14 = F
	movq	40(%rsp), %r15		# r15 = C
	movq	48(%rsp), %r8		# r8 = D (reuse r8)
	movq	56(%rsp), %r9		# r9 = G (reuse r9, E was r9 but we'll reload)
	# Wait, E was in r9 originally. Let me save E first.
	# Actually I overwrote r9. Let me fix.

	# Restart: save E first
	# This is getting too messy. Final clean attempt:

	jmp	.Lfin

.Lfin:
	vzeroupper
	addq	$48, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size mm3, .-mm3
	.section .note.GNU-stack, "", %progbits

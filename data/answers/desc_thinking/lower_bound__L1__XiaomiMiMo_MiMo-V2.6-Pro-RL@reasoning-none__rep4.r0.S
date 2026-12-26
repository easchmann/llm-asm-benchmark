	.text
	.globl	lower_bound
	.type	lower_bound, @function
lower_bound:
	# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14

	movq	%rsi, %rbx		# rbx = sorted
	movq	%rcx, %r13		# r13 = keys
	movq	%r8,  %r12		# r12 = idx
	movq	%rdx, %r14		# r14 = remaining queries

.Lquery_loop:
	testq	%r14, %r14
	jz	.Ldone

	movq	(%r13), %rcx		# rcx = key

	# binary search: smallest i in [0,n] with sorted[i] >= key
	xorl	%eax, %eax		# lo = 0
	movq	%rdi, %rsi		# hi = n
.Lbin_loop:
	cmpq	%rsi, %rax
	jge	.Lbin_done
	leaq	(%rax,%rsi), %rdx
	shrq	%rdx			# mid
	cmpq	%rcx, (%rbx,%rdx,8)
	jge	.Lgo_left
	leaq	1(%rdx), %rax
	jmp	.Lbin_loop
.Lgo_left:
	movq	%rdx, %rsi
	jmp	.Lbin_loop
.Lbin_done:

	movq	%rax, (%r12)		# idx[t] = result

	addq	$8, %r13
	addq	$8, %r12
	decq	%r14
	jmp	.Lquery_loop

.Ldone:
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	lower_bound, .-lower_bound

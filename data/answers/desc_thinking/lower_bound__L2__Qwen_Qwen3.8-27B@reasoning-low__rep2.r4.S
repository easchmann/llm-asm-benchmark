	.text
	.globl lower_bound
	.type lower_bound, @function

lower_bound:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# %rdi=n, %rsi=sorted, %rdx=q, %rcx=keys, %r8=idx
	movq	%rdi, %rbx      # n
	movq	%rsi, %r12     # sorted
	movq	%rdx, %r13     # q
	movq	%rcx, %r14     # keys
	movq	%r8,  %r15     # idx

.Lloop:
	testq	%r13, %r13
	jz	.Ldone

	movq	(%r14), %r11   # key
	xorq	%r10, %r10     # lo = 0
	movq	%rbx, %r9      # hi = n

.Lbs:
	cmpq	%r9, %r10
	jge	.Lfound
	# mid = lo + (hi - lo) / 2  (overflow-safe)
	movq	%r9, %rax
	subq	%r10, %rax
	shrq	$1, %rax
	addq	%r10, %rax      # rax = mid
	cmpq	%r11, 0(%r12, %rax, 8)
	jge	.Lgo_left
	leaq	1(%rax), %r10   # lo = mid + 1
	jmp	.Lbs
.Lgo_left:
	movq	%rax, %r9       # hi = mid
	jmp	.Lbs

.Lfound:
	movq	%r10, (%r15)   # *idx = lo
	addq	$8, %r14
	addq	$8, %r15
	decq	%r13
	jmp	.Lloop

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size lower_bound, .-lower_bound
	.section .note.GNU-stack,"",@progbits

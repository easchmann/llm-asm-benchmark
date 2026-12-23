	.text
	.globl	bicg
	.type	bicg, @function

bicg:
	# Arguments:
	# %rdi = m
	# %rsi = n
	# %rdx = A (const double*)
	# %rcx = s (double*)
	# %r8  = q (double*)
	# %r9  = p (const double*)
	# %r10 = r (const double*)

	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r11
	pushq	%r10

	movq	%rdi, %rbx    # m
	movq	%rsi, %r12    # n
	movq	%rdx, %r13    # A
	movq	%rcx, %r14    # s
	movq	%r8,  %r15    # q
	movq	%r9,  %r11    # p
	movq	%r10, %r10    # r (keep in r10)

	# Zero s: s[0..m-1] = 0
	movq	%r14, %rdi
	movq	%rbx, %rcx
	cmpq	$0, %rcx
	jle	.Lzero_done
.Lzero_loop:
	movsd	$(0.0), (%rdi)
	addq	$8, %rdi
	decq	%rcx
	jg	.Lzero_loop
.Lzero_done:

	# Main loop: for i in 0..n-1
	movq	$0, %rax
	cmpq	%r12, %rax
	jge	.Ldone

.Lrow_loop:
	# row_ptr = A + i * m * 8
	movq	%rax, %rcx
	imulq	%rbx, %rcx
	leaq	(%r13, %rcx, 8), %r11  # Oops, r11 is p. Use %r9 instead? No, r9 was p originally.
	
	# I need to be careful. Let me use %r9 for the row pointer and keep p in a saved register
	# Actually, let me re-examine: I saved r11 and r10. Let me use %r9 for row pointer
	# but I need to reload p. Actually, let me just use different registers properly.

	# Let me redo: I'll use %r9 as a general purpose register for the row pointer
	# and I need to remember that p is in %r11 (saved), r is in %r10 (saved)
	
	# Reload: row pointer
	movq	%rax, %rcx
	imulq	%rbx, %rcx
	leaq	(%r13, %rcx, 8), %r9  # r9 = &A[i][0]

	# r_i = r[i]
	movsd	(%r10, %rax, 8), %xmm1

	# q_i = 0
	vxorpd	%xmm2, %xmm2, %xmm2

	# Inner loop over j=0..m-1
	movq	%rbx, %rcx		# rcx = m (j counter)
	leaq	(%r14, $0), %rsi	# rsi = &s[0]
	leaq	(%r11, $0), %rdi	# rdi = &p[0]

.Linner:
	# j loop
	movsd	(%r9), %xmm3		# xmm3 = A[i][j]
	movsd	(%rdi), %xmm4		# xmm4 = p[j]
	mulsd	%xmm3, %xmm4		# xmm4 = A*p
	addsd	%xmm4, %xmm2		# xmm2 += A*p  (q_i)
	# s[j] += r_i * A[i][j]
	mulsd	%xmm1, %xmm3		# xmm3 = r_i * A[i][j]
	movsd	(%rsi), %xmm5		# xmm5 = s[j]
	addsd	%xmm3, %xmm5		# xmm5 += r_i * A
	movsd	%xmm5, (%rsi)		# s[j] = xmm5

	addq	$8, %r9
	addq	$8, %rsi
	addq	$8, %rdi
	decq	%rcx
	jg	.Linner

	# Store q[i]
	movsd	%xmm2, (%r15, %rax, 8)

	incq	%rax
	cmpq	%r12, %rax
	jl	.Lrow_loop
.Ldone:

	popq	%r10
	popq	%r11
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	bicg, .-bicg
	.section	.note.GNU-stack,"",@progbits

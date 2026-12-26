	.text
	.globl	syrk
	.type	syrk, @function
syrk:
	# Arguments:
	# %rdi = n
	# %rsi = m
	# %xmm0 = alpha
	# %xmm1 = beta
	# %rdx = C
	# %rcx = A

	# Save callee-saved registers
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r8
	pushq	%r9
	pushq	%r10
	pushq	%r11
	movq	%rsp, %rbp

	# Save scalar args to stack (since they're in xmm0/xmm1 which are caller-saved,
	# but we need them throughout; let's keep them in xmm registers)
	# Actually, xmm0 and xmm1 are caller-saved, so we can use them as local registers.
	# But we need to save them if we overwrite. Let's just use them directly.

	movq	%rdi, %r12		# n
	movq	%rsi, %r13		# m
	movq	%rdx, %r14		# C
	movq	%rcx, %r15		# A

	# If n <= 0, return (problem says n >= 1, but be safe)
	cmpq	$0, %r12
	jle	.Ldone

	# xmm0 = alpha, xmm1 = beta (already in these registers from call)

	# Loop over i from 0 to n-1
	movq	$0, %r8		# i
.Li_loop:
	cmpq	%r12, %r8
	jge	.Ldone

	# Compute base pointer for C[i*n]
	movq	%r8, %rax
	imulq	%r12, %rax		# rax = i * n
	leaq	(%r14, %rax, 8), %rbx  # rbx = &C[i*n]

	# Phase 1: C[i*n + j] *= beta for j = 0..i
	movq	$0, %r9		# j
.Lbeta_loop:
	cmpq	%r8, %r9
	jg	.Lbeta_done

	movsd	(%rbx, %r9, 8), %xmm3
	mulsd	%xmm1, %xmm3
	movsd	%xmm3, (%rbx, %r9, 8)

	incl	%r9
	jmp	.Lbeta_loop
.Lbeta_done:

	# Phase 2: for k = 0..m-1
	movq	$0, %r10		# k
.Lk_loop:
	cmpq	%r13, %r10
	jge	.Li_next

	# Compute A[i*m + k]
	movq	%r8, %rax
	imulq	%r13, %rax		# rax = i * m
	addq	%r10, %rax		# rax = i * m + k
	leaq	(%r15, %rax, 8), %rax  # rax = &A[i*m + k]
	movsd	(%rax), %xmm2	# xmm2 = A[i*m + k]

	# For j = 0..i:
	movq	$0, %r9		# j
.Lj_loop:
	cmpq	%r8, %r9
	jg	.Lj_done

	# Compute A[j*m + k]
	movq	%r9, %rax
	imulq	%r13, %rax		# rax = j * m
	addq	%r10, %rax		# rax = j * m + k
	leaq	(%r15, %rax, 8), %rax  # rax = &A[j*m + k]
	movsd	(%rax), %xmm3	# xmm3 = A[j*m + k]

	# product = alpha * A[i*m+k] * A[j*m+k]
	mulsd	%xmm2, %xmm3	# xmm3 = A[i*m+k] * A[j*m+k]
	mulsd	%xmm0, %xmm3	# xmm3 = alpha * product

	# C[i*n + j] += xmm3
	addsd	%xmm3, (%rbx, %r9, 8)

	incl	%r9
	jmp	.Lj_loop
.Lj_done:

	incl	%r10
	jmp	.Lk_loop

.Li_next:
	incl	%r8
	jmp	.Li_loop

.Ldone:
	popq	%r11
	popq	%r10
	popq	%r9
	popq	%r8
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	syrk, .-syrk

	.section	.note.GNU-stack,"",@progbits

	.globl	syrk
	.type	syrk, @function
	.text

syrk:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %rbx		# rbx = n
	movq	%rsi, %r12		# r12 = m
	movq	%rdx, %r13		# r13 = C
	movq	%rcx, %r14		# r14 = A
	# xmm0 = alpha, xmm1 = beta

	xorq	%r15, %r15		# i = 0

.Louter:
	cmpq	%rbx, %r15
	jge	.Lend

	# rdi = &A[i*m]  (base for row i, unchanged during inner loop)
	imulq	%r12, %r15
	salq	$3, %r15
	leaq	(%r14, %r15), %rdi

	xorq	%rcx, %rcx		# j = 0

.Linner:
	cmpq	%r15, %rcx
	jg	.Lnext_i

	# rdx = &A[j*m]
	movq	%rcx, %rdx
	imulq	%r12, %rdx
	salq	$3, %rdx
	leaq	(%r14, %rdx), %rdx

	# Dot product: rdi = &A[i*m], rdx = &A[j*m], length m in r12
	movq	%rdi, %rax		# rax = temp copy, will be advanced
	vpxor	%ymm4, %ymm4, %ymm4
	vpxor	%ymm5, %ymm5, %ymm5
	vpxor	%ymm6, %ymm6, %ymm6
	vpxor	%ymm7, %ymm7, %ymm7

	# Process 16 elements per iteration (4 groups of 4 doubles)
	movq	%r12, %r9
	shrq	$4, %r9

.Ldot16:
	testq	%r9, %r9
	jz	.Ldot_rem16
	vmovupd	(%rax), %ymm2
	vmulpd	(%rdx), %ymm2, %ymm2
	vaddpd	%ymm2, %ymm4, %ymm4
	vmovupd	32(%rax), %ymm2
	vmulpd	32(%rdx), %ymm2, %ymm2
	vaddpd	%ymm2, %ymm5, %ymm5
	vmovupd	64(%rax), %ymm2
	vmulpd	64(%rdx), %ymm2, %ymm2
	vaddpd	%ymm2, %ymm6, %ymm6
	vmovupd	96(%rax), %ymm2
	vmulpd	96(%rdx), %ymm2, %ymm2
	vaddpd	%ymm2, %ymm7, %ymm7
	addq	$128, %rax
	addq	$128, %rdx
	decq	%r9
	jmp	.Ldot16

.Ldot_rem16:
	# Handle (m & 15) remaining elements in groups of 4
	movq	%r12, %r9
	andq	$15, %r9
	shrq	$2, %r9

.Ldot4:
	testq	%r9, %r9
	jz	.Ldot_rem4
	vmovupd	(%rax), %ymm2
	vmulpd	(%rdx), %ymm2, %ymm2
	vaddpd	%ymm2, %ymm4, %ymm4
	addq	$32, %rax
	addq	$32, %rdx
	decq	%r9
	jmp	.Ldot4

.Ldot_rem4:
	# Handle (m & 3) remaining scalar elements
	movq	%r12, %r9
	andq	$3, %r9
	vpxor	%xmm3, %xmm3, %xmm3

.Ldot_scalar:
	testq	%r9, %r9
	jz	.Ldot_sum
	movsd	(%rax), %xmm2
	mulsd	(%rdx), %xmm2
	addsd	%xmm2, %xmm3
	addq	$8, %rax
	addq	$8, %rdx
	decq	%r9
	jmp	.Ldot_scalar

.Ldot_sum:
	# Add scalar remainder into first lane of ymm4
	addsd	%xmm3, %xmm4

	# Sum the four 4-lane accumulators
	vaddpd	%ymm4, %ymm5, %ymm4
	vaddpd	%ymm6, %ymm7, %ymm6
	vaddpd	%ymm4, %ymm6, %ymm4

	# Horizontal sum of 4 doubles in ymm4
	vextractf128	$1, %ymm4, %xmm5
	vaddpd	%xmm5, %xmm4, %xmm4
	movhlps	%xmm4, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4

	# C[i*n + j] = beta * C[i*n + j] + alpha * dot
	movq	%r15, %r8
	imulq	%rbx, %r8
	addq	%rcx, %r8
	salq	$3, %r8
	leaq	(%r13, %r8), %r8

	movsd	(%r8), %xmm3
	mulsd	%xmm1, %xmm3
	mulsd	%xmm0, %xmm4
	addsd	%xmm4, %xmm3
	movsd	%xmm3, (%r8)

	incq	%rcx
	jmp	.Linner

.Lnext_i:
	incq	%r15
	jmp	.Louter

.Lend:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

.size	syrk, .-syrk
	.section	.note.GNU-stack,"",@progbits

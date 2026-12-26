	.text
	.globl	syrk
	.type	syrk, @function

# void syrk(long n, long m, double alpha, double beta,
#           double *C, const double *A)
#
# Arguments:
#   %rdi  = n
#   %rsi  = m
#   %xmm0 = alpha
#   %xmm1 = beta
#   %rdx  = C
#   %rcx  = A

syrk:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		# r12 = n
	movq	%rsi, %r13		# r13 = m
	movq	%rdx, %r14		# r14 = C base
	movq	%rcx, %r15		# r15 = A base

	leaq	0(,%r12,8), %rdi	# rdi = C row stride in bytes
	leaq	0(,%r13,8), %rsi	# rsi = A row stride in bytes

	xorl	%ebx, %ebx		# i = 0
	movq	%r14, %r8		# r8  = &C[i][0]
	movq	%r15, %r9		# r9  = &A[i][0]

.Lrow_loop:
	xorl	%r10d, %r10d		# j = 0
	movq	%r15, %r11		# r11 = &A[j][0]

.Lcolumn_loop:
	# Compute dot = sum_k A[i][k] * A[j][k].
	movq	%r9, %rcx		# pointer into A row i
	movq	%r11, %rdx		# pointer into A row j
	movq	%r13, %rax		# remaining element count
	vxorpd	%ymm2, %ymm2, %ymm2	# four-lane dot-product accumulator

.Ldot_vector_test:
	cmpq	$4, %rax
	jb	.Ldot_reduce

	vmovupd	(%rcx), %ymm4
	vmulpd	(%rdx), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2

	addq	$32, %rcx
	addq	$32, %rdx
	subq	$4, %rax
	jmp	.Ldot_vector_test

.Ldot_reduce:
	# Reduce the four vector lanes to one scalar in xmm2.
	vextractf128 $1, %ymm2, %xmm3
	vaddpd	%xmm3, %xmm2, %xmm2
	vunpckhpd %xmm2, %xmm2, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2

	testq	%rax, %rax
	jz	.Ldot_finished

.Ldot_scalar_loop:
	vmovsd	(%rcx), %xmm3
	vmulsd	(%rdx), %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2

	addq	$8, %rcx
	addq	$8, %rdx
	decq	%rax
	jnz	.Ldot_scalar_loop

.Ldot_finished:
	# C[i][j] = beta * C[i][j] + alpha * dot.
	vmulsd	(%r8,%r10,8), %xmm1, %xmm3
	vmulsd	%xmm0, %xmm2, %xmm2
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	%xmm2, (%r8,%r10,8)

	incq	%r10
	addq	%rsi, %r11		# advance to A row j+1
	cmpq	%rbx, %r10
	jle	.Lcolumn_loop		# continue while j <= i

	incq	%rbx
	addq	%rdi, %r8		# advance C to row i+1
	addq	%rsi, %r9		# advance A to row i+1
	cmpq	%r12, %rbx
	jb	.Lrow_loop

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	syrk, .-syrk
	.section	.note.GNU-stack,"",@progbits

	.text
	.globl	gemm
	.type	gemm, @function

# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# Register use after the prologue:
#   r12 = number of rows of C/A still to process
#   r13 = nj
#   r14 = nk
#   r15 = pointer to the current row of C
#   rbx = pointer to the current row of A
#   r9  = base pointer of B
#   r10 = row stride of B in bytes (nj * 8)
#   ymm14 = alpha broadcast to four doubles
#   ymm15 = beta broadcast to four doubles

gemm:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12
	movq	%rsi, %r13
	movq	%rdx, %r14
	movq	%rcx, %r15
	movq	%r8, %rbx
	leaq	(, %r13, 8), %r10

	vbroadcastsd	%xmm0, %ymm14
	vbroadcastsd	%xmm1, %ymm15

.Lrow_loop:
	# rsi is the zero-based column number.
	xorl	%esi, %esi

	# Process sixteen columns at a time using four vector accumulators.
.Lcol16_test:
	movq	%r13, %rax
	subq	%rsi, %rax
	cmpq	$16, %rax
	jl	.Lcol4_test

	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3

	movq	%rbx, %rdx			# A element for k = 0
	leaq	(%r9, %rsi, 8), %r8		# B[0][j]
	movq	%r14, %rcx			# k count

.Lcol16_k_loop:
	vbroadcastsd	(%rdx), %ymm4

	vmulpd	(%r8), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0

	vmulpd	32(%r8), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm1, %ymm1

	vmulpd	64(%r8), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2

	vmulpd	96(%r8), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm3, %ymm3

	addq	$8, %rdx
	addq	%r10, %r8
	decq	%rcx
	jnz	.Lcol16_k_loop

	leaq	(%r15, %rsi, 8), %rdi

	# C[j:j+16] = alpha * accumulator + beta * C[j:j+16].
	vmulpd	%ymm14, %ymm0, %ymm0
	vmovupd	(%rdi), %ymm5
	vmulpd	%ymm15, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdi)

	vmulpd	%ymm14, %ymm1, %ymm1
	vmovupd	32(%rdi), %ymm5
	vmulpd	%ymm15, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm1, %ymm1
	vmovupd	%ymm1, 32(%rdi)

	vmulpd	%ymm14, %ymm2, %ymm2
	vmovupd	64(%rdi), %ymm5
	vmulpd	%ymm15, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2
	vmovupd	%ymm2, 64(%rdi)

	vmulpd	%ymm14, %ymm3, %ymm3
	vmovupd	96(%rdi), %ymm5
	vmulpd	%ymm15, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm3, %ymm3
	vmovupd	%ymm3, 96(%rdi)

	addq	$16, %rsi
	jmp	.Lcol16_test

	# Process four columns at a time until fewer than four remain.
.Lcol4_test:
	movq	%r13, %rax
	subq	%rsi, %rax
	cmpq	$4, %rax
	jl	.Lscalar_test

	vxorpd	%ymm0, %ymm0, %ymm0
	movq	%rbx, %rdx
	leaq	(%r9, %rsi, 8), %r8
	movq	%r14, %rcx

.Lcol4_k_loop:
	vbroadcastsd	(%rdx), %ymm4
	vmulpd	(%r8), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0

	addq	$8, %rdx
	addq	%r10, %r8
	decq	%rcx
	jnz	.Lcol4_k_loop

	leaq	(%r15, %rsi, 8), %rdi
	vmulpd	%ymm14, %ymm0, %ymm0
	vmovupd	(%rdi), %ymm5
	vmulpd	%ymm15, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdi)

	addq	$4, %rsi
	jmp	.Lcol4_test

	# Scalar tail: zero to three columns.
.Lscalar_test:
	cmpq	%r13, %rsi
	jge	.Lrow_done

	vxorpd	%xmm0, %xmm0, %xmm0
	movq	%rbx, %rdx
	leaq	(%r9, %rsi, 8), %r8
	movq	%r14, %rcx

.Lscalar_k_loop:
	vmovsd	(%rdx), %xmm4
	vmulsd	(%r8), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0

	addq	$8, %rdx
	addq	%r10, %r8
	decq	%rcx
	jnz	.Lscalar_k_loop

	vmulsd	%xmm14, %xmm0, %xmm0
	vmovsd	(%r15, %rsi, 8), %xmm5
	vmulsd	%xmm15, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm0, %xmm0
	vmovsd	%xmm0, (%r15, %rsi, 8)

	incq	%rsi
	jmp	.Lscalar_test

.Lrow_done:
	leaq	(%rbx, %r14, 8), %rbx
	leaq	(%r15, %r13, 8), %r15
	decq	%r12
	jnz	.Lrow_loop

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	gemm, .-gemm
	.section	.note.GNU-stack,"",@progbits

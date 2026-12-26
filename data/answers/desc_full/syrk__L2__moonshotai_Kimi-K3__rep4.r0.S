/* syrk: C = alpha * A * A^T + beta * C (lower triangle of C updated)
 *
 * void syrk(long n, long m, double alpha, double beta,
 *           double *C, const double *A)
 *
 * System V AMD64 ABI:
 *   rdi  = n
 *   rsi  = m
 *   xmm0 = alpha
 *   xmm1 = beta
 *   rdx  = C   (n x n, row-major, lower triangle j <= i updated)
 *   rcx  = A   (n x m, row-major)
 *
 * Register use:
 *   rbx = i,  r12 = j
 *   r13 = &A[i][0],  r14 = &C[i][0],  r15 = &A[j][0]
 *   rax = k (element index),  r9 = loop bound derived from m
 *   ymm2..ymm5  = dot-product accumulators
 *   ymm8..ymm15 = load temporaries
 *   xmm0/xmm1   = alpha/beta, preserved for the whole function
 */
	.text
	.globl	syrk
	.type	syrk, @function
syrk:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	xorl	%ebx, %ebx		# i = 0
	movq	%rcx, %r13		# r13 -> A[0][0]
	movq	%rdx, %r14		# r14 -> C[0][0]

.Li_loop:
	xorl	%r12d, %r12d		# j = 0
	movq	%rcx, %r15		# r15 -> A[0][0]

.Lj_loop:
	/* dot = sum_k A[i][k] * A[j][k] */
	xorl	%eax, %eax		# k = 0
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3
	vxorpd	%ymm4, %ymm4, %ymm4
	vxorpd	%ymm5, %ymm5, %ymm5

	/* 16 doubles per iteration */
	leaq	-16(%rsi), %r9
	jmp	.Lk16_test
.Lk16:
	vmovupd	(%r13,%rax,8), %ymm8
	vmovupd	32(%r13,%rax,8), %ymm9
	vmovupd	64(%r13,%rax,8), %ymm10
	vmovupd	96(%r13,%rax,8), %ymm11
	vmovupd	(%r15,%rax,8), %ymm12
	vmovupd	32(%r15,%rax,8), %ymm13
	vmovupd	64(%r15,%rax,8), %ymm14
	vmovupd	96(%r15,%rax,8), %ymm15
	vmulpd	%ymm12, %ymm8, %ymm8
	vmulpd	%ymm13, %ymm9, %ymm9
	vmulpd	%ymm14, %ymm10, %ymm10
	vmulpd	%ymm15, %ymm11, %ymm11
	vaddpd	%ymm8, %ymm2, %ymm2
	vaddpd	%ymm9, %ymm3, %ymm3
	vaddpd	%ymm10, %ymm4, %ymm4
	vaddpd	%ymm11, %ymm5, %ymm5
	addq	$16, %rax
.Lk16_test:
	cmpq	%r9, %rax
	jle	.Lk16

	/* 4 doubles per iteration */
	leaq	-4(%rsi), %r9
	jmp	.Lk4_test
.Lk4:
	vmovupd	(%r13,%rax,8), %ymm8
	vmovupd	(%r15,%rax,8), %ymm9
	vmulpd	%ymm9, %ymm8, %ymm8
	vaddpd	%ymm8, %ymm2, %ymm2
	addq	$4, %rax
.Lk4_test:
	cmpq	%r9, %rax
	jle	.Lk4

	/* reduce the four ymm accumulators to one scalar in xmm2 */
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2
	vextractf128	$1, %ymm2, %xmm3
	vaddpd	%xmm3, %xmm2, %xmm2
	vunpckhpd	%xmm2, %xmm2, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2

	/* scalar tail (m % 4 elements) */
	jmp	.Lk1_test
.Lk1:
	vmovsd	(%r13,%rax,8), %xmm8
	vmulsd	(%r15,%rax,8), %xmm8, %xmm8
	vaddsd	%xmm8, %xmm2, %xmm2
	addq	$1, %rax
.Lk1_test:
	cmpq	%rsi, %rax
	jl	.Lk1

	/* C[i*n+j] = alpha*dot + beta*C[i*n+j] */
	vmulsd	%xmm0, %xmm2, %xmm2	# dot * alpha
	vmovsd	(%r14,%r12,8), %xmm8
	vmulsd	%xmm1, %xmm8, %xmm8	# C[i*n+j] * beta
	vaddsd	%xmm8, %xmm2, %xmm2
	vmovsd	%xmm2, (%r14,%r12,8)

	addq	$1, %r12		# j++
	leaq	(%r15,%rsi,8), %r15	# r15 -> A[j+1][0]
	cmpq	%rbx, %r12		# j <= i ?
	jle	.Lj_loop

	addq	$1, %rbx		# i++
	leaq	(%r13,%rsi,8), %r13	# r13 -> A[i+1][0]
	leaq	(%r14,%rdi,8), %r14	# r14 -> C[i+1][0]
	cmpq	%rdi, %rbx
	jl	.Li_loop

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	syrk, .-syrk
	.section	.note.GNU-stack,"",@progbits

/* atax: y = A^T * (A * x)
 *
 *   void atax(long m, long n, const double *A, const double *x,
 *             double *y, double *tmp)
 *
 *   A is m x n, row-major: A[i*n + j]
 *   x, y have n elements; tmp has m elements (scratch / holds A*x)
 *
 * SysV AMD64:  rdi=m  rsi=n  rdx=A  rcx=x  r8=y  r9=tmp
 *
 * Uses AVX (no FMA, no AVX-512).
 */

	.text
	.globl	atax
	.type	atax, @function
	.p2align 4
atax:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	testq	%rdi, %rdi
	jle	.Ldone
	testq	%rsi, %rsi
	jle	.Ldone

	movq	%rsi, %rbx
	andq	$-8, %rbx		/* n8 = n & ~7  */
	movq	%rsi, %r12
	andq	$-4, %r12		/* n4 = n & ~3  */
	movq	%rsi, %r13
	shlq	$3, %r13		/* row stride in bytes = 8*n */

/* ------------------------------------------------------------------ */
/* Phase 1:  tmp[i] = sum_j A[i][j] * x[j]                            */
/* ------------------------------------------------------------------ */
	movq	%rdx, %r10		/* row pointer */
	xorq	%r11, %r11		/* i = 0 */

	.p2align 4
.L1row:
	vxorpd	%xmm0, %xmm0, %xmm0	/* acc0 (zeroes full ymm0) */
	vxorpd	%xmm1, %xmm1, %xmm1	/* acc1 */
	xorq	%rax, %rax		/* j = 0 */

	cmpq	%rbx, %rax
	jge	.L1t4

	.p2align 4
.L1l8:
	vmovupd	(%r10,%rax,8), %ymm2
	vmovupd	32(%r10,%rax,8), %ymm3
	vmulpd	(%rcx,%rax,8), %ymm2, %ymm2
	vmulpd	32(%rcx,%rax,8), %ymm3, %ymm3
	vaddpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm1, %ymm1
	addq	$8, %rax
	cmpq	%rbx, %rax
	jl	.L1l8

.L1t4:
	vaddpd	%ymm1, %ymm0, %ymm0
	cmpq	%r12, %rax
	jge	.L1hsum
	vmovupd	(%r10,%rax,8), %ymm2
	vmulpd	(%rcx,%rax,8), %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	addq	$4, %rax

.L1hsum:
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	.p2align 4
.L1t1:
	cmpq	%rsi, %rax
	jge	.L1store
	vmovsd	(%r10,%rax,8), %xmm2
	vmulsd	(%rcx,%rax,8), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	incq	%rax
	jmp	.L1t1

.L1store:
	vmovsd	%xmm0, (%r9,%r11,8)
	addq	%r13, %r10
	incq	%r11
	cmpq	%rdi, %r11
	jl	.L1row

/* ------------------------------------------------------------------ */
/* Phase 2a: y[:] = 0                                                 */
/* ------------------------------------------------------------------ */
	vxorpd	%xmm0, %xmm0, %xmm0
	xorq	%rax, %rax
	cmpq	%r12, %rax
	jge	.Lz1

	.p2align 4
.Lz4:
	vmovupd	%ymm0, (%r8,%rax,8)
	addq	$4, %rax
	cmpq	%r12, %rax
	jl	.Lz4

	.p2align 4
.Lz1:
	cmpq	%rsi, %rax
	jge	.L2init
	vmovsd	%xmm0, (%r8,%rax,8)
	incq	%rax
	jmp	.Lz1

/* ------------------------------------------------------------------ */
/* Phase 2b: y[j] += sum_i tmp[i] * A[i][j]   (4 rows at a time)       */
/* ------------------------------------------------------------------ */
.L2init:
	movq	%rdx, %r10		/* row pointer   */
	movq	%rdi, %r11		/* rows left     */

	.p2align 4
.L2b4:
	cmpq	$4, %r11
	jl	.L2b1

	leaq	(%r10,%r13,1), %r14	/* row i+1 */
	leaq	(%r14,%r13,1), %r15	/* row i+2 */
	leaq	(%r15,%r13,1), %rbp	/* row i+3 */

	vbroadcastsd (%r9), %ymm0
	vbroadcastsd 8(%r9), %ymm1
	vbroadcastsd 16(%r9), %ymm2
	vbroadcastsd 24(%r9), %ymm3

	xorq	%rax, %rax
	cmpq	%r12, %rax
	jge	.L2b4t

	.p2align 4
.L2b4l:
	vmovupd	(%r10,%rax,8), %ymm4
	vmulpd	%ymm0, %ymm4, %ymm4
	vmovupd	(%r14,%rax,8), %ymm5
	vmulpd	%ymm1, %ymm5, %ymm5
	vmovupd	(%r15,%rax,8), %ymm6
	vmulpd	%ymm2, %ymm6, %ymm6
	vmovupd	(%rbp,%rax,8), %ymm7
	vmulpd	%ymm3, %ymm7, %ymm7
	vaddpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm7, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm4, %ymm4
	vaddpd	(%r8,%rax,8), %ymm4, %ymm4
	vmovupd	%ymm4, (%r8,%rax,8)
	addq	$4, %rax
	cmpq	%r12, %rax
	jl	.L2b4l

	.p2align 4
.L2b4t:
	cmpq	%rsi, %rax
	jge	.L2b4n
	vmovsd	(%r10,%rax,8), %xmm4
	vmulsd	%xmm0, %xmm4, %xmm4
	vmovsd	(%r14,%rax,8), %xmm5
	vmulsd	%xmm1, %xmm5, %xmm5
	vmovsd	(%r15,%rax,8), %xmm6
	vmulsd	%xmm2, %xmm6, %xmm6
	vmovsd	(%rbp,%rax,8), %xmm7
	vmulsd	%xmm3, %xmm7, %xmm7
	vaddsd	%xmm5, %xmm4, %xmm4
	vaddsd	%xmm7, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm4, %xmm4
	vaddsd	(%r8,%rax,8), %xmm4, %xmm4
	vmovsd	%xmm4, (%r8,%rax,8)
	incq	%rax
	jmp	.L2b4t

.L2b4n:
	leaq	(%rbp,%r13,1), %r10	/* advance 4 rows */
	addq	$32, %r9		/* advance tmp by 4 */
	subq	$4, %r11
	jmp	.L2b4

/* remaining rows, one at a time */
	.p2align 4
.L2b1:
	testq	%r11, %r11
	jle	.Ldone

	.p2align 4
.L2b1row:
	vbroadcastsd (%r9), %ymm0
	xorq	%rax, %rax
	cmpq	%r12, %rax
	jge	.L2b1t

	.p2align 4
.L2b1l:
	vmovupd	(%r10,%rax,8), %ymm4
	vmovupd	32(%r10,%rax,8), %ymm5
	vmulpd	%ymm0, %ymm4, %ymm4
	vmulpd	%ymm0, %ymm5, %ymm5
	vaddpd	(%r8,%rax,8), %ymm4, %ymm4
	vmovupd	%ymm4, (%r8,%rax,8)
	addq	$4, %rax
	cmpq	%r12, %rax
	jl	.L2b1l

	.p2align 4
.L2b1t:
	cmpq	%rsi, %rax
	jge	.L2b1n
	vmovsd	(%r10,%rax,8), %xmm4
	vmulsd	%xmm0, %xmm4, %xmm4
	vaddsd	(%r8,%rax,8), %xmm4, %xmm4
	vmovsd	%xmm4, (%r8,%rax,8)
	incq	%rax
	jmp	.L2b1t

.L2b1n:
	addq	%r13, %r10
	addq	$8, %r9
	decq	%r11
	jg	.L2b1row

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	atax, .-atax

	.section	.note.GNU-stack,"",@progbits

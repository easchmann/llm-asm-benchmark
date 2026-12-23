/*
 * mm2  --  D = alpha * A * B * C + beta * D
 *
 * Arguments (System V AMD64 ABI):
 *   rdi = ni, rsi = nj, rdx = nk, rcx = nl
 *   xmm0 = alpha, xmm1 = beta
 *   r8  = tmp  (ni x nj, scratch)
 *   r9  = A    (ni x nk)
 *   8(%rsp)  = B (nk x nj)   -> 80(%rsp) after the prologue
 *   16(%rsp) = C (nj x nl)   -> 88(%rsp)
 *   24(%rsp) = D (ni x nl)   -> 96(%rsp)
 *
 * All matrices are row-major, none of them overlap, all sizes >= 1.
 *
 * Plan
 * ----
 * phase 1:  tmp = alpha * A * B
 *           for every row i
 *              zero tmp row i
 *              for k = 0 .. nk-1
 *                 a = alpha * A[i][k]
 *                 for j = 0 .. nj-1:  tmp[i][j] += a * B[k][j]      (axpy)
 *           The inner loop runs over the contiguous index j and is
 *           vectorized, 4 doubles (256 bit) per iteration.
 *
 * phase 2:  D = beta * D + tmp * C
 *           for every row i
 *              for l = 0 .. nl-1
 *                 acc = beta * D[i][l]
 *                 for j = 0 .. nj-1:  acc += tmp[i][j] * C[j][l]
 *                 D[i][l] = acc
 *           The contiguous index l is the vectorized one: a 4-double
 *           accumulator is kept in a ymm register while j is traversed,
 *           one 32-byte chunk of C is loaded per j and one tmp element is
 *           broadcast per j.
 *
 * Elements that do not fill a 4-double vector (nj % 4 in phase 1,
 * nl % 4 columns in phase 2) are handled with scalar SSE2 code.
 *
 * Register allocation
 * -------------------
 *   rbx = nj, rbp = nl                       (constant, callee saved)
 *   r12 = B, r13 = C, r14 = D, r15 = tmp     (callee saved)
 *   rdi = ni, rdx = nk, r9 = A cursor        (phase 1)
 *   xmm7 = alpha, xmm6 = beta (beta also broadcast in ymm6)
 */

	.text
	.globl	mm2
	.type	mm2, @function
mm2:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$24, %rsp

	movq	80(%rsp), %r12		/* B */
	movq	88(%rsp), %r13		/* C */
	movq	96(%rsp), %r14		/* D */

	movq	%rsi, %rbx		/* nj */
	movq	%rcx, %rbp		/* nl */
	movq	%r8,  %r15		/* tmp */
	movsd	%xmm0, %xmm7		/* alpha */
	movsd	%xmm1, %xmm6		/* beta */

/* ------------------------------------------------------------------ *
 * phase 1:  tmp = alpha * A * B
 * ------------------------------------------------------------------ */
	movq	%rdi, %r10		/* i counter = ni */
	movq	%r15, %r8		/* current tmp row */
	movq	%rbx, %rax
	andq	$-4, %rax		/* rax = nj & ~3 */

.Li1:
	/* zero the current tmp row (nj doubles) ------------------------- */
	movq	%r8, %rsi
	movq	%rbx, %rcx
	vpxor	%ymm0, %ymm0, %ymm0
.Lz1:
	cmpq	$4, %rcx
	jl	.Lz1t
	vmovupd	%ymm0, (%rsi)
	addq	$32, %rsi
	subq	$4, %rcx
	jmp	.Lz1
.Lz1t:
	testq	%rcx, %rcx
	jz	.Lz1d
	movsd	%xmm0, (%rsi)
	addq	$8, %rsi
	decq	%rcx
	jmp	.Lz1t
.Lz1d:

	movq	%rdx, %r11		/* k counter = nk */
	movq	%r12, %rsi		/* current B row */
.Lk1:
	testq	%r11, %r11
	jz	.Lk1d

	movsd	(%r9), %xmm5		/* A[i][k] */
	mulsd	%xmm7, %xmm5		/* a = alpha * A[i][k] */
	vbroadcastsd %xmm5, %ymm5	/* ymm5 = a,a,a,a */

	xorq	%rcx, %rcx		/* j = 0 */
	testq	%rax, %rax
	jz	.Lj1s
.Lj1v:
	vmovupd	(%rsi,%rcx,8), %ymm3	/* B[k][j..j+4) */
	vmulpd	%ymm5, %ymm3, %ymm3
	vaddpd	(%r8,%rcx,8), %ymm3, %ymm4
	vmovupd	%ymm4, (%r8,%rcx,8)
	addq	$4, %rcx
	cmpq	%rax, %rcx
	jl	.Lj1v
.Lj1s:
	cmpq	%rbx, %rcx
	jge	.Lj1d
.Lj1t:
	movsd	(%rsi,%rcx,8), %xmm3
	mulsd	%xmm5, %xmm3
	addsd	(%r8,%rcx,8), %xmm3
	movsd	%xmm3, (%r8,%rcx,8)
	addq	$1, %rcx
	jmp	.Lj1t
.Lj1d:
	addq	$8, %r9			/* next A element */
	leaq	(%rsi,%rbx,8), %rsi	/* next B row */
	decq	%r11
	jmp	.Lk1

.Lk1d:
	leaq	(%r8,%rbx,8), %r8	/* next tmp row */
	decq	%r10
	jnz	.Li1

/* ------------------------------------------------------------------ *
 * phase 2:  D = beta * D + tmp * C
 * ------------------------------------------------------------------ */
	vbroadcastsd %xmm6, %ymm6	/* ymm6 = beta in every lane */
	movq	%rdi, %r10		/* i counter = ni */
	movq	%r15, %rsi		/* current tmp row */
	movq	%r14, %r8		/* current D row */
	movq	%rbp, %rax
	andq	$-4, %rax		/* rax = nl & ~3 */

.Li2:
	xorq	%rcx, %rcx		/* l = 0 */
	cmpq	%rax, %rcx
	jge	.Lc2

.Lv2:
	leaq	(%r8,%rcx,8),  %r11	/* &D[i][l] */
	leaq	(%r13,%rcx,8), %r12	/* &C[0][l] */
	vmovupd	(%r11), %ymm0
	vmulpd	%ymm6, %ymm0, %ymm0	/* acc = beta * D[i][l..l+4) */

	movq	%rbx, %rdx		/* j counter = nj */
	movq	%rsi, %r9		/* &tmp[i][j] */
.Lj2:
	testq	%rdx, %rdx
	jz	.Lj2d
	vbroadcastsd (%r9), %ymm1
	vmovupd	(%r12), %ymm2		/* C[j][l..l+4) */
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	%ymm0, %ymm2, %ymm0
	addq	$8, %r9
	leaq	(%r12,%rbp,8), %r12	/* next C row */
	decq	%rdx
	jmp	.Lj2
.Lj2d:
	vmovupd	%ymm0, (%r11)
	addq	$4, %rcx
	cmpq	%rax, %rcx
	jl	.Lv2

.Lc2:
	/* remaining columns (nl & 3 of them), one scalar column at a time */
	cmpq	%rbp, %rcx
	jge	.Li2d
	leaq	(%r8,%rcx,8),  %r11
	leaq	(%r13,%rcx,8), %r12
	movsd	(%r11), %xmm0
	mulsd	%xmm6, %xmm0
	movq	%rbx, %rdx
	movq	%rsi, %r9
.Lj3:
	testq	%rdx, %rdx
	jz	.Lj3d
	movsd	(%r9), %xmm1
	mulsd	(%r12), %xmm1
	addsd	%xmm1, %xmm0
	addq	$8, %r9
	leaq	(%r12,%rbp,8), %r12
	decq	%rdx
	jmp	.Lj3
.Lj3d:
	movsd	%xmm0, (%r11)
	addq	$1, %rcx
	jmp	.Lc2

.Li2d:
	leaq	(%rsi,%rbx,8), %rsi	/* next tmp row */
	leaq	(%r8,%rbp,8),  %r8	/* next D row */
	decq	%r10
	jnz	.Li2

	vzeroupper
	addq	$24, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	mm2, .-mm2
	.section	.note.GNU-stack,"",@progbits

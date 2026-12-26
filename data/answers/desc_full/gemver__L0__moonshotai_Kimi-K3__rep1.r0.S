/*
 * gemver - PolyBench gemver kernel
 *
 * void gemver(long n, double alpha, double beta, double *A,
 *             const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x, const double *y, const double *z)
 *
 * System V AMD64 argument mapping:
 *   rdi = n,      xmm0 = alpha, xmm1 = beta
 *   rsi = A,      rdx = u1,     rcx = v1,  r8 = u2,  r9 = v2
 *   stack (on entry): 8(%rsp)=w, 16(%rsp)=x, 24(%rsp)=y, 32(%rsp)=z
 *
 * Strategy:
 *   - Loops 1 and 2 are fused over the row index: after computing the
 *     updated row i of A, immediately accumulate
 *         x[:] += (beta*y[i]) * A[i][:]
 *     which is exactly loop 2's contribution of row i (x += beta*A^T*y),
 *     written in row-major order so all accesses are sequential.
 *     The 4-wide vector body is followed by a scalar remainder.
 *   - Loop 3 (x += z) is a simple vector pass.
 *   - Loop 4 computes w[i] += alpha * dot(A[i][:], x) with a 4-wide
 *     accumulator, one horizontal reduction per row, scalar remainder.
 *   - Only SSE2/AVX/AVX2 encodings are used (no FMA, no AVX-512).
 */
	.text
	.globl	gemver
	.type	gemver, @function
gemver:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	/* After 6 pushes the stack arguments are at:
	 *   56(%rsp) = w, 64(%rsp) = x, 72(%rsp) = y, 80(%rsp) = z */

	movq	%rdi, %rbx		/* rbx = n                       */
	movq	%rsi, %r12		/* r12 = A                       */
	movq	%rdx, %r13		/* r13 = u1                      */
	movq	%rcx, %r14		/* r14 = v1                      */
	movq	%r8,  %r15		/* r15 = u2                      */
	movq	%r9,  %rbp		/* rbp = v2                      */
	movq	72(%rsp), %rdi		/* rdi = y                       */
	movq	64(%rsp), %rsi		/* rsi = x                       */
	leaq	(,%rbx,8), %rcx		/* rcx = n*8 = row stride bytes  */
	/* xmm0 = alpha and xmm1 = beta stay live for the whole body */

	/* --------------------------------------------------------------
	 * Loops 1+2 (fused):  for each row i:
	 *   A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
	 *   x[j]    += beta*y[i] * A[i][j]        (updated A)
	 * -------------------------------------------------------------- */
	xorq	%r10d, %r10d		/* r10 = i (row index)           */
	movq	%r12, %rax		/* rax = &A[i*n]                 */
.Lp12_row:
	cmpq	%rbx, %r10
	jge	.Lp12_done

	vbroadcastsd (%r13,%r10,8), %ymm13	/* all lanes = u1[i]       */
	vbroadcastsd (%r15,%r10,8), %ymm12	/* all lanes = u2[i]       */
	vmovsd	(%rdi,%r10,8), %xmm11
	vmulsd	%xmm1, %xmm11, %xmm11		/* beta * y[i]             */
	vbroadcastsd %xmm11, %ymm11		/* all lanes = beta*y[i]   */

	xorq	%r11d, %r11d			/* r11 = j (column)        */
	movq	%rbx, %rdx
	subq	$3, %rdx			/* vector bound: j < n-3   */
.Lp12_vec:
	cmpq	%rdx, %r11
	jge	.Lp12_tail
	vmovupd	(%rax,%r11,8), %ymm8		/* A[i][j..j+3]            */
	vmovupd	(%r14,%r11,8), %ymm9
	vmulpd	%ymm13, %ymm9, %ymm9		/* u1[i]*v1[j..]           */
	vmovupd	(%rbp,%r11,8), %ymm10
	vmulpd	%ymm12, %ymm10, %ymm10		/* u2[i]*v2[j..]           */
	vaddpd	%ymm10, %ymm9, %ymm9
	vaddpd	%ymm9, %ymm8, %ymm8		/* updated A values        */
	vmovupd	%ymm8, (%rax,%r11,8)		/* store A[i][j..j+3]      */
	vmulpd	%ymm11, %ymm8, %ymm10		/* beta*y[i]*A[i][j..]     */
	vmovupd	(%rsi,%r11,8), %ymm9
	vaddpd	%ymm10, %ymm9, %ymm9
	vmovupd	%ymm9, (%rsi,%r11,8)		/* store x[j..j+3]         */
	addq	$4, %r11
	jmp	.Lp12_vec
.Lp12_tail:
	cmpq	%rbx, %r11
	jge	.Lp12_next
	vmovsd	(%rax,%r11,8), %xmm8
	vmovsd	(%r14,%r11,8), %xmm9
	vmulsd	%xmm13, %xmm9, %xmm9		/* u1[i]*v1[j]             */
	vmovsd	(%rbp,%r11,8), %xmm10
	vmulsd	%xmm12, %xmm10, %xmm10		/* u2[i]*v2[j]             */
	vaddsd	%xmm10, %xmm9, %xmm9
	vaddsd	%xmm9, %xmm8, %xmm8
	vmovsd	%xmm8, (%rax,%r11,8)		/* store A[i][j]           */
	vmulsd	%xmm11, %xmm8, %xmm10		/* beta*y[i]*A[i][j]       */
	vmovsd	(%rsi,%r11,8), %xmm9
	vaddsd	%xmm10, %xmm9, %xmm9
	vmovsd	%xmm9, (%rsi,%r11,8)		/* store x[j]              */
	incq	%r11
	jmp	.Lp12_tail
.Lp12_next:
	addq	%rcx, %rax			/* next row of A           */
	incq	%r10
	jmp	.Lp12_row
.Lp12_done:

	/* --------------------------------------------------------------
	 * Loop 3:  x[i] += z[i]
	 * -------------------------------------------------------------- */
	movq	80(%rsp), %rdx			/* rdx = z                 */
	xorq	%r11d, %r11d
	movq	%rbx, %r8
	subq	$3, %r8
.Lp3_vec:
	cmpq	%r8, %r11
	jge	.Lp3_tail
	vmovupd	(%rsi,%r11,8), %ymm8
	vaddpd	(%rdx,%r11,8), %ymm8, %ymm8
	vmovupd	%ymm8, (%rsi,%r11,8)
	addq	$4, %r11
	jmp	.Lp3_vec
.Lp3_tail:
	cmpq	%rbx, %r11
	jge	.Lp3_done
	vmovsd	(%rsi,%r11,8), %xmm8
	vaddsd	(%rdx,%r11,8), %xmm8, %xmm8
	vmovsd	%xmm8, (%rsi,%r11,8)
	incq	%r11
	jmp	.Lp3_tail
.Lp3_done:

	/* --------------------------------------------------------------
	 * Loop 4:  w[i] += alpha * sum_j A[i][j] * x[j]
	 * -------------------------------------------------------------- */
	movq	56(%rsp), %rdx			/* rdx = w                 */
	xorq	%r10d, %r10d			/* r10 = i                 */
	movq	%r12, %rax			/* rax = &A[i*n]           */
.Lp4_row:
	cmpq	%rbx, %r10
	jge	.Lp4_done

	vxorpd	%ymm8, %ymm8, %ymm8		/* 4-lane accumulator = 0  */
	xorq	%r11d, %r11d			/* j                       */
	movq	%rbx, %r8
	subq	$3, %r8
.Lp4_vec:
	cmpq	%r8, %r11
	jge	.Lp4_hsum
	vmovupd	(%rax,%r11,8), %ymm9
	vmulpd	(%rsi,%r11,8), %ymm9, %ymm9	/* A[i][j..] * x[j..]      */
	vaddpd	%ymm9, %ymm8, %ymm8
	addq	$4, %r11
	jmp	.Lp4_vec
.Lp4_hsum:
	/* horizontal sum of ymm8 into low lane of xmm8 */
	vextractf128 $1, %ymm8, %xmm9
	vaddpd	%xmm9, %xmm8, %xmm8
	vpermilpd $1, %xmm8, %xmm9
	vaddsd	%xmm9, %xmm8, %xmm8
.Lp4_tail:
	cmpq	%rbx, %r11
	jge	.Lp4_store
	vmovsd	(%rax,%r11,8), %xmm9
	vmulsd	(%rsi,%r11,8), %xmm9, %xmm9
	vaddsd	%xmm9, %xmm8, %xmm8
	incq	%r11
	jmp	.Lp4_tail
.Lp4_store:
	vmulsd	%xmm0, %xmm8, %xmm8		/* alpha * dot             */
	vaddsd	(%rdx,%r10,8), %xmm8, %xmm8	/* + w[i]                  */
	vmovsd	%xmm8, (%rdx,%r10,8)
	addq	%rcx, %rax			/* next row of A           */
	incq	%r10
	jmp	.Lp4_row
.Lp4_done:

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	gemver, .-gemver

	.section	.note.GNU-stack,"",@progbits

/*
 * mm2:
 *   void mm2(long ni, long nj, long nk, long nl,
 *            double alpha, double beta,
 *            double *tmp, const double *A, const double *B,
 *            const double *C, double *D)
 *
 * Computes:
 *   tmp = alpha * (A * B)
 *   D   = beta * D + tmp * C
 *
 * All matrices are row-major.
 *
 * System V AMD64 arguments:
 *   %rdi  = ni
 *   %rsi  = nj
 *   %rdx  = nk
 *   %rcx  = nl
 *   %xmm0 = alpha
 *   %xmm1 = beta
 *   %r8   = tmp
 *   %r9   = A
 *   stack at entry:
 *      8(%rsp) = B
 *     16(%rsp) = C
 *     24(%rsp) = D
 *
 * Uses AVX/AVX2, but no FMA and no AVX-512.
 */

	.text
	.globl	mm2
	.type	mm2, @function

mm2:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%rcx			/* save nl; B=56(%rsp), C=64(%rsp), D=72(%rsp) */

	movq	56(%rsp), %r10		/* B base */

	/*
	 * Preserve scalar alpha/beta outside xmm0/xmm1: xmm0 is also
	 * used as the low half of the vector accumulator ymm0.
	 */
	vmovapd	%xmm0, %xmm10		/* scalar alpha */
	vmovapd	%xmm1, %xmm11		/* scalar beta */
	vbroadcastsd %xmm10, %ymm8	/* alpha in all four lanes */
	vbroadcastsd %xmm11, %ymm9	/* beta  in all four lanes */

	movq	%rdx, %rbx
	shlq	$3, %rbx		/* rbx = nk * 8: A row stride */
	movq	%rsi, %r11
	shlq	$3, %r11		/* r11 = nj * 8: B/tmp row stride */

	movq	%r8, %r15		/* running tmp row pointer */
	xorl	%r12d, %r12d		/* i = 0 */

/* -------------------------------------------------------------------------
 * Pass 1: tmp[i][j] = alpha * sum_k(A[i][k] * B[k][j])
 *
 *   %r9  = running A row pointer
 *   %r10 = B base
 *   %r11 = nj * 8
 *   %rbx = nk * 8
 *   %r12 = i
 *   %r13 = k
 *   %r14 = j * 8 byte offset
 *   %r15 = running tmp row pointer
 *   %rax = walking C/C-row style pointer into B
 * ------------------------------------------------------------------------- */
.p1_i:
	xorl	%r14d, %r14d		/* byte offset j*8 = 0 */
	movq	%rsi, %rcx
	shrq	$2, %rcx		/* number of 4-column blocks */
	testq	%rcx, %rcx
	jz	.p1_tail

.p1_block:
	vxorpd	%ymm0, %ymm0, %ymm0
	movq	%r10, %rax		/* B row 0 */
	xorl	%r13d, %r13d		/* k = 0 */

.p1_k:
	vbroadcastsd (%r9,%r13,8), %ymm4	/* A[i][k] */
	vmulpd	(%rax,%r14), %ymm4, %ymm5	/* A[i][k] * B[k][j:j+4] */
	vaddpd	%ymm5, %ymm0, %ymm0
	addq	%r11, %rax		/* next row of B */
	incq	%r13
	cmpq	%r13, %rdx		/* nk >= 1, and k reaches nk */
	jne	.p1_k

	vmulpd	%ymm0, %ymm8, %ymm0	/* multiply by alpha */
	vmovupd	%ymm0, (%r15,%r14)	/* tmp[i][j:j+4] */
	addq	$32, %r14
	decq	%rcx
	jne	.p1_block

.p1_tail:
	movq	%rsi, %rcx
	andq	$3, %rcx		/* nj % 4 */
	testq	%rcx, %rcx
	jz	.p1_next

.p1_tail_loop:
	vxorpd	%xmm6, %xmm6, %xmm6
	movq	%r10, %rax
	xorl	%r13d, %r13d

.p1_tail_k:
	vmovsd	(%r9,%r13,8), %xmm4	/* A[i][k] */
	vmulsd	(%rax,%r14), %xmm4, %xmm5	/* A[i][k] * B[k][j] */
	vaddsd	%xmm5, %xmm6, %xmm6
	addq	%r11, %rax
	incq	%r13
	cmpq	%r13, %rdx
	jne	.p1_tail_k

	vmulsd	%xmm10, %xmm6, %xmm6	/* multiply by scalar alpha */
	vmovsd	%xmm6, (%r15,%r14)	/* tmp[i][j] */
	addq	$8, %r14
	decq	%rcx
	jne	.p1_tail_loop

.p1_next:
	addq	%rbx, %r9		/* next row of A */
	addq	%r11, %r15		/* next row of tmp */
	incq	%r12
	cmpq	%r12, %rdi
	jne	.p1_i

/* -------------------------------------------------------------------------
 * Pass 2: D[i][j] = beta * D[i][j] + sum_k(tmp[i][k] * C[k][j])
 *
 * Repurposed after pass 1:
 *   %rbx = nj * 8: tmp row stride
 *   %r11 = C base
 *   %r10 = nl * 8: C/D row stride
 *   %r9  = running D row pointer
 *   %r15 = running tmp row pointer
 *   %rcx = nl
 *   %rsi = nj, the contraction bound
 *   %rdx = block/tail counter
 * ------------------------------------------------------------------------- */
	movq	%r11, %rbx		/* rbx = nj * 8 */
	movq	64(%rsp), %r11		/* C base */
	movq	72(%rsp), %r9		/* D base */
	movq	(%rsp), %rcx		/* restore nl */
	movq	%r8, %r15		/* running tmp row pointer */
	movq	%rcx, %r10
	shlq	$3, %r10		/* r10 = nl * 8 */
	xorl	%r12d, %r12d		/* i = 0 */

.p2_i:
	xorl	%r14d, %r14d		/* byte offset j*8 = 0 */
	movq	%rcx, %rdx
	shrq	$2, %rdx		/* number of 4-column blocks */
	testq	%rdx, %rdx
	jz	.p2_tail

.p2_block:
	vmovupd	(%r9,%r14), %ymm0	/* initial D[i][j:j+4] */
	vmulpd	%ymm0, %ymm9, %ymm0	/* beta * D */
	movq	%r11, %rax		/* C row 0 */
	xorl	%r13d, %r13d		/* k = 0 */

.p2_k:
	vbroadcastsd (%r15,%r13,8), %ymm4	/* tmp[i][k] */
	vmulpd	(%rax,%r14), %ymm4, %ymm5	/* tmp[i][k] * C[k][j:j+4] */
	vaddpd	%ymm5, %ymm0, %ymm0
	addq	%r10, %rax		/* next row of C */
	incq	%r13
	cmpq	%r13, %rsi		/* nj */
	jne	.p2_k

	vmovupd	%ymm0, (%r9,%r14)	/* D[i][j:j+4] */
	addq	$32, %r14
	decq	%rdx
	jne	.p2_block

.p2_tail:
	movq	%rcx, %rdx
	andq	$3, %rdx		/* nl % 4 */
	testq	%rdx, %rdx
	jz	.p2_next

.p2_tail_loop:
	vmovsd	(%r9,%r14), %xmm6	/* initial D[i][j] */
	vmulsd	%xmm11, %xmm6, %xmm6	/* scalar beta * D */
	movq	%r11, %rax
	xorl	%r13d, %r13d

.p2_tail_k:
	vmovsd	(%r15,%r13,8), %xmm4	/* tmp[i][k] */
	vmulsd	(%rax,%r14), %xmm4, %xmm5	/* tmp[i][k] * C[k][j] */
	vaddsd	%xmm5, %xmm6, %xmm6
	addq	%r10, %rax
	incq	%r13
	cmpq	%r13, %rsi
	jne	.p2_tail_k

	vmovsd	%xmm6, (%r9,%r14)	/* D[i][j] */
	addq	$8, %r14
	decq	%rdx
	jne	.p2_tail_loop

.p2_next:
	addq	%rbx, %r15		/* next row of tmp */
	addq	%r10, %r9		/* next row of D */
	incq	%r12
	cmpq	%r12, %rdi
	jne	.p2_i

	vzeroupper

	popq	%rcx			/* discard saved nl slot */
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	mm2, .-mm2

	.section	.note.GNU-stack,"",@progbits

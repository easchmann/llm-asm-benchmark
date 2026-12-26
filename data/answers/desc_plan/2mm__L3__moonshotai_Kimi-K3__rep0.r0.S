/*
 * mm2: void mm2(long ni, long nj, long nk, long nl,
 *               double alpha, double beta,
 *               double *tmp, const double *A, const double *B,
 *               const double *C, double *D)
 *
 *   tmp = alpha * (A * B)        (A: ni x nk, B: nk x nj, tmp: ni x nj)
 *   D   = beta * D + tmp * C     (C: nj x nl, D: ni x nl)
 *
 * All matrices row-major.  Vectorized with AVX (4 doubles per vector)
 * along the column axis; scalar VEX-encoded tails handle remainders.
 * No calls, no FMA, no AVX-512.
 *
 * System V AMD64 argument mapping:
 *   %rdi = ni, %rsi = nj, %rdx = nk, %rcx = nl,
 *   %xmm0 = alpha, %xmm1 = beta,
 *   %r8 = tmp, %r9 = A,
 *   stack (at entry): 8(%rsp) = B, 16(%rsp) = C, 24(%rsp) = D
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
	pushq	%rcx			/* save nl; now: B=56(%rsp), C=64(%rsp), D=72(%rsp) */

	movq	56(%rsp), %r10		/* B base */

	vbroadcastsd %xmm0, %ymm8	/* ymm8 = alpha x4 */
	vbroadcastsd %xmm1, %ymm9	/* ymm9 = beta  x4 */

	movq	%rdx, %rbx
	shlq	$3, %rbx		/* rbx = nk*8 (A row stride, pass 1) */
	movq	%rsi, %r11
	shlq	$3, %r11		/* r11 = nj*8 (B/tmp row stride, pass 1) */

	movq	%r8, %r15		/* r15 = running tmp row pointer */
	xorl	%r12d, %r12d		/* i = 0 */

/* ------------------------------------------------------------------
 * Pass 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
 *   %r9  = running A row pointer (advances by nk*8)
 *   %r10 = B base,  %rax = walking B row pointer (advances by nj*8)
 *   %r13 = k,  %r14 = j*8 byte offset,  %rcx = block/tail counter
 * ------------------------------------------------------------------ */
.p1_i:
	xorl	%r14d, %r14d		/* j byte offset = 0 */
	movq	%rsi, %rcx
	shrq	$2, %rcx		/* vector blocks = nj/4 */
	testq	%rcx, %rcx
	jz	.p1_tail

.p1_block:
	vxorpd	%ymm0, %ymm0, %ymm0	/* accumulator */
	movq	%r10, %rax		/* walking B pointer */
	xorl	%r13d, %r13d		/* k = 0 */
.p1_k:
	vbroadcastsd (%r9,%r13,8), %ymm4	/* A[i][k] */
	vmulpd	(%rax,%r14), %ymm4, %ymm5	/* A[i][k] * B[k][j..j+3] */
	vaddpd	%ymm5, %ymm0, %ymm0
	addq	%r11, %rax		/* next B row */
	incq	%r13
	cmpq	%r13, %rdx		/* k vs nk */
	jne	.p1_k
	vmulpd	%ymm0, %ymm8, %ymm0	/* scale by alpha */
	vmovupd	%ymm0, (%r15,%r14)	/* tmp[i][j..j+3] */
	addq	$32, %r14
	decq	%rcx
	jne	.p1_block

.p1_tail:
	movq	%rsi, %rcx
	andq	$3, %rcx		/* remainder = nj & 3 */
	testq	%rcx, %rcx
	jz	.p1_next

.p1_tail_loop:
	vxorpd	%xmm6, %xmm6, %xmm6
	movq	%r10, %rax
	xorl	%r13d, %r13d
.p1_tk:
	vmovsd	(%r9,%r13,8), %xmm4	/* A[i][k] */
	vmulsd	(%rax,%r14), %xmm4, %xmm5	/* A[i][k] * B[k][j] */
	vaddsd	%xmm5, %xmm6, %xmm6
	addq	%r11, %rax
	incq	%r13
	cmpq	%r13, %rdx
	jne	.p1_tk
	vmulsd	%xmm0, %xmm6, %xmm6	/* scale by alpha */
	vmovsd	%xmm6, (%r15,%r14)	/* tmp[i][j] */
	addq	$8, %r14
	decq	%rcx
	jne	.p1_tail_loop

.p1_next:
	addq	%rbx, %r9		/* A pointer  += nk*8 */
	addq	%r11, %r15		/* tmp pointer += nj*8 */
	incq	%r12
	cmpq	%r12, %rdi		/* i vs ni */
	jne	.p1_i

/* ------------------------------------------------------------------
 * Pass 2: D[i][j] = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]
 *   repurposed registers (%rdx = nk, %r9, %r10, %rbx free now):
 *   %rbx = nj*8 (tmp row stride),  %r11 = C base,
 *   %r10 = nl*8 (C/D row stride),  %r9 = running D row pointer,
 *   %r15 = running tmp row pointer, %rcx = nl,  %rsi = nj (inner bound),
 *   %rdx = block/tail counter,  %rax = walking C row pointer.
 * ------------------------------------------------------------------ */
	movq	%r11, %rbx		/* rbx = nj*8 */
	movq	64(%rsp), %r11		/* C base */
	movq	72(%rsp), %r9		/* D base */
	movq	(%rsp), %rcx		/* restore nl */
	movq	%r8, %r15		/* tmp row pointer again */
	movq	%rcx, %r10
	shlq	$3, %r10		/* r10 = nl*8 */
	xorl	%r12d, %r12d		/* i = 0 */

.p2_i:
	xorl	%r14d, %r14d		/* j byte offset = 0 */
	movq	%rcx, %rdx
	shrq	$2, %rdx		/* vector blocks = nl/4 */
	testq	%rdx, %rdx
	jz	.p2_tail

.p2_block:
	vmovupd	(%r9,%r14), %ymm0	/* load D[i][j..j+3] */
	vmulpd	%ymm0, %ymm9, %ymm0	/* beta * D */
	movq	%r11, %rax		/* walking C pointer */
	xorl	%r13d, %r13d		/* k = 0 */
.p2_k:
	vbroadcastsd (%r15,%r13,8), %ymm4	/* tmp[i][k] */
	vmulpd	(%rax,%r14), %ymm4, %ymm5	/* tmp[i][k] * C[k][j..j+3] */
	vaddpd	%ymm5, %ymm0, %ymm0
	addq	%r10, %rax		/* next C row */
	incq	%r13
	cmpq	%r13, %rsi		/* k vs nj */
	jne	.p2_k
	vmovupd	%ymm0, (%r9,%r14)	/* store D[i][j..j+3] */
	addq	$32, %r14
	decq	%rdx
	jne	.p2_block

.p2_tail:
	movq	%rcx, %rdx
	andq	$3, %rdx		/* remainder = nl & 3 */
	testq	%rdx, %rdx
	jz	.p2_next

.p2_tail_loop:
	vmovsd	(%r9,%r14), %xmm6	/* load D[i][j] */
	vmulsd	%xmm1, %xmm6, %xmm6	/* beta * D */
	movq	%r11, %rax
	xorl	%r13d, %r13d
.p2_tk:
	vmovsd	(%r15,%r13,8), %xmm4	/* tmp[i][k] */
	vmulsd	(%rax,%r14), %xmm4, %xmm5	/* tmp[i][k] * C[k][j] */
	vaddsd	%xmm5, %xmm6, %xmm6
	addq	%r10, %rax
	incq	%r13
	cmpq	%r13, %rsi
	jne	.p2_tk
	vmovsd	%xmm6, (%r9,%r14)	/* store D[i][j] */
	addq	$8, %r14
	decq	%rdx
	jne	.p2_tail_loop

.p2_next:
	addq	%rbx, %r15		/* tmp pointer += nj*8 */
	addq	%r10, %r9		/* D pointer   += nl*8 */
	incq	%r12
	cmpq	%r12, %rdi		/* i vs ni */
	jne	.p2_i

	vzeroupper
	popq	%rcx			/* drop saved nl slot */
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	mm2, .-mm2

	.section .note.GNU-stack,"",@progbits

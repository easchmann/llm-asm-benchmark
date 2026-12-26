/*
 * void heat3d(long tsteps, long n, double *A, double *B);
 *
 *   A, B : n x n x n, element (i,j,k) at index (i*n + j)*n + k  (k fastest)
 *
 * Each time step:
 *      sweep 1 : interior of B is recomputed from A
 *      sweep 2 : interior of A is recomputed from B
 * Boundaries of both arrays are never touched.
 *
 * Per interior point (with b = src[i][j][k])
 *      s = ((src[i+1][j][k] - 2b) + src[i-1][j][k])        <- second diff. in i
 *        + ((src[i][j+1][k] - 2b) + src[i][j-1][k])        <- second diff. in j
 *        + ((src[i][j][k+1] - 2b) + src[i][j][k-1])        <- second diff. in k
 *      dst[i][j][k] = b + 0.125 * s
 * (the grouping above is exactly the one of the usual C reference and scaling
 *  by 0.125, a power of two, is exact, so the arithmetic matches it).
 *
 * The two sweeps of every time step only differ in the direction, therefore the
 * body below is shared: after each half sweep the source/destination roles are
 * exchanged (rbx holds dst - src, its negation is used for the other direction).
 *
 * The k dimension is processed with AVX2 (4 doubles per vector, two vectors per
 * unrolled iteration); what is left (0..7 points) is computed with scalar SSE.
 *
 * Registers (System V):
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 *   r12 = n
 *   r13 = 8*n       (step of j)
 *   r14 = 8*n*n     (step of i)
 *   r8  = -8*n
 *   r9  = -8*n*n
 *   ymm15 = 0.125 broadcast
 *   r15 = source base, rbx = dst-base - source-base (per half sweep)
 *   rbp = number of remaining half sweeps (2 * tsteps)
 *   rax = &src[i][j][1] (row pointer), rsi/rcx : working src/dst pointers
 *   rdi = i counter, rdx = j counter, r10 = group counter, r11 = tail counter
 */

	.text
	.globl	heat3d
	.type	heat3d, @function
heat3d:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* ---------------- set up the constants / strides ---------------- */

	movq	%rsi, %r12			/* r12 = n                   */
	leaq	0(,%rsi,8), %r13		/* r13 = 8*n   (step of j)   */
	movq	%rsi, %r14
	imulq	%rsi, %r14
	shlq	$3, %r14			/* r14 = 8*n*n (step of i)   */

	movq	%r13, %r8
	negq	%r8				/* r8  = -8*n                */
	movq	%r14, %r9
	negq	%r9				/* r9  = -8*n*n              */

	movabsq	$0x3FC0000000000000, %rax	/* 0.125                     */
	vmovq	%rax, %xmm15
	vbroadcastsd %xmm15, %ymm15		/* ymm15 = (0.125)*4 lanes   */

	movq	%rdx, %r15			/* r15 = source base         */
	movq	%rcx, %rax
	subq	%rdx, %rax
	movq	%rax, %rbx			/* rbx = dst - src           */
	leaq	(%rdi,%rdi), %rbp		/* rbp = 2 * tsteps sweeps   */

	/* ----------------------- half sweep loop ----------------------- */

	.p2align 4
.L_half:
	leaq	8(%r15,%r14,1), %rax
	addq	%r13, %rax			/* rax = &src[1][1][1]       */
	movq	%r12, %rdi
	subq	$2, %rdi			/* rdi = n-2  (i range)      */

	.p2align 4
.L_i:
	movq	%r12, %rdx
	subq	$2, %rdx			/* rdx = n-2  (j range)      */

	.p2align 4
.L_j:
	movq	%rax, %rsi			/* rsi = &src[i][j][1]       */
	leaq	(%rax,%rbx,1), %rcx		/* rcx = &dst[i][j][1]       */

	/* groups of 8 points / trailing scalar points in this row */
	movq	%r12, %r10
	subq	$2, %r10
	movq	%r10, %r11
	shrq	$3, %r10			/* r10 = (n-2) >> 3          */
	andl	$7, %r11d			/* r11 = (n-2) & 7           */

	testq	%r10, %r10
	je	.L_tail

	/* -------- vector part : 8 points per iteration (2 AVX chunks) -------- */
	.p2align 4
.L_vec:
	/* chunk A : points k .. k+3 */
	vmovupd	(%rsi), %ymm0			/* src[i][j][k]              */
	vmovupd	-8(%rsi), %ymm1			/* k-1                       */
	vmovupd	8(%rsi), %ymm2			/* k+1                       */
	vmovupd	(%rsi,%r13,1), %ymm3		/* j+1                       */
	vmovupd	(%rsi,%r8,1), %ymm4		/* j-1                       */
	vmovupd	(%rsi,%r14,1), %ymm5		/* i+1                       */
	vmovupd	(%rsi,%r9,1), %ymm6		/* i-1                       */
	/* chunk B : points k+4 .. k+7 */
	vmovupd	32(%rsi), %ymm7
	vmovupd	24(%rsi), %ymm8
	vmovupd	40(%rsi), %ymm9
	vmovupd	32(%rsi,%r13,1), %ymm10
	vmovupd	32(%rsi,%r8,1), %ymm11
	vmovupd	32(%rsi,%r14,1), %ymm12
	vmovupd	32(%rsi,%r9,1), %ymm13

	/* chunk A */
	vaddpd	%ymm0, %ymm0, %ymm14		/* 2b                        */
	vsubpd	%ymm14, %ymm5, %ymm5		/* (i+1) - 2b                */
	vaddpd	%ymm6, %ymm5, %ymm5		/* + (i-1)                   */
	vsubpd	%ymm14, %ymm3, %ymm3		/* (j+1) - 2b                */
	vaddpd	%ymm4, %ymm3, %ymm3		/* + (j-1)                   */
	vsubpd	%ymm14, %ymm2, %ymm2		/* (k+1) - 2b                */
	vaddpd	%ymm1, %ymm2, %ymm2		/* + (k-1)                   */
	vaddpd	%ymm3, %ymm5, %ymm5		/* q_i + q_j                 */
	vaddpd	%ymm2, %ymm5, %ymm5		/* (q_i+q_j) + q_k           */
	vmulpd	%ymm15, %ymm5, %ymm5		/* 0.125 * s                 */
	vaddpd	%ymm0, %ymm5, %ymm5		/* b + 0.125*s               */
	vmovupd	%ymm5, (%rcx)

	/* chunk B */
	vaddpd	%ymm7, %ymm7, %ymm14		/* 2b                        */
	vsubpd	%ymm14, %ymm12, %ymm12
	vaddpd	%ymm13, %ymm12, %ymm12
	vsubpd	%ymm14, %ymm10, %ymm10
	vaddpd	%ymm11, %ymm10, %ymm10
	vsubpd	%ymm14, %ymm9, %ymm9
	vaddpd	%ymm8, %ymm9, %ymm9
	vaddpd	%ymm10, %ymm12, %ymm12
	vaddpd	%ymm9, %ymm12, %ymm12
	vmulpd	%ymm15, %ymm12, %ymm12
	vaddpd	%ymm7, %ymm12, %ymm12
	vmovupd	%ymm12, 32(%rcx)

	addq	$64, %rsi			/* next 8 points             */
	addq	$64, %rcx
	subq	$1, %r10
	jne	.L_vec

	/* ----------------- tail of the row : scalar SSE ----------------- */
	.p2align 4
.L_tail:
	testq	%r11, %r11
	je	.L_next_j

	.p2align 4
.L_scal:
	vmovsd	(%rsi), %xmm0			/* b                         */
	vmovsd	-8(%rsi), %xmm1			/* k-1                       */
	vmovsd	8(%rsi), %xmm2			/* k+1                       */
	vmovsd	(%rsi,%r13,1), %xmm3		/* j+1                       */
	vmovsd	(%rsi,%r8,1), %xmm4		/* j-1                       */
	vmovsd	(%rsi,%r14,1), %xmm5		/* i+1                       */
	vmovsd	(%rsi,%r9,1), %xmm6		/* i-1                       */

	vaddsd	%xmm0, %xmm0, %xmm14		/* 2b                        */
	vsubsd	%xmm14, %xmm5, %xmm5		/* (i+1) - 2b                */
	vaddsd	%xmm6, %xmm5, %xmm5
	vsubsd	%xmm14, %xmm3, %xmm3		/* (j+1) - 2b                */
	vaddsd	%xmm4, %xmm3, %xmm3
	vsubsd	%xmm14, %xmm2, %xmm2		/* (k+1) - 2b                */
	vaddsd	%xmm1, %xmm2, %xmm2
	vaddsd	%xmm3, %xmm5, %xmm5
	vaddsd	%xmm2, %xmm5, %xmm5
	vmulsd	%xmm15, %xmm5, %xmm5		/* 0.125 * s                 */
	vaddsd	%xmm0, %xmm5, %xmm5		/* b + 0.125*s               */
	vmovsd	%xmm5, (%rcx)

	addq	$8, %rsi
	addq	$8, %rcx
	subq	$1, %r11
	jne	.L_scal

	/* ---------------------- next rows / lines ---------------------- */
	.p2align 4
.L_next_j:
	addq	%r13, %rax			/* rax = &src[i][j+1][1]     */
	subq	$1, %rdx
	jne	.L_j

	leaq	(%rax,%r13,2), %rax		/* rax = &src[i+1][1][1]     */
	subq	$1, %rdi
	jne	.L_i

	/* -------- exchange the roles of the two arrays : next half sweep -------- */
	addq	%rbx, %r15			/* new source = old dest     */
	negq	%rbx				/* new delta = -delta        */
	subq	$1, %rbp
	jne	.L_half

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	heat3d, .-heat3d

	.section	.note.GNU-stack,"",@progbits

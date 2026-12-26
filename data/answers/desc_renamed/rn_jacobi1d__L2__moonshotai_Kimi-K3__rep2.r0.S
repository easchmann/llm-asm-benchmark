/* avg3_sweeps.S
 *
 * void avg3_sweeps(double *w, long reps, double *u, long len)
 *
 *   rdi = w
 *   rsi = reps  (>= 1)
 *   rdx = u
 *   rcx = len   (>= 3)
 *
 * Each round performs, for i = 1 .. len-2:
 *   w[i] = (u[i-1] + u[i] + u[i+1]) / 3
 *   u[i] = (w[i-1] + w[i] + w[i+1]) / 3
 *
 * Within one sweep all reads come from one array and all writes go to
 * the other (they never overlap), so the sweep vectorizes safely.
 * Only AVX/SSE VEX-encoded instructions are used.
 */

	.text
	.p2align 4
	.globl	avg3_sweeps
	.type	avg3_sweeps, @function

/* ------------------------------------------------------------------
 * One sweep: dst[i] = (src[i-1] + src[i] + src[i+1]) / 3, i = 1..len-2
 *   \src, \dst = base registers, %rcx = len, %ymm15 = 3.0 (broadcast)
 *   clobbers %r9, %r10, %ymm0-%ymm2
 * ------------------------------------------------------------------ */
	.macro SWEEP3 src, dst
	movq	$1, %r9				/* i = 1 */
	leaq	-5(%rcx), %r10			/* max start with i+3 <= len-2 */
1:	cmpq	%r10, %r9
	jg	2f
	vmovupd	-8(\src,%r9,8), %ymm0		/* src[i-1 .. i+2] */
	vmovupd	(\src,%r9,8), %ymm1		/* src[i   .. i+3] */
	vmovupd	8(\src,%r9,8), %ymm2		/* src[i+1 .. i+4] (max idx len-1) */
	vaddpd	%ymm1, %ymm0, %ymm0		/* src[i-1] + src[i] */
	vaddpd	%ymm2, %ymm0, %ymm0		/* + src[i+1] */
	vdivpd	%ymm15, %ymm0, %ymm0		/* / 3 */
	vmovupd	%ymm0, (\dst,%r9,8)		/* dst[i .. i+3] */
	addq	$4, %r9
	jmp	1b
2:	leaq	-2(%rcx), %r10			/* last interior index = len-2 */
3:	cmpq	%r10, %r9
	jg	4f
	vmovsd	-8(\src,%r9,8), %xmm0
	vaddsd	(\src,%r9,8), %xmm0, %xmm0
	vaddsd	8(\src,%r9,8), %xmm0, %xmm0
	vdivsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, (\dst,%r9,8)
	addq	$1, %r9
	jmp	3b
4:
	.endm

avg3_sweeps:
	vbroadcastsd .LCthree(%rip), %ymm15	/* 3.0 in every lane */
.Lrep:
	SWEEP3	%rdx, %rdi			/* w <- avg3(u) */
	SWEEP3	%rdi, %rdx			/* u <- avg3(w) */
	subq	$1, %rsi
	jg	.Lrep
	vzeroupper
	ret
	.size	avg3_sweeps, .-avg3_sweeps

	.section .rodata.cst8,"aM",@progbits,8
	.p2align 3
.LCthree:
	.double	3.0

	.section .note.GNU-stack,"",@progbits

/* avg3_sweeps: double-buffered 3-point averaging sweeps
 *
 *   void avg3_sweeps(double *w, long reps, double *u, long len)
 *
 *   rdi = w, rsi = reps, rdx = u, rcx = len
 *
 * Repeat reps times:
 *     for i in 1..len-2:  w[i] = (u[i-1] + u[i] + u[i+1]) / 3
 *     for i in 1..len-2:  u[i] = (w[i-1] + w[i] + w[i+1]) / 3
 *
 * Boundary elements (index 0 and len-1) of both arrays are never written.
 * Summation order is left-to-right and the scaling is a true division by
 * 3.0, so results match the obvious scalar C reference bit for bit.
 */

	.section .rodata
	.align 8
.Lthree:
	.double 3.0

	.text

/* ---------------------------------------------------------------------
 * SWEEP dst, src, n
 *   writes dst[1 .. n] from src[0 .. n+1]   (n = len-2 interior points)
 *   clobbers: rax, r11, ymm0, ymm1, ymm2
 *   ymm15 must hold { 3.0, 3.0, 3.0, 3.0 }
 *   dst and src must not overlap
 * ------------------------------------------------------------------- */
.macro SWEEP dst, src, n
	xorl	%r11d, %r11d		/* j = 0 */
	movq	\n, %rax
	subq	$4, %rax		/* rax = n - 4 */
	js	.Ltail\@		/* fewer than 4 interior points */

	.p2align 4
.Lvec\@:
	vmovupd	(\src,%r11,8), %ymm0	/* src[j+0 .. j+3]   (= u[i-1]) */
	vmovupd	8(\src,%r11,8), %ymm1	/* src[j+1 .. j+4]   (= u[i]  ) */
	vmovupd	16(\src,%r11,8), %ymm2	/* src[j+2 .. j+5]   (= u[i+1]) */
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm2, %ymm0, %ymm0
	vdivpd	%ymm15, %ymm0, %ymm0
	vmovupd	%ymm0, 8(\dst,%r11,8)	/* dst[j+1 .. j+4] */
	addq	$4, %r11
	cmpq	%rax, %r11
	jle	.Lvec\@

.Ltail\@:
	addq	$4, %rax		/* rax = n */
	cmpq	%rax, %r11
	jge	.Lend\@

	.p2align 4
.Lsc\@:
	vmovsd	(\src,%r11,8), %xmm0
	vaddsd	8(\src,%r11,8), %xmm0, %xmm0
	vaddsd	16(\src,%r11,8), %xmm0, %xmm0
	vdivsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, 8(\dst,%r11,8)
	addq	$1, %r11
	cmpq	%rax, %r11
	jl	.Lsc\@
.Lend\@:
.endm

	.globl	avg3_sweeps
	.type	avg3_sweeps, @function
avg3_sweeps:
	cmpq	$3, %rcx		/* len < 3 -> nothing to do */
	jl	.Ldone
	testq	%rsi, %rsi		/* reps <= 0 -> nothing to do */
	jle	.Ldone

	movq	%rcx, %r10
	subq	$2, %r10		/* r10 = n = len - 2 interior points */

	vbroadcastsd .Lthree(%rip), %ymm15

	.p2align 4
.Lrep:
	SWEEP	%rdi, %rdx, %r10	/* w[1..n] from u */
	SWEEP	%rdx, %rdi, %r10	/* u[1..n] from w */
	subq	$1, %rsi
	jnz	.Lrep

	vzeroupper
.Ldone:
	ret
	.size	avg3_sweeps, .-avg3_sweeps
	.section	.note.GNU-stack,"",@progbits

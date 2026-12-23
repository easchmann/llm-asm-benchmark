/* call-id: 598740
 * void avg3_sweeps(double *w, long reps, double *u, long len)
 *   rdi = w, rsi = reps, rdx = u, rcx = len
 *
 * Repeat reps times:
 *   for i in 1..len-2:  w[i] = ((u[i-1] + u[i]) + u[i+1]) / 3.0
 *   for i in 1..len-2:  u[i] = ((w[i-1] + w[i]) + w[i+1]) / 3.0
 *
 * Since w and u do not overlap, each sweep is a pure gather/scatter and can
 * be vectorized freely.  Division (not reciprocal multiply) is used so the
 * result is bit-identical to the scalar C expression.
 */

	.section .rodata
	.align	8
.Lthree:
	.double	3.0

	.text
	.globl	avg3_sweeps
	.type	avg3_sweeps, @function

/* One full sweep: dst[1..n] = mean3(src), with
 *   %r8  = n = len - 2   (number of interior elements, >= 1)
 *   %ymm3 = { 3.0, 3.0, 3.0, 3.0 }
 * clobbers %r9, %r10, %ymm0-%ymm2, %ymm4-%ymm6
 */
.macro	SWEEP s, d
	xorl	%r9d, %r9d		/* j = 0; dst index i = j+1      */
	movq	%r8, %r10
	andq	$-8, %r10		/* 8-wide unrolled trip count    */
	jz	2f
1:
	vmovupd	  (%\s,%r9,8), %ymm0	/* src[i-1] .. (4 lanes)         */
	vmovupd	 8(%\s,%r9,8), %ymm1	/* src[i]                        */
	vmovupd	16(%\s,%r9,8), %ymm2	/* src[i+1]                      */
	vmovupd	32(%\s,%r9,8), %ymm4
	vmovupd	40(%\s,%r9,8), %ymm5
	vmovupd	48(%\s,%r9,8), %ymm6
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm6, %ymm4, %ymm4
	vdivpd	%ymm3, %ymm0, %ymm0
	vdivpd	%ymm3, %ymm4, %ymm4
	vmovupd	%ymm0,  8(%\d,%r9,8)
	vmovupd	%ymm4, 40(%\d,%r9,8)
	addq	$8, %r9
	cmpq	%r10, %r9
	jb	1b
2:
	movq	%r8, %r10
	andq	$-4, %r10		/* 4-wide remainder              */
	cmpq	%r10, %r9
	jae	4f
3:
	vmovupd	  (%\s,%r9,8), %ymm0
	vmovupd	 8(%\s,%r9,8), %ymm1
	vmovupd	16(%\s,%r9,8), %ymm2
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm2, %ymm0, %ymm0
	vdivpd	%ymm3, %ymm0, %ymm0
	vmovupd	%ymm0, 8(%\d,%r9,8)
	addq	$4, %r9
	cmpq	%r10, %r9
	jb	3b
4:
	cmpq	%r8, %r9		/* scalar tail (< 4 elements)    */
	jae	6f
5:
	vmovsd	  (%\s,%r9,8), %xmm0
	vaddsd	 8(%\s,%r9,8), %xmm0, %xmm0
	vaddsd	16(%\s,%r9,8), %xmm0, %xmm0
	vdivsd	%xmm3, %xmm0, %xmm0
	vmovsd	%xmm0, 8(%\d,%r9,8)
	addq	$1, %r9
	cmpq	%r8, %r9
	jb	5b
6:
.endm

avg3_sweeps:
	leaq	-2(%rcx), %r8		/* n = len - 2                   */
	testq	%r8, %r8
	jle	.Ldone			/* nothing interior to update    */
	testq	%rsi, %rsi
	jle	.Ldone

	vbroadcastsd	.Lthree(%rip), %ymm3

.Lrep:
	SWEEP	rdx, rdi		/* w <- mean3(u)                 */
	SWEEP	rdi, rdx		/* u <- mean3(w)                 */
	decq	%rsi
	jnz	.Lrep

.Ldone:
	vzeroupper
	ret
	.size	avg3_sweeps, .-avg3_sweeps
	.section	.note.GNU-stack,"",@progbits

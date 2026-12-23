/*
 *  spark_weno -- fifth order WENO-Z reconstruction of the 7 primitive
 *                variables of every cell.
 *
 *  void spark_weno(long n, const double *q, const double *flat,
 *                  double smalldens, double smallpres,
 *                  double *qm, double *qp);
 *
 *  System V AMD64 calling convention:
 *      rdi = n, rsi = q, rdx = flat,
 *      xmm0 = smalldens, xmm1 = smallpres,
 *      rcx = qm, r8 = qp.
 *
 *  q  holds n+4 cells ("cells" -2 .. n+1), 7 doubles each (variable v of
 *  cell i sits at byte offset 56*(i+2) + 8*v).
 *  flat[i] is the smoothness of cell i.
 *  qm/qp hold 7*n doubles, variable v of cell i at byte offset 56*i + 8*v.
 *
 *  Every variable is reconstructed independently; the four variables that
 *  are contiguous in a cell are evaluated at once with 256 bit vector
 *  operations, so that each lane is bit in bit a scalar computation.
 */

/*
 * weno_block <off>
 *
 *   Reconstructs the four variables that start at byte offset <off> inside
 *   each cell (lane 0 -> variable off/8, ... lane 3 -> variable off/8+3).
 *
 *   rsi  = address of variable 0 of the current cell (cell i of the loop)
 *   rdx  = &flat[i]
 *   rcx  = &qm[7*i]      r8 = &qp[7*i]
 *
 *   Writes 32 bytes at rcx+off (left face) and at r8+off (right face).
 *
 *   ymm0/xmm0 (smalldens) and ymm1/xmm1 (smallpres) are never touched.
 */
	.macro weno_block off

	/* ---------------------------------------------------------------- */
	/* s0 .. s4 : values of the four variables in cells i-2 .. i+2       */
	/* ---------------------------------------------------------------- */
	vmovupd	(-112+\off)(%rsi), %ymm2		/* s0 */
	vmovupd	(-56+\off)(%rsi),  %ymm3		/* s1 */
	vmovupd	(\off)(%rsi),      %ymm4		/* s2 */
	vmovupd	(56+\off)(%rsi),   %ymm5		/* s3 */
	vmovupd	(112+\off)(%rsi),  %ymm6		/* s4 */

	/* ---------------------------------------------------------------- */
	/* b1 = 13/12 (s0-2s1+s2)^2 + 1/4 (s0-4s1+3s2)^2                    */
	/* ---------------------------------------------------------------- */
	vbroadcastsd	.Lc2v(%rip), %ymm10
	vmulpd	%ymm10, %ymm3, %ymm7			/* 2 s1 */
	vsubpd	%ymm7, %ymm2, %ymm7			/* s0 - 2 s1 */
	vaddpd	%ymm4, %ymm7, %ymm7			/* u1 */

	vbroadcastsd	.Lc4v(%rip), %ymm10
	vmulpd	%ymm10, %ymm3, %ymm10			/* 4 s1 */
	vsubpd	%ymm10, %ymm2, %ymm10			/* s0 - 4 s1 */
	vbroadcastsd	.Lc3v(%rip), %ymm11
	vmulpd	%ymm11, %ymm4, %ymm11			/* 3 s2 */
	vaddpd	%ymm11, %ymm10, %ymm10			/* v1 */

	vmulpd	%ymm7, %ymm7, %ymm7
	vmulpd	%ymm10, %ymm10, %ymm10
	vbroadcastsd	.Lc1312(%rip), %ymm11
	vmulpd	%ymm11, %ymm7, %ymm7
	vbroadcastsd	.Lc025(%rip), %ymm11
	vmulpd	%ymm11, %ymm10, %ymm10
	vaddpd	%ymm10, %ymm7, %ymm7			/* b1 */

	/* ---------------------------------------------------------------- */
	/* b2 = 13/12 (s1-2s2+s3)^2 + 1/4 (s1-s3)^2                         */
	/* ---------------------------------------------------------------- */
	vbroadcastsd	.Lc2v(%rip), %ymm10
	vmulpd	%ymm10, %ymm4, %ymm10			/* 2 s2 */
	vsubpd	%ymm10, %ymm3, %ymm10			/* s1 - 2 s2 */
	vaddpd	%ymm5, %ymm10, %ymm10			/* u2 */
	vsubpd	%ymm5, %ymm3, %ymm11			/* v2 = s1 - s3 */

	vmulpd	%ymm10, %ymm10, %ymm10
	vmulpd	%ymm11, %ymm11, %ymm11
	vbroadcastsd	.Lc1312(%rip), %ymm12
	vmulpd	%ymm12, %ymm10, %ymm10
	vbroadcastsd	.Lc025(%rip), %ymm12
	vmulpd	%ymm12, %ymm11, %ymm11
	vaddpd	%ymm11, %ymm10, %ymm8			/* b2 */

	/* ---------------------------------------------------------------- */
	/* b3 = 13/12 (s2-2s3+s4)^2 + 1/4 (3s2-4s3+s4)^2                    */
	/* ---------------------------------------------------------------- */
	vbroadcastsd	.Lc2v(%rip), %ymm10
	vmulpd	%ymm10, %ymm5, %ymm10			/* 2 s3 */
	vsubpd	%ymm10, %ymm4, %ymm10			/* s2 - 2 s3 */
	vaddpd	%ymm6, %ymm10, %ymm10			/* u3 */

	vbroadcastsd	.Lc3v(%rip), %ymm11
	vmulpd	%ymm11, %ymm4, %ymm11			/* 3 s2 */
	vbroadcastsd	.Lc4v(%rip), %ymm12
	vmulpd	%ymm12, %ymm5, %ymm12			/* 4 s3 */
	vsubpd	%ymm12, %ymm11, %ymm11			/* 3 s2 - 4 s3 */
	vaddpd	%ymm6, %ymm11, %ymm11			/* v3 */

	vmulpd	%ymm10, %ymm10, %ymm10
	vmulpd	%ymm11, %ymm11, %ymm11
	vbroadcastsd	.Lc1312(%rip), %ymm12
	vmulpd	%ymm12, %ymm10, %ymm10
	vbroadcastsd	.Lc025(%rip), %ymm12
	vmulpd	%ymm12, %ymm11, %ymm11
	vaddpd	%ymm11, %ymm10, %ymm9			/* b3 */

	/* ---------------------------------------------------------------- */
	/* tau = |b1 - b3|                                                  */
	/* ---------------------------------------------------------------- */
	vsubpd	%ymm9, %ymm7, %ymm10			/* b1 - b3 */
	vbroadcastsd	.LabsMask(%rip), %ymm11
	vandpd	%ymm11, %ymm10, %ymm10			/* tau */

	/* ---------------------------------------------------------------- */
	/* c1 = 1 + tau/(b1+1e-36)                                          */
	/* ---------------------------------------------------------------- */
	vbroadcastsd	.Lc1e36(%rip), %ymm11
	vaddpd	%ymm11, %ymm7, %ymm7			/* b1 + 1e-36 */
	vdivpd	%ymm7, %ymm10, %ymm7			/* tau / (...) */
	vbroadcastsd	.Lc1v(%rip), %ymm11
	vaddpd	%ymm7, %ymm11, %ymm7			/* c1 */

	/* c2 = 1 + tau/(b2+1e-36)                                          */
	vbroadcastsd	.Lc1e36(%rip), %ymm11
	vaddpd	%ymm11, %ymm8, %ymm8
	vdivpd	%ymm8, %ymm10, %ymm8
	vbroadcastsd	.Lc1v(%rip), %ymm11
	vaddpd	%ymm8, %ymm11, %ymm8			/* c2 */

	/* c3 = 1 + tau/(b3+1e-36)                                          */
	vbroadcastsd	.Lc1e36(%rip), %ymm11
	vaddpd	%ymm11, %ymm9, %ymm9
	vdivpd	%ymm9, %ymm10, %ymm9
	vbroadcastsd	.Lc1v(%rip), %ymm11
	vaddpd	%ymm9, %ymm11, %ymm9			/* c3 */

	/* ---------------------------------------------------------------- */
	/* right face candidates                                            */
	/*   r1 = (2 s0 - 7 s1 + 11 s2)/6                                   */
	/*   r2 = (-s1 + 5 s2 + 2 s3)/6                                     */
	/*   r3 = (2 s2 + 5 s3 - s4)/6                                      */
	/* ---------------------------------------------------------------- */
	vbroadcastsd	.Lc2v(%rip), %ymm10
	vmulpd	%ymm10, %ymm2, %ymm10			/* 2 s0 */
	vbroadcastsd	.Lc7v(%rip), %ymm11
	vmulpd	%ymm11, %ymm3, %ymm11			/* 7 s1 */
	vsubpd	%ymm11, %ymm10, %ymm10			/* 2 s0 - 7 s1 */
	vbroadcastsd	.Lc11v(%rip), %ymm11
	vmulpd	%ymm11, %ymm4, %ymm11			/* 11 s2 */
	vaddpd	%ymm11, %ymm10, %ymm10
	vbroadcastsd	.Lc6v(%rip), %ymm11
	vdivpd	%ymm11, %ymm10, %ymm10			/* r1 */

	vbroadcastsd	.Lc5v(%rip), %ymm11
	vmulpd	%ymm11, %ymm4, %ymm11			/* 5 s2 */
	vsubpd	%ymm3, %ymm11, %ymm11			/* -s1 + 5 s2 */
	vbroadcastsd	.Lc2v(%rip), %ymm12
	vmulpd	%ymm12, %ymm5, %ymm12			/* 2 s3 */
	vaddpd	%ymm12, %ymm11, %ymm11
	vbroadcastsd	.Lc6v(%rip), %ymm12
	vdivpd	%ymm12, %ymm11, %ymm11			/* r2 */

	vbroadcastsd	.Lc2v(%rip), %ymm12
	vmulpd	%ymm12, %ymm4, %ymm12			/* 2 s2 */
	vbroadcastsd	.Lc5v(%rip), %ymm13
	vmulpd	%ymm13, %ymm5, %ymm13			/* 5 s3 */
	vaddpd	%ymm13, %ymm12, %ymm12
	vsubpd	%ymm6, %ymm12, %ymm12			/* 2 s2 + 5 s3 - s4 */
	vbroadcastsd	.Lc6v(%rip), %ymm13
	vdivpd	%ymm13, %ymm12, %ymm12			/* r3 */

	/* weights 0.1 c1, 0.6 c2, 0.3 c3 / their sum                      */
	vbroadcastsd	.Lc01v(%rip), %ymm13
	vmulpd	%ymm13, %ymm7, %ymm13			/* 0.1 c1 */
	vmulpd	%ymm13, %ymm10, %ymm10			/* * r1 */
	vbroadcastsd	.Lc06v(%rip), %ymm14
	vmulpd	%ymm14, %ymm8, %ymm14			/* 0.6 c2 */
	vmulpd	%ymm14, %ymm11, %ymm11			/* * r2 */
	vbroadcastsd	.Lc03v(%rip), %ymm15
	vmulpd	%ymm15, %ymm9, %ymm15			/* 0.3 c3 */
	vmulpd	%ymm15, %ymm12, %ymm12			/* * r3 */

	vaddpd	%ymm14, %ymm13, %ymm13			/* w1 + w2 */
	vaddpd	%ymm15, %ymm13, %ymm13			/* w1 + w2 + w3 */
	vaddpd	%ymm11, %ymm10, %ymm10			/* w1*r1 + w2*r2 */
	vaddpd	%ymm12, %ymm10, %ymm10			/* + w3*r3 */
	vdivpd	%ymm13, %ymm10, %ymm14			/* right face value */

	/* ---------------------------------------------------------------- */
	/* left face candidates                                             */
	/*   l1 = (-s0 + 5 s1 + 2 s2)/6                                     */
	/*   l2 = (2 s1 + 5 s2 - s3)/6                                      */
	/*   l3 = (11 s2 - 7 s3 + 2 s4)/6                                   */
	/* ---------------------------------------------------------------- */
	vbroadcastsd	.Lc5v(%rip), %ymm10
	vmulpd	%ymm10, %ymm3, %ymm10			/* 5 s1 */
	vsubpd	%ymm2, %ymm10, %ymm10			/* 5 s1 - s0 */
	vbroadcastsd	.Lc2v(%rip), %ymm11
	vmulpd	%ymm11, %ymm4, %ymm11			/* 2 s2 */
	vaddpd	%ymm11, %ymm10, %ymm10
	vbroadcastsd	.Lc6v(%rip), %ymm11
	vdivpd	%ymm11, %ymm10, %ymm10			/* l1 */

	vbroadcastsd	.Lc2v(%rip), %ymm11
	vmulpd	%ymm11, %ymm3, %ymm11			/* 2 s1 */
	vbroadcastsd	.Lc5v(%rip), %ymm12
	vmulpd	%ymm12, %ymm4, %ymm12			/* 5 s2 */
	vaddpd	%ymm12, %ymm11, %ymm11			/* 2 s1 + 5 s2 */
	vsubpd	%ymm5, %ymm11, %ymm11			/* - s3 */
	vbroadcastsd	.Lc6v(%rip), %ymm12
	vdivpd	%ymm12, %ymm11, %ymm11			/* l2 */

	vbroadcastsd	.Lc11v(%rip), %ymm12
	vmulpd	%ymm12, %ymm4, %ymm12			/* 11 s2 */
	vbroadcastsd	.Lc7v(%rip), %ymm13
	vmulpd	%ymm13, %ymm5, %ymm13			/* 7 s3 */
	vsubpd	%ymm13, %ymm12, %ymm12			/* 11 s2 - 7 s3 */
	vbroadcastsd	.Lc2v(%rip), %ymm13
	vmulpd	%ymm13, %ymm6, %ymm13			/* 2 s4 */
	vaddpd	%ymm13, %ymm12, %ymm12
	vbroadcastsd	.Lc6v(%rip), %ymm13
	vdivpd	%ymm13, %ymm12, %ymm12			/* l3 */

	/* weights 0.3 c1, 0.6 c2, 0.1 c3 / their sum                      */
	vbroadcastsd	.Lc03v(%rip), %ymm15
	vmulpd	%ymm15, %ymm7, %ymm15			/* 0.3 c1 */
	vmulpd	%ymm15, %ymm10, %ymm10			/* * l1 */
	vbroadcastsd	.Lc06v(%rip), %ymm2
	vmulpd	%ymm2, %ymm8, %ymm2			/* 0.6 c2 */
	vmulpd	%ymm2, %ymm11, %ymm11			/* * l2 */
	vbroadcastsd	.Lc01v(%rip), %ymm3
	vmulpd	%ymm3, %ymm9, %ymm3			/* 0.1 c3 */
	vmulpd	%ymm3, %ymm12, %ymm12			/* * l3 */

	vaddpd	%ymm2, %ymm15, %ymm15			/* w1 + w2 */
	vaddpd	%ymm3, %ymm15, %ymm15			/* w1 + w2 + w3 */
	vaddpd	%ymm11, %ymm10, %ymm10			/* w1*l1 + w2*l2 */
	vaddpd	%ymm12, %ymm10, %ymm10			/* + w3*l3 */
	vdivpd	%ymm15, %ymm10, %ymm13			/* left face value */

	/* ---------------------------------------------------------------- */
	/* mix with the cell value:  face = f*face + (1-f)*s2               */
	/* ---------------------------------------------------------------- */
	vbroadcastsd	(%rdx), %ymm2				/* f = flat[i] */
	vbroadcastsd	.Lc1v(%rip), %ymm5
	vsubpd	%ymm2, %ymm5, %ymm5				/* 1 - f */
	vmulpd	%ymm2, %ymm14, %ymm14			/* f * right */
	vmulpd	%ymm2, %ymm13, %ymm13			/* f * left  */
	vmulpd	%ymm5, %ymm4, %ymm5				/* (1-f) * s2 */
	vaddpd	%ymm5, %ymm14, %ymm14			/* mixed right */
	vaddpd	%ymm5, %ymm13, %ymm13			/* mixed left  */

	/* ---------------------------------------------------------------- */
	/* if (right-s2)*(s2-left) <= 0 both faces become s2                */
	/* ---------------------------------------------------------------- */
	vsubpd	%ymm4, %ymm14, %ymm10			/* right - s2 */
	vsubpd	%ymm13, %ymm4, %ymm11			/* s2 - left */
	vmulpd	%ymm11, %ymm10, %ymm10			/* product */
	vxorpd	%ymm5, %ymm5, %ymm5				/* 0 */
	vcmppd	$2, %ymm5, %ymm10, %ymm3		/* mask = (prod <= 0) */
	vblendvpd %ymm3, %ymm4, %ymm14, %ymm14
	vblendvpd %ymm3, %ymm4, %ymm13, %ymm13

	/* ---------------------------------------------------------------- */
	/* store left face (qm) and right face (qp)                         */
	/* ---------------------------------------------------------------- */
	vmovupd	%ymm13, (\off)(%rcx)			/* qm */
	vmovupd	%ymm14, (\off)(%r8)			/* qp */

	.endm


	.text
	.p2align 4
	.globl	spark_weno
	.type	spark_weno, @function

spark_weno:
	/* rdi=n, rsi=q, rdx=flat, xmm0=smalldens, xmm1=smallpres, rcx=qm, r8=qp */
	leaq	112(%rsi), %rsi			/* base address of cell 0 */

.Lcell:
	/* variables 0..density 0. x 1. y 2. z 3                           */
	weno_block 0

	/* raise the density of both faces to smalldens                    */
	vmaxsd	(%rcx), %xmm0, %xmm14
	vmovsd	%xmm14, (%rcx)
	vmaxsd	(%r8), %xmm0, %xmm14
	vmovsd	%xmm14, (%r8)

	/* variables 3..z 3, press 4, gamma 5, energy 6 (z is recomputed)  */
	weno_block 24

	/* raise the pressure of both faces to smallpres                   */
	vmaxsd	32(%rcx), %xmm1, %xmm14
	vmovsd	%xmm14, 32(%rcx)
	vmaxsd	32(%r8), %xmm1, %xmm14
	vmovsd	%xmm14, 32(%r8)

	addq	$8, %rdx			/* next flat element */
	addq	$56, %rsi			/* next q cell */
	addq	$56, %rcx			/* next qm cell */
	addq	$56, %r8			/* next qp cell */
	decq	%rdi
	jnz	.Lcell

	ret
	.size	spark_weno, .-spark_weno


	.section .rodata
	.p2align 3
.Lc1v:	.double	1.0
.Lc2v:	.double	2.0
.Lc3v:	.double	3.0
.Lc4v:	.double	4.0
.Lc5v:	.double	5.0
.Lc6v:	.double	6.0
.Lc7v:	.double	7.0
.Lc11v:	.double	11.0
.Lc025:	.double	0.25
.Lc1312:
	.double	1.083333333333333333333333333333333333333333333333
.Lc1e36:	.double	1e-36
.Lc01v:	.double	0.1
.Lc03v:	.double	0.3
.Lc06v:	.double	0.6
.LabsMask:
	.quad	0x7fffffffffffffff

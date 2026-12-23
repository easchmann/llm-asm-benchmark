/* spark_weno: fifth-order WENO-Z reconstruction, x86-64 SysV, AVX/AVX2 */

	.text
	.globl	spark_weno
	.type	spark_weno, @function

/* ---------------------------------------------------------------------
 * Reconstruct 4 variables at once.
 *   \off = byte offset of the first of the 4 variables inside a cell
 *   %rsi = q + 56*i  (cell i-2 base), %rdx = flat + 8*i
 *   %rcx = qm + 56*i, %r8 = qp + 56*i
 * Result: ymm13 = left face, ymm15 = right face (stored at \off).
 * -------------------------------------------------------------------*/
	.macro	WENOGRP off
	vmovupd	\off+0(%rsi), %ymm0		/* s0 */
	vmovupd	\off+56(%rsi), %ymm1		/* s1 */
	vmovupd	\off+112(%rsi), %ymm2		/* s2 */
	vmovupd	\off+168(%rsi), %ymm3		/* s3 */
	vmovupd	\off+224(%rsi), %ymm4		/* s4 */

	/* b1 = 13/12 (s0-2s1+s2)^2 + 1/4 (s0-4s1+3s2)^2 */
	vaddpd	%ymm2, %ymm0, %ymm5
	vmulpd	kTWO(%rip), %ymm1, %ymm6
	vsubpd	%ymm6, %ymm5, %ymm5
	vmulpd	kTHREE(%rip), %ymm2, %ymm6
	vaddpd	%ymm0, %ymm6, %ymm6
	vmulpd	kFOUR(%rip), %ymm1, %ymm7
	vsubpd	%ymm7, %ymm6, %ymm6
	vmulpd	%ymm5, %ymm5, %ymm5
	vmulpd	%ymm6, %ymm6, %ymm6
	vmulpd	k1312(%rip), %ymm5, %ymm5
	vmulpd	kQUART(%rip), %ymm6, %ymm6
	vaddpd	%ymm6, %ymm5, %ymm8		/* b1 */

	/* b2 = 13/12 (s1-2s2+s3)^2 + 1/4 (s1-s3)^2 */
	vaddpd	%ymm3, %ymm1, %ymm5
	vmulpd	kTWO(%rip), %ymm2, %ymm6
	vsubpd	%ymm6, %ymm5, %ymm5
	vsubpd	%ymm3, %ymm1, %ymm6
	vmulpd	%ymm5, %ymm5, %ymm5
	vmulpd	%ymm6, %ymm6, %ymm6
	vmulpd	k1312(%rip), %ymm5, %ymm5
	vmulpd	kQUART(%rip), %ymm6, %ymm6
	vaddpd	%ymm6, %ymm5, %ymm9		/* b2 */

	/* b3 = 13/12 (s2-2s3+s4)^2 + 1/4 (3s2-4s3+s4)^2 */
	vaddpd	%ymm4, %ymm2, %ymm5
	vmulpd	kTWO(%rip), %ymm3, %ymm6
	vsubpd	%ymm6, %ymm5, %ymm5
	vmulpd	kTHREE(%rip), %ymm2, %ymm6
	vaddpd	%ymm4, %ymm6, %ymm6
	vmulpd	kFOUR(%rip), %ymm3, %ymm7
	vsubpd	%ymm7, %ymm6, %ymm6
	vmulpd	%ymm5, %ymm5, %ymm5
	vmulpd	%ymm6, %ymm6, %ymm6
	vmulpd	k1312(%rip), %ymm5, %ymm5
	vmulpd	kQUART(%rip), %ymm6, %ymm6
	vaddpd	%ymm6, %ymm5, %ymm10		/* b3 */

	/* tau = |b1 - b3| */
	vsubpd	%ymm10, %ymm8, %ymm5
	vandpd	kABS(%rip), %ymm5, %ymm5	/* tau */

	/* c_k = 1 + tau/(b_k + 1e-36) */
	vaddpd	kEPS(%rip), %ymm8, %ymm8
	vaddpd	kEPS(%rip), %ymm9, %ymm9
	vaddpd	kEPS(%rip), %ymm10, %ymm10
	vdivpd	%ymm8, %ymm5, %ymm11
	vdivpd	%ymm9, %ymm5, %ymm12
	vdivpd	%ymm10, %ymm5, %ymm13
	vaddpd	kONE(%rip), %ymm11, %ymm11	/* c1 */
	vaddpd	kONE(%rip), %ymm12, %ymm12	/* c2 */
	vaddpd	kONE(%rip), %ymm13, %ymm13	/* c3 */

	/* ---- right face: weights 0.1 c1, 0.6 c2, 0.3 c3 ---- */
	vmulpd	kW1(%rip), %ymm11, %ymm8	/* 0.1 c1 */
	vmulpd	kW6(%rip), %ymm12, %ymm9	/* 0.6 c2 */
	vmulpd	kW3(%rip), %ymm13, %ymm10	/* 0.3 c3 */
	vaddpd	%ymm9, %ymm8, %ymm14
	vaddpd	%ymm10, %ymm14, %ymm14		/* sum of weights */

	/* 6*p1 = 2s0 - 7s1 + 11s2 */
	vmulpd	kTWO(%rip), %ymm0, %ymm5
	vmulpd	kELEVEN(%rip), %ymm2, %ymm6
	vaddpd	%ymm6, %ymm5, %ymm5
	vmulpd	kSEVEN(%rip), %ymm1, %ymm6
	vsubpd	%ymm6, %ymm5, %ymm5
	vmulpd	%ymm8, %ymm5, %ymm15
	/* 6*p2 = -s1 + 5s2 + 2s3 */
	vmulpd	kFIVE(%rip), %ymm2, %ymm5
	vmulpd	kTWO(%rip), %ymm3, %ymm6
	vaddpd	%ymm6, %ymm5, %ymm5
	vsubpd	%ymm1, %ymm5, %ymm5
	vmulpd	%ymm9, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm15, %ymm15
	/* 6*p3 = 2s2 + 5s3 - s4 */
	vmulpd	kTWO(%rip), %ymm2, %ymm5
	vmulpd	kFIVE(%rip), %ymm3, %ymm6
	vaddpd	%ymm6, %ymm5, %ymm5
	vsubpd	%ymm4, %ymm5, %ymm5
	vmulpd	%ymm10, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm15, %ymm15

	vmulpd	kSIXTH(%rip), %ymm15, %ymm15
	vdivpd	%ymm14, %ymm15, %ymm15		/* right face value */

	/* ---- left face: weights 0.3 c1, 0.6 c2, 0.1 c3 ---- */
	vmulpd	kW3(%rip), %ymm11, %ymm8	/* 0.3 c1 */
	vmulpd	kW1(%rip), %ymm13, %ymm10	/* 0.1 c3 */
	vaddpd	%ymm9, %ymm8, %ymm14
	vaddpd	%ymm10, %ymm14, %ymm14		/* sum of weights */

	/* 6*m1 = -s0 + 5s1 + 2s2 */
	vmulpd	kFIVE(%rip), %ymm1, %ymm5
	vmulpd	kTWO(%rip), %ymm2, %ymm6
	vaddpd	%ymm6, %ymm5, %ymm5
	vsubpd	%ymm0, %ymm5, %ymm5
	vmulpd	%ymm8, %ymm5, %ymm13
	/* 6*m2 = 2s1 + 5s2 - s3 */
	vmulpd	kTWO(%rip), %ymm1, %ymm5
	vmulpd	kFIVE(%rip), %ymm2, %ymm6
	vaddpd	%ymm6, %ymm5, %ymm5
	vsubpd	%ymm3, %ymm5, %ymm5
	vmulpd	%ymm9, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm13, %ymm13
	/* 6*m3 = 11s2 - 7s3 + 2s4 */
	vmulpd	kELEVEN(%rip), %ymm2, %ymm5
	vmulpd	kTWO(%rip), %ymm4, %ymm6
	vaddpd	%ymm6, %ymm5, %ymm5
	vmulpd	kSEVEN(%rip), %ymm3, %ymm6
	vsubpd	%ymm6, %ymm5, %ymm5
	vmulpd	%ymm10, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm13, %ymm13

	vmulpd	kSIXTH(%rip), %ymm13, %ymm13
	vdivpd	%ymm14, %ymm13, %ymm13		/* left face value */

	/* ---- flattening: face = f*face + (1-f)*s2 ---- */
	vbroadcastsd (%rdx), %ymm6		/* f */
	vmovapd	kONE(%rip), %ymm7
	vsubpd	%ymm6, %ymm7, %ymm7		/* 1 - f */
	vmulpd	%ymm6, %ymm15, %ymm15
	vmulpd	%ymm6, %ymm13, %ymm13
	vmulpd	%ymm7, %ymm2, %ymm8		/* (1-f)*s2 */
	vaddpd	%ymm8, %ymm15, %ymm15
	vaddpd	%ymm8, %ymm13, %ymm13

	/* ---- if (right-s2)*(s2-left) <= 0 -> both = s2 ---- */
	vsubpd	%ymm2, %ymm15, %ymm5
	vsubpd	%ymm13, %ymm2, %ymm6
	vmulpd	%ymm6, %ymm5, %ymm5
	vxorpd	%ymm6, %ymm6, %ymm6
	vcmppd	$2, %ymm6, %ymm5, %ymm5		/* prod <= 0 */
	vblendvpd %ymm5, %ymm2, %ymm15, %ymm15
	vblendvpd %ymm5, %ymm2, %ymm13, %ymm13

	vmovupd	%ymm13, \off(%rcx)		/* qm */
	vmovupd	%ymm15, \off(%r8)		/* qp */
	.endm

/* ---------------------------------------------------------------------
 * void spark_weno(long n, const double *q, const double *flat,
 *                 double smalldens, double smallpres,
 *                 double *qm, double *qp)
 *  rdi=n  rsi=q  rdx=flat  rcx=qm  r8=qp  xmm0=smalldens  xmm1=smallpres
 * -------------------------------------------------------------------*/
spark_weno:
	testq	%rdi, %rdi
	jle	.Ldone

	/* keep the floors in the red zone (leaf function) */
	vmovsd	%xmm0, -8(%rsp)
	vmovsd	%xmm1, -16(%rsp)

	.p2align 4
.Lcell:
	WENOGRP	0				/* variables 0..3 */
	WENOGRP	24				/* variables 3..6 */

	/* density floor (variable 0) */
	vmovsd	-8(%rsp), %xmm0
	vmaxsd	(%rcx), %xmm0, %xmm2
	vmovsd	%xmm2, (%rcx)
	vmaxsd	(%r8), %xmm0, %xmm2
	vmovsd	%xmm2, (%r8)
	/* pressure floor (variable 4) */
	vmovsd	-16(%rsp), %xmm1
	vmaxsd	32(%rcx), %xmm1, %xmm2
	vmovsd	%xmm2, 32(%rcx)
	vmaxsd	32(%r8), %xmm1, %xmm2
	vmovsd	%xmm2, 32(%r8)

	addq	$56, %rsi
	addq	$8, %rdx
	addq	$56, %rcx
	addq	$56, %r8
	decq	%rdi
	jnz	.Lcell

.Ldone:
	vzeroupper
	ret
	.size	spark_weno, .-spark_weno

/* ------------------------- constants ------------------------------- */
	.section .rodata
	.p2align 5
kTWO:	.double 2.0, 2.0, 2.0, 2.0
	.p2align 5
kTHREE:	.double 3.0, 3.0, 3.0, 3.0
	.p2align 5
kFOUR:	.double 4.0, 4.0, 4.0, 4.0
	.p2align 5
kFIVE:	.double 5.0, 5.0, 5.0, 5.0
	.p2align 5
kSEVEN:	.double 7.0, 7.0, 7.0, 7.0
	.p2align 5
kELEVEN:.double 11.0, 11.0, 11.0, 11.0
	.p2align 5
kONE:	.double 1.0, 1.0, 1.0, 1.0
	.p2align 5
kQUART:	.double 0.25, 0.25, 0.25, 0.25
	.p2align 5
k1312:	/* 13.0/12.0 */
	.quad	0x3FF1555555555555, 0x3FF1555555555555
	.quad	0x3FF1555555555555, 0x3FF1555555555555
	.p2align 5
kSIXTH:	/* 1.0/6.0 */
	.quad	0x3FC5555555555555, 0x3FC5555555555555
	.quad	0x3FC5555555555555, 0x3FC5555555555555
	.p2align 5
kW1:	/* 0.1 */
	.quad	0x3FB999999999999A, 0x3FB999999999999A
	.quad	0x3FB999999999999A, 0x3FB999999999999A
	.p2align 5
kW3:	/* 0.3 */
	.quad	0x3FD3333333333333, 0x3FD3333333333333
	.quad	0x3FD3333333333333, 0x3FD3333333333333
	.p2align 5
kW6:	/* 0.6 */
	.quad	0x3FE3333333333333, 0x3FE3333333333333
	.quad	0x3FE3333333333333, 0x3FE3333333333333
	.p2align 5
kEPS:	.double 1e-36, 1e-36, 1e-36, 1e-36
	.p2align 5
kABS:	.quad	0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
	.quad	0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF

	.section .note.GNU-stack,"",@progbits

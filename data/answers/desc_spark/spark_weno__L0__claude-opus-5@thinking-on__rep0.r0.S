/* spark_weno: WENO reconstruction, AVX (no AVX-512, no FMA)
 *
 * void spark_weno(long n, const double *q, const double *flat,
 *                 double smalldens, double smallpres,
 *                 double *qm, double *qp)
 *   rdi = n, rsi = q, rdx = flat, xmm0 = smalldens, xmm1 = smallpres,
 *   rcx = qm, r8 = qp
 *
 * Register use inside the kernel macro:
 *   ymm0..ymm4 : s0..s4      ymm5 : f        ymm6 : 1-f
 *   ymm8..ymm10: b1,b2,b3    ymm7 : tau / up ymm11..ymm15 : temporaries
 */

	.text
	.globl	spark_weno
	.type	spark_weno, @function

/* ------------------------------------------------------------------ */
/* One 4-lane pass over variables [off/8 .. off/8+3] of the cell at   */
/* q + 56*i (rsi), writing qp (r8) and qm (rcx).                      */
/* ------------------------------------------------------------------ */
.macro	WENO4 off
	/* --- stencil loads: s0..s4 are consecutive 7-double blocks --- */
	vmovupd	\off+0(%rsi), %ymm0
	vmovupd	\off+56(%rsi), %ymm1
	vmovupd	\off+112(%rsi), %ymm2
	vmovupd	\off+168(%rsi), %ymm3
	vmovupd	\off+224(%rsi), %ymm4

	/* --- b1 = 13/12*t*t + 1/4*u*u, t=s0-2s1+s2, u=s0-4s1+3s2 --- */
	vmulpd	c2(%rip), %ymm1, %ymm7
	vsubpd	%ymm7, %ymm0, %ymm7
	vaddpd	%ymm2, %ymm7, %ymm7
	vmulpd	%ymm7, %ymm7, %ymm7
	vmulpd	c13_12(%rip), %ymm7, %ymm7
	vmulpd	c4(%rip), %ymm1, %ymm13
	vsubpd	%ymm13, %ymm0, %ymm13
	vmulpd	c3(%rip), %ymm2, %ymm14
	vaddpd	%ymm14, %ymm13, %ymm13
	vmulpd	%ymm13, %ymm13, %ymm13
	vmulpd	c025(%rip), %ymm13, %ymm13
	vaddpd	%ymm13, %ymm7, %ymm8

	/* --- b2: t=s1-2s2+s3, u=s1-s3 --- */
	vmulpd	c2(%rip), %ymm2, %ymm7
	vsubpd	%ymm7, %ymm1, %ymm7
	vaddpd	%ymm3, %ymm7, %ymm7
	vmulpd	%ymm7, %ymm7, %ymm7
	vmulpd	c13_12(%rip), %ymm7, %ymm7
	vsubpd	%ymm3, %ymm1, %ymm13
	vmulpd	%ymm13, %ymm13, %ymm13
	vmulpd	c025(%rip), %ymm13, %ymm13
	vaddpd	%ymm13, %ymm7, %ymm9

	/* --- b3: t=s2-2s3+s4, u=3s2-4s3+s4 --- */
	vmulpd	c2(%rip), %ymm3, %ymm7
	vsubpd	%ymm7, %ymm2, %ymm7
	vaddpd	%ymm4, %ymm7, %ymm7
	vmulpd	%ymm7, %ymm7, %ymm7
	vmulpd	c13_12(%rip), %ymm7, %ymm7
	vmulpd	c3(%rip), %ymm2, %ymm13
	vmulpd	c4(%rip), %ymm3, %ymm14
	vsubpd	%ymm14, %ymm13, %ymm13
	vaddpd	%ymm4, %ymm13, %ymm13
	vmulpd	%ymm13, %ymm13, %ymm13
	vmulpd	c025(%rip), %ymm13, %ymm13
	vaddpd	%ymm13, %ymm7, %ymm10

	/* --- tau = |b1-b3| ;  bk = 1 + tau/(bk+1e-36) --- */
	vsubpd	%ymm10, %ymm8, %ymm7
	vandpd	cabs(%rip), %ymm7, %ymm7

	vaddpd	ceps(%rip), %ymm8, %ymm13
	vdivpd	%ymm13, %ymm7, %ymm13
	vaddpd	c1(%rip), %ymm13, %ymm8
	vaddpd	ceps(%rip), %ymm9, %ymm13
	vdivpd	%ymm13, %ymm7, %ymm13
	vaddpd	c1(%rip), %ymm13, %ymm9
	vaddpd	ceps(%rip), %ymm10, %ymm13
	vdivpd	%ymm13, %ymm7, %ymm13
	vaddpd	c1(%rip), %ymm13, %ymm10

	/* ================= up (right face) ================= */
	vmulpd	c01(%rip), %ymm8, %ymm13	/* a1 = 0.1*b1 */
	vmulpd	c06(%rip), %ymm9, %ymm14	/* a2 = 0.6*b2 */
	vmulpd	c03(%rip), %ymm10, %ymm15	/* a3 = 0.3*b3 */
	vaddpd	%ymm14, %ymm13, %ymm12
	vaddpd	%ymm15, %ymm12, %ymm12
	vmovapd	c1(%rip), %ymm11
	vdivpd	%ymm12, %ymm11, %ymm12		/* inv = 1/(a1+a2+a3) */
	vmulpd	%ymm12, %ymm13, %ymm13
	vmulpd	%ymm12, %ymm14, %ymm14
	vmulpd	%ymm12, %ymm15, %ymm15
	/* P1 = 2/6 s0 - 7/6 s1 + 11/6 s2 */
	vmulpd	c2_6(%rip), %ymm0, %ymm11
	vmulpd	cm7_6(%rip), %ymm1, %ymm12
	vaddpd	%ymm12, %ymm11, %ymm11
	vmulpd	c11_6(%rip), %ymm2, %ymm12
	vaddpd	%ymm12, %ymm11, %ymm11
	vmulpd	%ymm11, %ymm13, %ymm13
	/* P2 = -1/6 s1 + 5/6 s2 + 2/6 s3 */
	vmulpd	cm1_6(%rip), %ymm1, %ymm11
	vmulpd	c5_6(%rip), %ymm2, %ymm12
	vaddpd	%ymm12, %ymm11, %ymm11
	vmulpd	c2_6(%rip), %ymm3, %ymm12
	vaddpd	%ymm12, %ymm11, %ymm11
	vmulpd	%ymm11, %ymm14, %ymm14
	/* P3 = 2/6 s2 + 5/6 s3 - 1/6 s4 */
	vmulpd	c2_6(%rip), %ymm2, %ymm11
	vmulpd	c5_6(%rip), %ymm3, %ymm12
	vaddpd	%ymm12, %ymm11, %ymm11
	vmulpd	cm1_6(%rip), %ymm4, %ymm12
	vaddpd	%ymm12, %ymm11, %ymm11
	vmulpd	%ymm11, %ymm15, %ymm15
	vaddpd	%ymm14, %ymm13, %ymm7
	vaddpd	%ymm15, %ymm7, %ymm7
	vmulpd	%ymm5, %ymm7, %ymm7		/* f*up */
	vmulpd	%ymm6, %ymm2, %ymm11		/* (1-f)*s2 */
	vaddpd	%ymm11, %ymm7, %ymm7		/* up */

	/* ================= um (left face) ================= */
	vmulpd	c03(%rip), %ymm8, %ymm13	/* a1 = 0.3*b1 */
	vmulpd	c06(%rip), %ymm9, %ymm14	/* a2 = 0.6*b2 */
	vmulpd	c01(%rip), %ymm10, %ymm15	/* a3 = 0.1*b3 */
	vaddpd	%ymm14, %ymm13, %ymm12
	vaddpd	%ymm15, %ymm12, %ymm12
	vmovapd	c1(%rip), %ymm11
	vdivpd	%ymm12, %ymm11, %ymm12		/* inv */
	vmulpd	%ymm12, %ymm13, %ymm13
	vmulpd	%ymm12, %ymm14, %ymm14
	vmulpd	%ymm12, %ymm15, %ymm15
	/* M1 = -1/6 s0 + 5/6 s1 + 2/6 s2 */
	vmulpd	cm1_6(%rip), %ymm0, %ymm11
	vmulpd	c5_6(%rip), %ymm1, %ymm12
	vaddpd	%ymm12, %ymm11, %ymm11
	vmulpd	c2_6(%rip), %ymm2, %ymm12
	vaddpd	%ymm12, %ymm11, %ymm11
	vmulpd	%ymm11, %ymm13, %ymm13
	/* M2 = 2/6 s1 + 5/6 s2 - 1/6 s3 */
	vmulpd	c2_6(%rip), %ymm1, %ymm11
	vmulpd	c5_6(%rip), %ymm2, %ymm12
	vaddpd	%ymm12, %ymm11, %ymm11
	vmulpd	cm1_6(%rip), %ymm3, %ymm12
	vaddpd	%ymm12, %ymm11, %ymm11
	vmulpd	%ymm11, %ymm14, %ymm14
	/* M3 = 11/6 s2 - 7/6 s3 + 2/6 s4 */
	vmulpd	c11_6(%rip), %ymm2, %ymm11
	vmulpd	cm7_6(%rip), %ymm3, %ymm12
	vaddpd	%ymm12, %ymm11, %ymm11
	vmulpd	c2_6(%rip), %ymm4, %ymm12
	vaddpd	%ymm12, %ymm11, %ymm11
	vmulpd	%ymm11, %ymm15, %ymm15
	vaddpd	%ymm14, %ymm13, %ymm13
	vaddpd	%ymm15, %ymm13, %ymm13
	vmulpd	%ymm5, %ymm13, %ymm13		/* f*um */
	vmulpd	%ymm6, %ymm2, %ymm11		/* (1-f)*s2 */
	vaddpd	%ymm11, %ymm13, %ymm13		/* um */

	/* --- if ((up-s2)*(s2-um) <= 0) { up = um = s2; } --- */
	vsubpd	%ymm2, %ymm7, %ymm14
	vsubpd	%ymm13, %ymm2, %ymm15
	vmulpd	%ymm15, %ymm14, %ymm14
	vxorpd	%ymm15, %ymm15, %ymm15
	vcmppd	$0x12, %ymm15, %ymm14, %ymm14	/* LE_OQ: prod <= 0 */
	vblendvpd %ymm14, %ymm2, %ymm7, %ymm7
	vblendvpd %ymm14, %ymm2, %ymm13, %ymm13

	vmovupd	%ymm7, \off+0(%r8)		/* qp[7i+..] */
	vmovupd	%ymm13, \off+0(%rcx)		/* qm[7i+..] */
.endm

/* ------------------------------------------------------------------ */
spark_weno:
	testq	%rdi, %rdi
	jle	.Ldone

	/* stash smalldens / smallpres in the red zone (leaf function) */
	vmovsd	%xmm0, -8(%rsp)
	vmovsd	%xmm1, -16(%rsp)

	.p2align 4
.Lloop:
	vbroadcastsd (%rdx), %ymm5		/* f = flat[i] */
	vmovapd	c1(%rip), %ymm6
	vsubpd	%ymm5, %ymm6, %ymm6		/* 1 - f */

	WENO4	0				/* variables 0..3 */
	WENO4	24				/* variables 3..6 */

	/* floors on density and pressure */
	vmovsd	-8(%rsp), %xmm0			/* smalldens */
	vmaxsd	(%r8), %xmm0, %xmm2
	vmovsd	%xmm2, (%r8)
	vmaxsd	(%rcx), %xmm0, %xmm2
	vmovsd	%xmm2, (%rcx)
	vmovsd	-16(%rsp), %xmm0		/* smallpres */
	vmaxsd	32(%r8), %xmm0, %xmm2
	vmovsd	%xmm2, 32(%r8)
	vmaxsd	32(%rcx), %xmm0, %xmm2
	vmovsd	%xmm2, 32(%rcx)

	addq	$56, %rsi			/* q   += 7 */
	addq	$8, %rdx			/* flat+= 1 */
	addq	$56, %rcx			/* qm  += 7 */
	addq	$56, %r8			/* qp  += 7 */
	decq	%rdi
	jne	.Lloop

.Ldone:
	vzeroupper
	ret
	.size	spark_weno, .-spark_weno

/* ------------------------------------------------------------------ */
/* Exact IEEE-754 bit patterns of the folded constants, broadcast x4. */
/* ------------------------------------------------------------------ */
	.section .rodata
	.p2align 5
c1:	.quad	0x3FF0000000000000, 0x3FF0000000000000
	.quad	0x3FF0000000000000, 0x3FF0000000000000
	.p2align 5
c2:	.quad	0x4000000000000000, 0x4000000000000000
	.quad	0x4000000000000000, 0x4000000000000000
	.p2align 5
c3:	.quad	0x4008000000000000, 0x4008000000000000
	.quad	0x4008000000000000, 0x4008000000000000
	.p2align 5
c4:	.quad	0x4010000000000000, 0x4010000000000000
	.quad	0x4010000000000000, 0x4010000000000000
	.p2align 5
c025:	.quad	0x3FD0000000000000, 0x3FD0000000000000	/* 0.25 */
	.quad	0x3FD0000000000000, 0x3FD0000000000000
	.p2align 5
c13_12:	.quad	0x3FF1555555555555, 0x3FF1555555555555	/* 13.0/12.0 */
	.quad	0x3FF1555555555555, 0x3FF1555555555555
	.p2align 5
ceps:	.quad	0x38754484932D2E72, 0x38754484932D2E72	/* 1e-36 */
	.quad	0x38754484932D2E72, 0x38754484932D2E72
	.p2align 5
c01:	.quad	0x3FB999999999999A, 0x3FB999999999999A	/* 0.1 */
	.quad	0x3FB999999999999A, 0x3FB999999999999A
	.p2align 5
c03:	.quad	0x3FD3333333333333, 0x3FD3333333333333	/* 0.3 */
	.quad	0x3FD3333333333333, 0x3FD3333333333333
	.p2align 5
c06:	.quad	0x3FE3333333333333, 0x3FE3333333333333	/* 0.6 */
	.quad	0x3FE3333333333333, 0x3FE3333333333333
	.p2align 5
c2_6:	.quad	0x3FD5555555555555, 0x3FD5555555555555	/*  2.0/6.0 */
	.quad	0x3FD5555555555555, 0x3FD5555555555555
	.p2align 5
c5_6:	.quad	0x3FEAAAAAAAAAAAAB, 0x3FEAAAAAAAAAAAAB	/*  5.0/6.0 */
	.quad	0x3FEAAAAAAAAAAAAB, 0x3FEAAAAAAAAAAAAB
	.p2align 5
c11_6:	.quad	0x3FFD555555555555, 0x3FFD555555555555	/* 11.0/6.0 */
	.quad	0x3FFD555555555555, 0x3FFD555555555555
	.p2align 5
cm1_6:	.quad	0xBFC5555555555555, 0xBFC5555555555555	/* -1.0/6.0 */
	.quad	0xBFC5555555555555, 0xBFC5555555555555
	.p2align 5
cm7_6:	.quad	0xBFF2AAAAAAAAAAAB, 0xBFF2AAAAAAAAAAAB	/* -7.0/6.0 */
	.quad	0xBFF2AAAAAAAAAAAB, 0xBFF2AAAAAAAAAAAB
	.p2align 5
cabs:	.quad	0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
	.quad	0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF

	.section .note.GNU-stack,"",@progbits

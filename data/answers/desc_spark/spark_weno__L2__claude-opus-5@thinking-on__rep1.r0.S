/* spark_weno: WENO-Z reconstruction (x86-64, AVX/AVX2, System V ABI)
 *
 * void spark_weno(long n, const double *q, const double *flat,
 *                 double smalldens, double smallpres,
 *                 double *qm, double *qp)
 *
 * rdi = n, rsi = q, rdx = flat, xmm0 = smalldens, xmm1 = smallpres,
 * rcx = qm, r8 = qp
 *
 * The 7 variables of one cell are contiguous in memory, so each cell is
 * handled with two overlapping 4-wide ymm groups: lanes v=0..3 (byte
 * offset 0) and lanes v=3..6 (byte offset 24).  Lane v=3 is computed
 * twice with identical results, so the overlapping stores are harmless.
 *
 * Per-group register usage:
 *   ymm0..ymm4 : q_{i-2}, q_{i-1}, q_i, q_{i+1}, q_{i+2}
 *   ymm5..ymm13: temporaries (betas, tau5, weights, polynomials)
 *   ymm14      : flat_i (broadcast)
 *   ymm15      : 1 - flat_i (broadcast)
 *   0(%rsp)    : [smalldens, -inf, -inf, -inf]   (clamp for lanes 0..3)
 *   32(%rsp)   : [-inf, smallpres, -inf, -inf]   (clamp for lanes 3..6)
 */

	.text
	.globl	spark_weno
	.type	spark_weno, @function

/* ---------------------------------------------------------------- */
/* one 4-lane group: \off = byte offset inside the cell,            */
/*                   \clamp = byte offset of clamp vector on stack  */
/* ---------------------------------------------------------------- */
	.macro	WENOBLK off, clamp
	/* load the five stencil cells */
	vmovupd	\off+0(%rsi), %ymm0		/* a = q_{i-2} */
	vmovupd	\off+56(%rsi), %ymm1		/* b = q_{i-1} */
	vmovupd	\off+112(%rsi), %ymm2		/* c = q_i     */
	vmovupd	\off+168(%rsi), %ymm3		/* d = q_{i+1} */
	vmovupd	\off+224(%rsi), %ymm4		/* e = q_{i+2} */

	/* beta1 = 13/12 (a-2b+c)^2 + 1/4 (a-4b+3c)^2  -> ymm5 */
	vaddpd	%ymm1, %ymm1, %ymm9		/* 2b */
	vsubpd	%ymm9, %ymm0, %ymm5		/* a-2b */
	vaddpd	%ymm2, %ymm5, %ymm5		/* a-2b+c */
	vmulpd	%ymm5, %ymm5, %ymm5
	vmulpd	.Lc13_12(%rip), %ymm5, %ymm5
	vaddpd	%ymm9, %ymm9, %ymm9		/* 4b */
	vsubpd	%ymm9, %ymm0, %ymm10		/* a-4b */
	vmulpd	.Lc3(%rip), %ymm2, %ymm9	/* 3c */
	vaddpd	%ymm9, %ymm10, %ymm10		/* a-4b+3c */
	vmulpd	%ymm10, %ymm10, %ymm10
	vmulpd	.Lcqtr(%rip), %ymm10, %ymm10
	vaddpd	%ymm10, %ymm5, %ymm5		/* beta1 */

	/* beta2 = 13/12 (b-2c+d)^2 + 1/4 (b-d)^2  -> ymm6 */
	vaddpd	%ymm2, %ymm2, %ymm9		/* 2c */
	vsubpd	%ymm9, %ymm1, %ymm6		/* b-2c */
	vaddpd	%ymm3, %ymm6, %ymm6		/* b-2c+d */
	vmulpd	%ymm6, %ymm6, %ymm6
	vmulpd	.Lc13_12(%rip), %ymm6, %ymm6
	vsubpd	%ymm3, %ymm1, %ymm10		/* b-d */
	vmulpd	%ymm10, %ymm10, %ymm10
	vmulpd	.Lcqtr(%rip), %ymm10, %ymm10
	vaddpd	%ymm10, %ymm6, %ymm6		/* beta2 */

	/* beta3 = 13/12 (c-2d+e)^2 + 1/4 (3c-4d+e)^2  -> ymm7 */
	vaddpd	%ymm3, %ymm3, %ymm9		/* 2d */
	vsubpd	%ymm9, %ymm2, %ymm7		/* c-2d */
	vaddpd	%ymm4, %ymm7, %ymm7		/* c-2d+e */
	vmulpd	%ymm7, %ymm7, %ymm7
	vmulpd	.Lc13_12(%rip), %ymm7, %ymm7
	vaddpd	%ymm9, %ymm9, %ymm9		/* 4d */
	vmulpd	.Lc3(%rip), %ymm2, %ymm10	/* 3c */
	vsubpd	%ymm9, %ymm10, %ymm10		/* 3c-4d */
	vaddpd	%ymm4, %ymm10, %ymm10		/* 3c-4d+e */
	vmulpd	%ymm10, %ymm10, %ymm10
	vmulpd	.Lcqtr(%rip), %ymm10, %ymm10
	vaddpd	%ymm10, %ymm7, %ymm7		/* beta3 */

	/* tau5 = |beta1 - beta3|  -> ymm8 */
	vsubpd	%ymm7, %ymm5, %ymm8
	vandpd	.Labs(%rip), %ymm8, %ymm8

	/* t_k = 1 + tau5/(beta_k + eps) */
	vaddpd	.Leps(%rip), %ymm5, %ymm5
	vdivpd	%ymm5, %ymm8, %ymm5
	vaddpd	.Lone(%rip), %ymm5, %ymm5	/* t1 */
	vaddpd	.Leps(%rip), %ymm6, %ymm6
	vdivpd	%ymm6, %ymm8, %ymm6
	vaddpd	.Lone(%rip), %ymm6, %ymm6	/* t2 */
	vaddpd	.Leps(%rip), %ymm7, %ymm7
	vdivpd	%ymm7, %ymm8, %ymm7
	vaddpd	.Lone(%rip), %ymm7, %ymm7	/* t3 */

	/* alphas: plus (0.1,0.6,0.3), minus (0.3,0.6,0.1) */
	vmulpd	.Lg01(%rip), %ymm5, %ymm8	/* ap1 */
	vmulpd	.Lg06(%rip), %ymm6, %ymm9	/* ap2 = am2 */
	vmulpd	.Lg03(%rip), %ymm7, %ymm10	/* ap3 */
	vmulpd	.Lg03(%rip), %ymm5, %ymm11	/* am1 */
	vmulpd	.Lg01(%rip), %ymm7, %ymm12	/* am3 */

	/* denominators */
	vaddpd	%ymm9, %ymm8, %ymm5
	vaddpd	%ymm10, %ymm5, %ymm5		/* denp */
	vaddpd	%ymm9, %ymm11, %ymm6
	vaddpd	%ymm12, %ymm6, %ymm6		/* denm */

	/* omegas */
	vdivpd	%ymm5, %ymm8, %ymm8		/* w1p */
	vdivpd	%ymm5, %ymm10, %ymm10		/* w3p */
	vdivpd	%ymm5, %ymm9, %ymm13		/* w2p */
	vdivpd	%ymm6, %ymm11, %ymm11		/* w1m */
	vdivpd	%ymm6, %ymm12, %ymm12		/* w3m */
	vdivpd	%ymm6, %ymm9, %ymm9		/* w2m */

	/* ---- right face ---- */
	/* P1 = 1/3 a - 7/6 b + 11/6 c */
	vmulpd	.Lthird(%rip), %ymm0, %ymm7
	vmulpd	.Lc7_6(%rip), %ymm1, %ymm5
	vsubpd	%ymm5, %ymm7, %ymm7
	vmulpd	.Lc11_6(%rip), %ymm2, %ymm5
	vaddpd	%ymm5, %ymm7, %ymm7
	vmulpd	%ymm7, %ymm8, %ymm6		/* acc = w1p*P1 */
	/* P2 = -1/6 b + 5/6 c + 1/3 d */
	vmulpd	.Lc5_6(%rip), %ymm2, %ymm7
	vmulpd	.Lsixth(%rip), %ymm1, %ymm5
	vsubpd	%ymm5, %ymm7, %ymm7
	vmulpd	.Lthird(%rip), %ymm3, %ymm5
	vaddpd	%ymm5, %ymm7, %ymm7
	vmulpd	%ymm7, %ymm13, %ymm7
	vaddpd	%ymm7, %ymm6, %ymm6
	/* P3 = 1/3 c + 5/6 d - 1/6 e */
	vmulpd	.Lthird(%rip), %ymm2, %ymm7
	vmulpd	.Lc5_6(%rip), %ymm3, %ymm5
	vaddpd	%ymm5, %ymm7, %ymm7
	vmulpd	.Lsixth(%rip), %ymm4, %ymm5
	vsubpd	%ymm5, %ymm7, %ymm7
	vmulpd	%ymm7, %ymm10, %ymm7
	vaddpd	%ymm7, %ymm6, %ymm6		/* sum omega_k P_k */
	vmulpd	%ymm14, %ymm6, %ymm6		/* f * sum */
	vmulpd	%ymm15, %ymm2, %ymm8		/* (1-f) * q_i */
	vaddpd	%ymm8, %ymm6, %ymm6		/* u+ */

	/* ---- left face ---- */
	/* M1 = -1/6 a + 5/6 b + 1/3 c */
	vmulpd	.Lc5_6(%rip), %ymm1, %ymm7
	vmulpd	.Lsixth(%rip), %ymm0, %ymm5
	vsubpd	%ymm5, %ymm7, %ymm7
	vmulpd	.Lthird(%rip), %ymm2, %ymm5
	vaddpd	%ymm5, %ymm7, %ymm7
	vmulpd	%ymm7, %ymm11, %ymm10		/* acc = w1m*M1 */
	/* M2 = 1/3 b + 5/6 c - 1/6 d */
	vmulpd	.Lthird(%rip), %ymm1, %ymm7
	vmulpd	.Lc5_6(%rip), %ymm2, %ymm5
	vaddpd	%ymm5, %ymm7, %ymm7
	vmulpd	.Lsixth(%rip), %ymm3, %ymm5
	vsubpd	%ymm5, %ymm7, %ymm7
	vmulpd	%ymm7, %ymm9, %ymm7
	vaddpd	%ymm7, %ymm10, %ymm10
	/* M3 = 11/6 c - 7/6 d + 1/3 e */
	vmulpd	.Lc11_6(%rip), %ymm2, %ymm7
	vmulpd	.Lc7_6(%rip), %ymm3, %ymm5
	vsubpd	%ymm5, %ymm7, %ymm7
	vmulpd	.Lthird(%rip), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm7, %ymm7
	vmulpd	%ymm7, %ymm12, %ymm7
	vaddpd	%ymm7, %ymm10, %ymm10		/* sum omega_k M_k */
	vmulpd	%ymm14, %ymm10, %ymm10		/* f * sum */
	vaddpd	%ymm8, %ymm10, %ymm10		/* u- */

	/* if (u+ - q_i)*(q_i - u-) <= 0 then u+ = u- = q_i */
	vsubpd	%ymm2, %ymm6, %ymm5
	vsubpd	%ymm10, %ymm2, %ymm7
	vmulpd	%ymm7, %ymm5, %ymm5
	vxorpd	%ymm7, %ymm7, %ymm7
	vcmppd	$18, %ymm7, %ymm5, %ymm5	/* mask = (prod <= 0) */
	vblendvpd %ymm5, %ymm2, %ymm6, %ymm6
	vblendvpd %ymm5, %ymm2, %ymm10, %ymm10

	/* floors on density / pressure lanes, then store */
	vmaxpd	\clamp(%rsp), %ymm6, %ymm6
	vmaxpd	\clamp(%rsp), %ymm10, %ymm10
	vmovupd	%ymm6, \off(%r8)		/* qp */
	vmovupd	%ymm10, \off(%rcx)		/* qm */
	.endm

/* ---------------------------------------------------------------- */
spark_weno:
	testq	%rdi, %rdi
	jle	.Lret

	subq	$64, %rsp

	/* build the two clamp vectors on the stack */
	vbroadcastsd .Lninf(%rip), %ymm2
	vmovupd	%ymm2, (%rsp)
	vmovupd	%ymm2, 32(%rsp)
	vmovsd	%xmm0, (%rsp)			/* lane v=0 : smalldens */
	vmovsd	%xmm1, 40(%rsp)			/* lane v=4 : smallpres */

.Lloop:
	vbroadcastsd (%rdx), %ymm14		/* f      */
	vmovupd	.Lone(%rip), %ymm15
	vsubpd	%ymm14, %ymm15, %ymm15		/* 1 - f  */

	WENOBLK	0, 0				/* variables 0..3 */
	WENOBLK	24, 32				/* variables 3..6 */

	addq	$56, %rsi
	addq	$56, %rcx
	addq	$56, %r8
	addq	$8, %rdx
	decq	%rdi
	jnz	.Lloop

	addq	$64, %rsp
.Lret:
	vzeroupper
	ret
	.size	spark_weno, .-spark_weno

/* ---------------------------------------------------------------- */
	.section .rodata
	.p2align 5
.Lc13_12:				/* 13/12 */
	.quad	0x3FF1555555555555, 0x3FF1555555555555
	.quad	0x3FF1555555555555, 0x3FF1555555555555
.Lcqtr:					/* 1/4 */
	.quad	0x3FD0000000000000, 0x3FD0000000000000
	.quad	0x3FD0000000000000, 0x3FD0000000000000
.Lc3:					/* 3.0 */
	.quad	0x4008000000000000, 0x4008000000000000
	.quad	0x4008000000000000, 0x4008000000000000
.Lone:					/* 1.0 */
	.quad	0x3FF0000000000000, 0x3FF0000000000000
	.quad	0x3FF0000000000000, 0x3FF0000000000000
.Leps:					/* 1e-36 */
	.quad	0x38754484932D2E72, 0x38754484932D2E72
	.quad	0x38754484932D2E72, 0x38754484932D2E72
.Labs:					/* fabs mask */
	.quad	0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
	.quad	0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
.Lg01:					/* 0.1 */
	.quad	0x3FB999999999999A, 0x3FB999999999999A
	.quad	0x3FB999999999999A, 0x3FB999999999999A
.Lg06:					/* 0.6 */
	.quad	0x3FE3333333333333, 0x3FE3333333333333
	.quad	0x3FE3333333333333, 0x3FE3333333333333
.Lg03:					/* 0.3 */
	.quad	0x3FD3333333333333, 0x3FD3333333333333
	.quad	0x3FD3333333333333, 0x3FD3333333333333
.Lthird:				/* 1/3 */
	.quad	0x3FD5555555555555, 0x3FD5555555555555
	.quad	0x3FD5555555555555, 0x3FD5555555555555
.Lsixth:				/* 1/6 */
	.quad	0x3FC5555555555555, 0x3FC5555555555555
	.quad	0x3FC5555555555555, 0x3FC5555555555555
.Lc5_6:					/* 5/6 */
	.quad	0x3FEAAAAAAAAAAAAB, 0x3FEAAAAAAAAAAAAB
	.quad	0x3FEAAAAAAAAAAAAB, 0x3FEAAAAAAAAAAAAB
.Lc7_6:					/* 7/6 */
	.quad	0x3FF2AAAAAAAAAAAB, 0x3FF2AAAAAAAAAAAB
	.quad	0x3FF2AAAAAAAAAAAB, 0x3FF2AAAAAAAAAAAB
.Lc11_6:				/* 11/6 */
	.quad	0x3FFD555555555555, 0x3FFD555555555555
	.quad	0x3FFD555555555555, 0x3FFD555555555555
.Lninf:					/* -infinity */
	.quad	0xFFF0000000000000

	.section .note.GNU-stack,"",@progbits

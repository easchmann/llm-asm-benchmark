/* spark_weno: WENO-Z reconstruction, 7 variables per cell.
 *
 * void spark_weno(long n, const double *q, const double *flat,
 *                 double smalldens, double smallpres,
 *                 double *qm, double *qp)
 *
 * SysV: rdi=n, rsi=q, rdx=flat, xmm0=smalldens, xmm1=smallpres,
 *       rcx=qm, r8=qp
 *
 * The 7 variables of a cell are processed with two overlapping 256-bit
 * lanes: variables 0..3 (byte offset 0) and variables 3..6 (byte offset
 * 24).  Variable 3 is computed twice with identical inputs, so the
 * duplicated store is consistent.
 *
 * q layout: value v of cell i is q[7*(i+2)+v], i.e. for cell i the five
 * stencil cells i-2..i+2 live at byte offsets 0,56,112,168,224 from
 * q + 56*i.
 *
 * Register use inside one lane:
 *   ymm0..ymm4 : q_{i-2}, q_{i-1}, q_i, q_{i+1}, q_{i+2}
 *   ymm5..ymm7 : beta1..beta3, then t_k = 1 + tau5/(beta_k+eps)
 *   ymm8..ymm13: scratch (alphas/omegas, polynomials, accumulator)
 *   ymm14      : (1-f)*q_i
 *   ymm15      : f (flatness of this cell)
 *   64(%rsp)   : spill slot for u+
 *   0(%rsp)    : [smalldens,-inf,-inf,-inf]   (lane 0 floor)
 *   32(%rsp)   : [-inf,smallpres,-inf,-inf]   (lane 1 floor)
 */

	.text

	.macro	WHALF off, bnd
	/* ---- load stencil ---- */
	vmovupd	\off+0(%rsi), %ymm0
	vmovupd	\off+56(%rsi), %ymm1
	vmovupd	\off+112(%rsi), %ymm2
	vmovupd	\off+168(%rsi), %ymm3
	vmovupd	\off+224(%rsi), %ymm4

	/* ---- omfc = (1-f)*q_i ---- */
	vmovapd	CONE(%rip), %ymm14
	vsubpd	%ymm15, %ymm14, %ymm14
	vmulpd	%ymm2, %ymm14, %ymm14

	/* ---- beta1 = 13/12 (a-2b+c)^2 + 1/4 (a-4b+3c)^2 ---- */
	vmulpd	CTWO(%rip), %ymm1, %ymm8
	vsubpd	%ymm8, %ymm0, %ymm8
	vaddpd	%ymm2, %ymm8, %ymm8
	vmulpd	%ymm8, %ymm8, %ymm8
	vmulpd	CFOUR(%rip), %ymm1, %ymm9
	vsubpd	%ymm9, %ymm0, %ymm9
	vmulpd	CTHREE(%rip), %ymm2, %ymm10
	vaddpd	%ymm10, %ymm9, %ymm9
	vmulpd	%ymm9, %ymm9, %ymm9
	vmulpd	C1312(%rip), %ymm8, %ymm5
	vmulpd	CQRT(%rip), %ymm9, %ymm9
	vaddpd	%ymm9, %ymm5, %ymm5

	/* ---- beta2 = 13/12 (b-2c+d)^2 + 1/4 (b-d)^2 ---- */
	vmulpd	CTWO(%rip), %ymm2, %ymm8
	vsubpd	%ymm8, %ymm1, %ymm8
	vaddpd	%ymm3, %ymm8, %ymm8
	vmulpd	%ymm8, %ymm8, %ymm8
	vsubpd	%ymm3, %ymm1, %ymm9
	vmulpd	%ymm9, %ymm9, %ymm9
	vmulpd	C1312(%rip), %ymm8, %ymm6
	vmulpd	CQRT(%rip), %ymm9, %ymm9
	vaddpd	%ymm9, %ymm6, %ymm6

	/* ---- beta3 = 13/12 (c-2d+e)^2 + 1/4 (3c-4d+e)^2 ---- */
	vmulpd	CTWO(%rip), %ymm3, %ymm8
	vsubpd	%ymm8, %ymm2, %ymm8
	vaddpd	%ymm4, %ymm8, %ymm8
	vmulpd	%ymm8, %ymm8, %ymm8
	vmulpd	CTHREE(%rip), %ymm2, %ymm9
	vmulpd	CFOUR(%rip), %ymm3, %ymm10
	vsubpd	%ymm10, %ymm9, %ymm9
	vaddpd	%ymm4, %ymm9, %ymm9
	vmulpd	%ymm9, %ymm9, %ymm9
	vmulpd	C1312(%rip), %ymm8, %ymm7
	vmulpd	CQRT(%rip), %ymm9, %ymm9
	vaddpd	%ymm9, %ymm7, %ymm7

	/* ---- tau5 = |beta1-beta3| ---- */
	vsubpd	%ymm7, %ymm5, %ymm8
	vandpd	CABS(%rip), %ymm8, %ymm8

	/* ---- t_k = 1 + tau5/(beta_k+eps) ---- */
	vaddpd	CEPS(%rip), %ymm5, %ymm9
	vdivpd	%ymm9, %ymm8, %ymm9
	vaddpd	CONE(%rip), %ymm9, %ymm5
	vaddpd	CEPS(%rip), %ymm6, %ymm10
	vdivpd	%ymm10, %ymm8, %ymm10
	vaddpd	CONE(%rip), %ymm10, %ymm6
	vaddpd	CEPS(%rip), %ymm7, %ymm11
	vdivpd	%ymm11, %ymm8, %ymm11
	vaddpd	CONE(%rip), %ymm11, %ymm7

	/* ================= right face (u+) ================= */
	vmulpd	C01(%rip), %ymm5, %ymm8		/* alpha1 = 0.1 t1 */
	vmulpd	C06(%rip), %ymm6, %ymm9		/* alpha2 = 0.6 t2 */
	vmulpd	C03(%rip), %ymm7, %ymm10	/* alpha3 = 0.3 t3 */
	vaddpd	%ymm9, %ymm8, %ymm11
	vaddpd	%ymm10, %ymm11, %ymm11		/* S */
	vdivpd	%ymm11, %ymm8, %ymm8		/* omega1 */
	vdivpd	%ymm11, %ymm9, %ymm9		/* omega2 */
	vdivpd	%ymm11, %ymm10, %ymm10		/* omega3 */

	/* P1 = 1/3 a - 7/6 b + 11/6 c */
	vmulpd	C13(%rip), %ymm0, %ymm12
	vmulpd	C76(%rip), %ymm1, %ymm13
	vsubpd	%ymm13, %ymm12, %ymm12
	vmulpd	C116(%rip), %ymm2, %ymm13
	vaddpd	%ymm13, %ymm12, %ymm12
	vmulpd	%ymm8, %ymm12, %ymm11		/* acc = w1*P1 */

	/* P2 = -1/6 b + 5/6 c + 1/3 d */
	vmulpd	C16(%rip), %ymm1, %ymm12
	vmulpd	C56(%rip), %ymm2, %ymm13
	vsubpd	%ymm12, %ymm13, %ymm12
	vmulpd	C13(%rip), %ymm3, %ymm13
	vaddpd	%ymm13, %ymm12, %ymm12
	vmulpd	%ymm9, %ymm12, %ymm12
	vaddpd	%ymm12, %ymm11, %ymm11

	/* P3 = 1/3 c + 5/6 d - 1/6 e */
	vmulpd	C13(%rip), %ymm2, %ymm12
	vmulpd	C56(%rip), %ymm3, %ymm13
	vaddpd	%ymm13, %ymm12, %ymm12
	vmulpd	C16(%rip), %ymm4, %ymm13
	vsubpd	%ymm13, %ymm12, %ymm12
	vmulpd	%ymm10, %ymm12, %ymm12
	vaddpd	%ymm12, %ymm11, %ymm11

	/* u+ = f*W + (1-f)*c */
	vmulpd	%ymm15, %ymm11, %ymm11
	vaddpd	%ymm14, %ymm11, %ymm11
	vmovapd	%ymm11, 64(%rsp)

	/* ================= left face (u-) ================= */
	vmulpd	C03(%rip), %ymm5, %ymm8		/* alpha1 = 0.3 t1 */
	vmulpd	C06(%rip), %ymm6, %ymm9		/* alpha2 = 0.6 t2 */
	vmulpd	C01(%rip), %ymm7, %ymm10	/* alpha3 = 0.1 t3 */
	vaddpd	%ymm9, %ymm8, %ymm11
	vaddpd	%ymm10, %ymm11, %ymm11
	vdivpd	%ymm11, %ymm8, %ymm8
	vdivpd	%ymm11, %ymm9, %ymm9
	vdivpd	%ymm11, %ymm10, %ymm10

	/* M1 = -1/6 a + 5/6 b + 1/3 c */
	vmulpd	C16(%rip), %ymm0, %ymm12
	vmulpd	C56(%rip), %ymm1, %ymm13
	vsubpd	%ymm12, %ymm13, %ymm12
	vmulpd	C13(%rip), %ymm2, %ymm13
	vaddpd	%ymm13, %ymm12, %ymm12
	vmulpd	%ymm8, %ymm12, %ymm11

	/* M2 = 1/3 b + 5/6 c - 1/6 d */
	vmulpd	C13(%rip), %ymm1, %ymm12
	vmulpd	C56(%rip), %ymm2, %ymm13
	vaddpd	%ymm13, %ymm12, %ymm12
	vmulpd	C16(%rip), %ymm3, %ymm13
	vsubpd	%ymm13, %ymm12, %ymm12
	vmulpd	%ymm9, %ymm12, %ymm12
	vaddpd	%ymm12, %ymm11, %ymm11

	/* M3 = 11/6 c - 7/6 d + 1/3 e */
	vmulpd	C116(%rip), %ymm2, %ymm12
	vmulpd	C76(%rip), %ymm3, %ymm13
	vsubpd	%ymm13, %ymm12, %ymm12
	vmulpd	C13(%rip), %ymm4, %ymm13
	vaddpd	%ymm13, %ymm12, %ymm12
	vmulpd	%ymm10, %ymm12, %ymm12
	vaddpd	%ymm12, %ymm11, %ymm11

	/* u- = f*W + (1-f)*c */
	vmulpd	%ymm15, %ymm11, %ymm11
	vaddpd	%ymm14, %ymm11, %ymm11

	/* ---- monotonicity check: (u+ - c)(c - u-) <= 0 -> both = c ---- */
	vmovapd	64(%rsp), %ymm12		/* u+ */
	vsubpd	%ymm2, %ymm12, %ymm13		/* u+ - c */
	vsubpd	%ymm11, %ymm2, %ymm8		/* c - u- */
	vmulpd	%ymm8, %ymm13, %ymm13
	vxorpd	%ymm9, %ymm9, %ymm9
	vcmppd	$2, %ymm9, %ymm13, %ymm13	/* prod <= 0 */
	vblendvpd %ymm13, %ymm2, %ymm12, %ymm12
	vblendvpd %ymm13, %ymm2, %ymm11, %ymm11

	/* ---- floors on density / pressure ---- */
	vmaxpd	\bnd(%rsp), %ymm12, %ymm12
	vmaxpd	\bnd(%rsp), %ymm11, %ymm11

	vmovupd	%ymm12, \off(%r8)		/* qp */
	vmovupd	%ymm11, \off(%rcx)		/* qm */
	.endm

	.p2align 4
	.globl	spark_weno
	.type	spark_weno, @function
spark_weno:
	pushq	%rbp
	movq	%rsp, %rbp
	subq	$160, %rsp
	andq	$-32, %rsp

	testq	%rdi, %rdi
	jle	.Ldone

	/* build the per-lane lower bound vectors */
	movabsq	$0xFFF0000000000000, %rax	/* -inf */
	vmovsd	%xmm0, 0(%rsp)			/* smalldens -> lane 0 */
	movq	%rax, 8(%rsp)
	movq	%rax, 16(%rsp)
	movq	%rax, 24(%rsp)
	movq	%rax, 32(%rsp)
	vmovsd	%xmm1, 40(%rsp)			/* smallpres -> lane 1 */
	movq	%rax, 48(%rsp)
	movq	%rax, 56(%rsp)

	.p2align 4
.Lloop:
	vbroadcastsd (%rdx), %ymm15		/* f = flat[i] */
	WHALF	0, 0				/* variables 0..3 */
	WHALF	24, 32				/* variables 3..6 */

	addq	$56, %rsi
	addq	$8, %rdx
	addq	$56, %rcx
	addq	$56, %r8
	decq	%rdi
	jnz	.Lloop

.Ldone:
	vzeroupper
	movq	%rbp, %rsp
	popq	%rbp
	ret
	.size	spark_weno, .-spark_weno

	.section .rodata
	.p2align 5
CONE:	.quad	0x3FF0000000000000, 0x3FF0000000000000
	.quad	0x3FF0000000000000, 0x3FF0000000000000
CTWO:	.quad	0x4000000000000000, 0x4000000000000000
	.quad	0x4000000000000000, 0x4000000000000000
CTHREE:	.quad	0x4008000000000000, 0x4008000000000000
	.quad	0x4008000000000000, 0x4008000000000000
CFOUR:	.quad	0x4010000000000000, 0x4010000000000000
	.quad	0x4010000000000000, 0x4010000000000000
CQRT:	.quad	0x3FD0000000000000, 0x3FD0000000000000	/* 0.25 */
	.quad	0x3FD0000000000000, 0x3FD0000000000000
C1312:	.quad	0x3FF1555555555555, 0x3FF1555555555555	/* 13/12 */
	.quad	0x3FF1555555555555, 0x3FF1555555555555
C13:	.quad	0x3FD5555555555555, 0x3FD5555555555555	/* 1/3 */
	.quad	0x3FD5555555555555, 0x3FD5555555555555
C16:	.quad	0x3FC5555555555555, 0x3FC5555555555555	/* 1/6 */
	.quad	0x3FC5555555555555, 0x3FC5555555555555
C56:	.quad	0x3FEAAAAAAAAAAAAB, 0x3FEAAAAAAAAAAAAB	/* 5/6 */
	.quad	0x3FEAAAAAAAAAAAAB, 0x3FEAAAAAAAAAAAAB
C76:	.quad	0x3FF2AAAAAAAAAAAB, 0x3FF2AAAAAAAAAAAB	/* 7/6 */
	.quad	0x3FF2AAAAAAAAAAAB, 0x3FF2AAAAAAAAAAAB
C116:	.quad	0x3FFD555555555555, 0x3FFD555555555555	/* 11/6 */
	.quad	0x3FFD555555555555, 0x3FFD555555555555
C01:	.quad	0x3FB999999999999A, 0x3FB999999999999A	/* 0.1 */
	.quad	0x3FB999999999999A, 0x3FB999999999999A
C06:	.quad	0x3FE3333333333333, 0x3FE3333333333333	/* 0.6 */
	.quad	0x3FE3333333333333, 0x3FE3333333333333
C03:	.quad	0x3FD3333333333333, 0x3FD3333333333333	/* 0.3 */
	.quad	0x3FD3333333333333, 0x3FD3333333333333
CEPS:	.double	1e-36, 1e-36, 1e-36, 1e-36
CABS:	.quad	0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
	.quad	0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF

	.section .note.GNU-stack,"",@progbits

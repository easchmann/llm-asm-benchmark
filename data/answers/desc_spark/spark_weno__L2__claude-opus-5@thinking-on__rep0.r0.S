/* spark_weno: WENO-Z reconstruction, 7 variables per cell.
 *
 * void spark_weno(long n, const double *q, const double *flat,
 *                 double smalldens, double smallpres,
 *                 double *qm, double *qp)
 *
 * n -> %rdi, q -> %rsi, flat -> %rdx, qm -> %rcx, qp -> %r8
 * smalldens -> %xmm0, smallpres -> %xmm1
 *
 * The 7 variables of a cell occupy 56 bytes.  Each cell is handled with two
 * overlapping 4-wide AVX passes covering variables 0..3 and 3..6 (variable 3
 * is recomputed identically, so the duplicated store is harmless).
 */

	.section .rodata
	.align	32
.LC1_3:		.double 0.333333333333333333333333333333
		.double 0.333333333333333333333333333333
		.double 0.333333333333333333333333333333
		.double 0.333333333333333333333333333333
	.align	32
.LC1_6:		.double 0.166666666666666666666666666667
		.double 0.166666666666666666666666666667
		.double 0.166666666666666666666666666667
		.double 0.166666666666666666666666666667
	.align	32
.LC5_6:		.double 0.833333333333333333333333333333
		.double 0.833333333333333333333333333333
		.double 0.833333333333333333333333333333
		.double 0.833333333333333333333333333333
	.align	32
.LC7_6:		.double 1.166666666666666666666666666667
		.double 1.166666666666666666666666666667
		.double 1.166666666666666666666666666667
		.double 1.166666666666666666666666666667
	.align	32
.LC11_6:	.double 1.833333333333333333333333333333
		.double 1.833333333333333333333333333333
		.double 1.833333333333333333333333333333
		.double 1.833333333333333333333333333333
	.align	32
.LC13_12:	.double 1.083333333333333333333333333333
		.double 1.083333333333333333333333333333
		.double 1.083333333333333333333333333333
		.double 1.083333333333333333333333333333
	.align	32
.LC1_4:		.double 0.25
		.double 0.25
		.double 0.25
		.double 0.25
	.align	32
.LC3:		.double 3.0
		.double 3.0
		.double 3.0
		.double 3.0
	.align	32
.LC4:		.double 4.0
		.double 4.0
		.double 4.0
		.double 4.0
	.align	32
.LCONE:		.double 1.0
		.double 1.0
		.double 1.0
		.double 1.0
	.align	32
.LCEPS:		.double 1e-36
		.double 1e-36
		.double 1e-36
		.double 1e-36
	.align	32
.LC01:		.double 0.1
		.double 0.1
		.double 0.1
		.double 0.1
	.align	32
.LC06:		.double 0.6
		.double 0.6
		.double 0.6
		.double 0.6
	.align	32
.LC03:		.double 0.3
		.double 0.3
		.double 0.3
		.double 0.3
	.align	32
.LCABS:		.quad 0x7fffffffffffffff
		.quad 0x7fffffffffffffff
		.quad 0x7fffffffffffffff
		.quad 0x7fffffffffffffff

	.text

/* ------------------------------------------------------------------ */
/* One 4-lane block.  \o = byte offset of the first variable (0 or 24) */
/*                                                                     */
/* ymm0 = q_{i-2}, ymm1 = q_{i-1}, ymm2 = q_i,                          */
/* ymm3 = q_{i+1}, ymm4 = q_{i+2}                                       */
/* ymm14 = flat_i, ymm15 = 1 - flat_i  (set by the caller)              */
/* ------------------------------------------------------------------ */
	.macro	WENOBLK o
	vmovupd	(\o+0)(%rsi), %ymm0
	vmovupd	(\o+56)(%rsi), %ymm1
	vmovupd	(\o+112)(%rsi), %ymm2
	vmovupd	(\o+168)(%rsi), %ymm3
	vmovupd	(\o+224)(%rsi), %ymm4

	/* beta1 = 13/12*(a-2b+c)^2 + 1/4*(a-4b+3c)^2  -> ymm5 */
	vaddpd	%ymm1, %ymm1, %ymm5
	vsubpd	%ymm5, %ymm0, %ymm5
	vaddpd	%ymm2, %ymm5, %ymm5
	vmulpd	%ymm5, %ymm5, %ymm5
	vmulpd	.LC13_12(%rip), %ymm5, %ymm5
	vmulpd	.LC4(%rip), %ymm1, %ymm6
	vsubpd	%ymm6, %ymm0, %ymm6
	vmulpd	.LC3(%rip), %ymm2, %ymm7
	vaddpd	%ymm7, %ymm6, %ymm6
	vmulpd	%ymm6, %ymm6, %ymm6
	vmulpd	.LC1_4(%rip), %ymm6, %ymm6
	vaddpd	%ymm6, %ymm5, %ymm5

	/* beta2 = 13/12*(b-2c+d)^2 + 1/4*(b-d)^2  -> ymm6 */
	vaddpd	%ymm2, %ymm2, %ymm6
	vsubpd	%ymm6, %ymm1, %ymm6
	vaddpd	%ymm3, %ymm6, %ymm6
	vmulpd	%ymm6, %ymm6, %ymm6
	vmulpd	.LC13_12(%rip), %ymm6, %ymm6
	vsubpd	%ymm3, %ymm1, %ymm7
	vmulpd	%ymm7, %ymm7, %ymm7
	vmulpd	.LC1_4(%rip), %ymm7, %ymm7
	vaddpd	%ymm7, %ymm6, %ymm6

	/* beta3 = 13/12*(c-2d+e)^2 + 1/4*(3c-4d+e)^2  -> ymm7 */
	vaddpd	%ymm3, %ymm3, %ymm7
	vsubpd	%ymm7, %ymm2, %ymm7
	vaddpd	%ymm4, %ymm7, %ymm7
	vmulpd	%ymm7, %ymm7, %ymm7
	vmulpd	.LC13_12(%rip), %ymm7, %ymm7
	vmulpd	.LC3(%rip), %ymm2, %ymm8
	vmulpd	.LC4(%rip), %ymm3, %ymm9
	vsubpd	%ymm9, %ymm8, %ymm8
	vaddpd	%ymm4, %ymm8, %ymm8
	vmulpd	%ymm8, %ymm8, %ymm8
	vmulpd	.LC1_4(%rip), %ymm8, %ymm8
	vaddpd	%ymm8, %ymm7, %ymm7

	/* tau5 = |beta1 - beta3|  -> ymm8 */
	vsubpd	%ymm7, %ymm5, %ymm8
	vandpd	.LCABS(%rip), %ymm8, %ymm8

	/* r_k = 1 + tau5/(beta_k + eps) -> ymm5, ymm6, ymm7 */
	vaddpd	.LCEPS(%rip), %ymm5, %ymm5
	vdivpd	%ymm5, %ymm8, %ymm5
	vaddpd	.LCONE(%rip), %ymm5, %ymm5
	vaddpd	.LCEPS(%rip), %ymm6, %ymm6
	vdivpd	%ymm6, %ymm8, %ymm6
	vaddpd	.LCONE(%rip), %ymm6, %ymm6
	vaddpd	.LCEPS(%rip), %ymm7, %ymm7
	vdivpd	%ymm7, %ymm8, %ymm7
	vaddpd	.LCONE(%rip), %ymm7, %ymm7

	/* P1 = a/3 - 7b/6 + 11c/6  -> ymm8 */
	vmulpd	.LC1_3(%rip), %ymm0, %ymm8
	vmulpd	.LC7_6(%rip), %ymm1, %ymm11
	vsubpd	%ymm11, %ymm8, %ymm8
	vmulpd	.LC11_6(%rip), %ymm2, %ymm11
	vaddpd	%ymm11, %ymm8, %ymm8
	/* P2 = -b/6 + 5c/6 + d/3  -> ymm9 */
	vmulpd	.LC5_6(%rip), %ymm2, %ymm9
	vmulpd	.LC1_6(%rip), %ymm1, %ymm11
	vsubpd	%ymm11, %ymm9, %ymm9
	vmulpd	.LC1_3(%rip), %ymm3, %ymm11
	vaddpd	%ymm11, %ymm9, %ymm9
	/* P3 = c/3 + 5d/6 - e/6  -> ymm10 */
	vmulpd	.LC1_3(%rip), %ymm2, %ymm10
	vmulpd	.LC5_6(%rip), %ymm3, %ymm11
	vaddpd	%ymm11, %ymm10, %ymm10
	vmulpd	.LC1_6(%rip), %ymm4, %ymm11
	vsubpd	%ymm11, %ymm10, %ymm10

	/* right face: alpha+ = (0.1,0.6,0.3)*r */
	vmulpd	.LC01(%rip), %ymm5, %ymm11
	vmulpd	.LC06(%rip), %ymm6, %ymm12
	vmulpd	.LC03(%rip), %ymm7, %ymm13
	vmulpd	%ymm11, %ymm8, %ymm8
	vmulpd	%ymm12, %ymm9, %ymm9
	vmulpd	%ymm13, %ymm10, %ymm10
	vaddpd	%ymm9, %ymm8, %ymm8
	vaddpd	%ymm10, %ymm8, %ymm8
	vaddpd	%ymm12, %ymm11, %ymm11
	vaddpd	%ymm13, %ymm11, %ymm11
	vdivpd	%ymm11, %ymm8, %ymm8
	vmulpd	%ymm14, %ymm8, %ymm8
	vmulpd	%ymm15, %ymm2, %ymm9
	vaddpd	%ymm9, %ymm8, %ymm8		/* u+ in ymm8 */

	/* M1 = -a/6 + 5b/6 + c/3  -> ymm9 */
	vmulpd	.LC5_6(%rip), %ymm1, %ymm9
	vmulpd	.LC1_6(%rip), %ymm0, %ymm12
	vsubpd	%ymm12, %ymm9, %ymm9
	vmulpd	.LC1_3(%rip), %ymm2, %ymm12
	vaddpd	%ymm12, %ymm9, %ymm9
	/* M2 = b/3 + 5c/6 - d/6  -> ymm10 */
	vmulpd	.LC1_3(%rip), %ymm1, %ymm10
	vmulpd	.LC5_6(%rip), %ymm2, %ymm12
	vaddpd	%ymm12, %ymm10, %ymm10
	vmulpd	.LC1_6(%rip), %ymm3, %ymm12
	vsubpd	%ymm12, %ymm10, %ymm10
	/* M3 = 11c/6 - 7d/6 + e/3  -> ymm11 */
	vmulpd	.LC11_6(%rip), %ymm2, %ymm11
	vmulpd	.LC7_6(%rip), %ymm3, %ymm12
	vsubpd	%ymm12, %ymm11, %ymm11
	vmulpd	.LC1_3(%rip), %ymm4, %ymm12
	vaddpd	%ymm12, %ymm11, %ymm11

	/* left face: alpha- = (0.3,0.6,0.1)*r */
	vmulpd	.LC03(%rip), %ymm5, %ymm12
	vmulpd	.LC06(%rip), %ymm6, %ymm13
	vmulpd	%ymm12, %ymm9, %ymm9
	vmulpd	%ymm13, %ymm10, %ymm10
	vaddpd	%ymm13, %ymm12, %ymm12
	vaddpd	%ymm10, %ymm9, %ymm9
	vmulpd	.LC01(%rip), %ymm7, %ymm13
	vmulpd	%ymm13, %ymm11, %ymm11
	vaddpd	%ymm11, %ymm9, %ymm9
	vaddpd	%ymm13, %ymm12, %ymm12
	vdivpd	%ymm12, %ymm9, %ymm9
	vmulpd	%ymm14, %ymm9, %ymm9
	vmulpd	%ymm15, %ymm2, %ymm10
	vaddpd	%ymm10, %ymm9, %ymm9		/* u- in ymm9 */

	/* if ((u+ - q)(q - u-) <= 0) u+ = u- = q */
	vsubpd	%ymm2, %ymm8, %ymm10
	vsubpd	%ymm9, %ymm2, %ymm11
	vmulpd	%ymm11, %ymm10, %ymm10
	vxorpd	%ymm11, %ymm11, %ymm11
	vcmppd	$0x16, %ymm11, %ymm10, %ymm10	/* mask = !(prod <= 0) */
	vblendvpd %ymm10, %ymm8, %ymm2, %ymm8
	vblendvpd %ymm10, %ymm9, %ymm2, %ymm9

	vmovupd	%ymm8, (\o)(%r8)		/* qp */
	vmovupd	%ymm9, (\o)(%rcx)		/* qm */
	.endm

/* ------------------------------------------------------------------ */

	.globl	spark_weno
	.type	spark_weno, @function
spark_weno:
	testq	%rdi, %rdi
	jle	.Lret

	vmovsd	%xmm0, -8(%rsp)			/* smalldens */
	vmovsd	%xmm1, -16(%rsp)		/* smallpres */

.Lloop:
	vbroadcastsd (%rdx), %ymm14		/* f */
	vmovapd	.LCONE(%rip), %ymm15
	vsubpd	%ymm14, %ymm15, %ymm15		/* 1 - f */

	WENOBLK 0
	WENOBLK 24

	/* floors: rho (var 0) and p (var 4) */
	vmovsd	(%rcx), %xmm2
	vmaxsd	-8(%rsp), %xmm2, %xmm2
	vmovsd	%xmm2, (%rcx)
	vmovsd	32(%rcx), %xmm2
	vmaxsd	-16(%rsp), %xmm2, %xmm2
	vmovsd	%xmm2, 32(%rcx)

	vmovsd	(%r8), %xmm2
	vmaxsd	-8(%rsp), %xmm2, %xmm2
	vmovsd	%xmm2, (%r8)
	vmovsd	32(%r8), %xmm2
	vmaxsd	-16(%rsp), %xmm2, %xmm2
	vmovsd	%xmm2, 32(%r8)

	addq	$56, %rsi
	addq	$8, %rdx
	addq	$56, %rcx
	addq	$56, %r8
	decq	%rdi
	jne	.Lloop

	vzeroupper
.Lret:
	ret
	.size	spark_weno, .-spark_weno
	.section	.note.GNU-stack,"",@progbits

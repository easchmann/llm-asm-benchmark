/* spark_weno: WENO reconstruction, x86-64 AVX implementation
 *
 * void spark_weno(long n, const double *q, const double *flat,
 *                 double smalldens, double smallpres,
 *                 double *qm, double *qp)
 *
 *   n        -> %rdi
 *   q        -> %rsi
 *   flat     -> %rdx
 *   smalldens-> %xmm0
 *   smallpres-> %xmm1
 *   qm       -> %rcx
 *   qp       -> %r8
 *
 * For each cell i the 7 variables are contiguous, so the whole cell is
 * processed with two 4-wide AVX passes over v = 0..3 and v = 3..6 (the
 * element v = 3 is computed twice, giving identical results).  All
 * arithmetic is performed with the very same IEEE operations, in the very
 * same order, as the reference C code (no FMA), so results are bit exact.
 */

	.text
	.globl	spark_weno
	.type	spark_weno, @function
spark_weno:
	testq	%rdi, %rdi
	jle	.Lret

	/* stash the floors in the red zone (leaf function, no calls) */
	vmovsd	%xmm0, -8(%rsp)			/* smalldens */
	vmovsd	%xmm1, -16(%rsp)		/* smallpres */

.Lcell:
	vbroadcastsd	(%rdx), %ymm13		/* f = flat[i] */
	vmovupd	.LCone(%rip), %ymm14
	vsubpd	%ymm13, %ymm14, %ymm14		/* 1.0 - f */
	xorl	%eax, %eax			/* byte offset of v group */

.Lpass:
	/* ---- load the stencil -------------------------------------- */
	vmovupd	  (%rsi,%rax), %ymm0		/* s0 = Q(i-2,v) */
	vmovupd	56(%rsi,%rax), %ymm1		/* s1 = Q(i-1,v) */
	vmovupd	112(%rsi,%rax), %ymm2		/* s2 = Q(i  ,v) */
	vmovupd	168(%rsi,%rax), %ymm3		/* s3 = Q(i+1,v) */
	vmovupd	224(%rsi,%rax), %ymm4		/* s4 = Q(i+2,v) */

	/* ---- b1 ---------------------------------------------------- */
	vmulpd	.LCtwo(%rip), %ymm1, %ymm5
	vsubpd	%ymm5, %ymm0, %ymm5		/* s0 - 2*s1 */
	vaddpd	%ymm2, %ymm5, %ymm5		/* t */
	vmulpd	.LCfour(%rip), %ymm1, %ymm6
	vsubpd	%ymm6, %ymm0, %ymm6		/* s0 - 4*s1 */
	vmulpd	.LCthree(%rip), %ymm2, %ymm7
	vaddpd	%ymm7, %ymm6, %ymm6		/* u */
	vmulpd	%ymm5, %ymm5, %ymm5
	vmulpd	.LC1312(%rip), %ymm5, %ymm5	/* 13/12 * t*t */
	vmulpd	%ymm6, %ymm6, %ymm6
	vmulpd	.LCqtr(%rip), %ymm6, %ymm6	/* 0.25 * u*u */
	vaddpd	%ymm6, %ymm5, %ymm7		/* b1 */

	/* ---- b2 ---------------------------------------------------- */
	vmulpd	.LCtwo(%rip), %ymm2, %ymm5
	vsubpd	%ymm5, %ymm1, %ymm5		/* s1 - 2*s2 */
	vaddpd	%ymm3, %ymm5, %ymm5		/* t */
	vsubpd	%ymm3, %ymm1, %ymm6		/* u = s1 - s3 */
	vmulpd	%ymm5, %ymm5, %ymm5
	vmulpd	.LC1312(%rip), %ymm5, %ymm5
	vmulpd	%ymm6, %ymm6, %ymm6
	vmulpd	.LCqtr(%rip), %ymm6, %ymm6
	vaddpd	%ymm6, %ymm5, %ymm8		/* b2 */

	/* ---- b3 ---------------------------------------------------- */
	vmulpd	.LCtwo(%rip), %ymm3, %ymm5
	vsubpd	%ymm5, %ymm2, %ymm5		/* s2 - 2*s3 */
	vaddpd	%ymm4, %ymm5, %ymm5		/* t */
	vmulpd	.LCthree(%rip), %ymm2, %ymm6	/* 3*s2 */
	vmulpd	.LCfour(%rip), %ymm3, %ymm9	/* 4*s3 */
	vsubpd	%ymm9, %ymm6, %ymm6
	vaddpd	%ymm4, %ymm6, %ymm6		/* u */
	vmulpd	%ymm5, %ymm5, %ymm5
	vmulpd	.LC1312(%rip), %ymm5, %ymm5
	vmulpd	%ymm6, %ymm6, %ymm6
	vmulpd	.LCqtr(%rip), %ymm6, %ymm6
	vaddpd	%ymm6, %ymm5, %ymm9		/* b3 */

	/* ---- tau = |b1 - b3| --------------------------------------- */
	vsubpd	%ymm9, %ymm7, %ymm10
	vandpd	.LCabs(%rip), %ymm10, %ymm10	/* tau */

	/* ---- b* = 1 + tau/(b* + 1e-36) ----------------------------- */
	vaddpd	.LCeps(%rip), %ymm7, %ymm5
	vdivpd	%ymm5, %ymm10, %ymm7
	vaddpd	.LCone(%rip), %ymm7, %ymm7	/* b1 */
	vaddpd	.LCeps(%rip), %ymm8, %ymm5
	vdivpd	%ymm5, %ymm10, %ymm8
	vaddpd	.LCone(%rip), %ymm8, %ymm8	/* b2 */
	vaddpd	.LCeps(%rip), %ymm9, %ymm5
	vdivpd	%ymm5, %ymm10, %ymm9
	vaddpd	.LCone(%rip), %ymm9, %ymm9	/* b3 */

	/* ================= right face value (up) ==================== */
	vmulpd	.LC01(%rip), %ymm7, %ymm5	/* a1 = 0.1*b1 */
	vmulpd	.LC06(%rip), %ymm8, %ymm6	/* a2 = 0.6*b2 */
	vmulpd	.LC03(%rip), %ymm9, %ymm10	/* a3 = 0.3*b3 */
	vaddpd	%ymm6, %ymm5, %ymm11
	vaddpd	%ymm10, %ymm11, %ymm11		/* a1+a2+a3 */
	vmovupd	.LCone(%rip), %ymm12
	vdivpd	%ymm11, %ymm12, %ymm12		/* inv */
	vmulpd	%ymm12, %ymm5, %ymm5		/* inv*a1 */
	vmulpd	%ymm12, %ymm6, %ymm6		/* inv*a2 */
	vmulpd	%ymm12, %ymm10, %ymm10		/* inv*a3 */

	/* poly 1: 2/6 s0 - 7/6 s1 + 11/6 s2 */
	vmulpd	.LC13(%rip), %ymm0, %ymm11
	vmulpd	.LCm76(%rip), %ymm1, %ymm12
	vaddpd	%ymm12, %ymm11, %ymm11
	vmulpd	.LC116(%rip), %ymm2, %ymm12
	vaddpd	%ymm12, %ymm11, %ymm11
	vmulpd	%ymm5, %ymm11, %ymm11		/* term 1 */
	/* poly 2: -1/6 s1 + 5/6 s2 + 2/6 s3 */
	vmulpd	.LCm16(%rip), %ymm1, %ymm12
	vmulpd	.LC56(%rip), %ymm2, %ymm5
	vaddpd	%ymm5, %ymm12, %ymm12
	vmulpd	.LC13(%rip), %ymm3, %ymm5
	vaddpd	%ymm5, %ymm12, %ymm12
	vmulpd	%ymm6, %ymm12, %ymm12		/* term 2 */
	vaddpd	%ymm12, %ymm11, %ymm11
	/* poly 3: 2/6 s2 + 5/6 s3 - 1/6 s4 */
	vmulpd	.LC13(%rip), %ymm2, %ymm12
	vmulpd	.LC56(%rip), %ymm3, %ymm5
	vaddpd	%ymm5, %ymm12, %ymm12
	vmulpd	.LCm16(%rip), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm12, %ymm12
	vmulpd	%ymm10, %ymm12, %ymm12		/* term 3 */
	vaddpd	%ymm12, %ymm11, %ymm11		/* up (raw) */
	/* flattening */
	vmulpd	%ymm13, %ymm11, %ymm11		/* f*up */
	vmulpd	%ymm14, %ymm2, %ymm12		/* (1-f)*s2 */
	vaddpd	%ymm12, %ymm11, %ymm6		/* up (kept in ymm6) */

	/* ================= left face value (um) ===================== */
	vmulpd	.LC03(%rip), %ymm7, %ymm7	/* a1 = 0.3*b1 */
	vmulpd	.LC06(%rip), %ymm8, %ymm8	/* a2 = 0.6*b2 */
	vmulpd	.LC01(%rip), %ymm9, %ymm9	/* a3 = 0.1*b3 */
	vaddpd	%ymm8, %ymm7, %ymm10
	vaddpd	%ymm9, %ymm10, %ymm10
	vmovupd	.LCone(%rip), %ymm12
	vdivpd	%ymm10, %ymm12, %ymm12		/* inv */
	vmulpd	%ymm12, %ymm7, %ymm7
	vmulpd	%ymm12, %ymm8, %ymm8
	vmulpd	%ymm12, %ymm9, %ymm9

	/* poly 1: -1/6 s0 + 5/6 s1 + 2/6 s2 */
	vmulpd	.LCm16(%rip), %ymm0, %ymm11
	vmulpd	.LC56(%rip), %ymm1, %ymm5
	vaddpd	%ymm5, %ymm11, %ymm11
	vmulpd	.LC13(%rip), %ymm2, %ymm5
	vaddpd	%ymm5, %ymm11, %ymm11
	vmulpd	%ymm7, %ymm11, %ymm11		/* term 1 */
	/* poly 2: 2/6 s1 + 5/6 s2 - 1/6 s3 */
	vmulpd	.LC13(%rip), %ymm1, %ymm12
	vmulpd	.LC56(%rip), %ymm2, %ymm5
	vaddpd	%ymm5, %ymm12, %ymm12
	vmulpd	.LCm16(%rip), %ymm3, %ymm5
	vaddpd	%ymm5, %ymm12, %ymm12
	vmulpd	%ymm8, %ymm12, %ymm12		/* term 2 */
	vaddpd	%ymm12, %ymm11, %ymm11
	/* poly 3: 11/6 s2 - 7/6 s3 + 2/6 s4 */
	vmulpd	.LC116(%rip), %ymm2, %ymm12
	vmulpd	.LCm76(%rip), %ymm3, %ymm5
	vaddpd	%ymm5, %ymm12, %ymm12
	vmulpd	.LC13(%rip), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm12, %ymm12
	vmulpd	%ymm9, %ymm12, %ymm12		/* term 3 */
	vaddpd	%ymm12, %ymm11, %ymm11		/* um (raw) */
	/* flattening */
	vmulpd	%ymm13, %ymm11, %ymm11		/* f*um */
	vmulpd	%ymm14, %ymm2, %ymm12		/* (1-f)*s2 */
	vaddpd	%ymm12, %ymm11, %ymm11		/* um */

	/* ---- monotonicity check ------------------------------------ */
	vsubpd	%ymm2, %ymm6, %ymm5		/* up - s2 */
	vsubpd	%ymm11, %ymm2, %ymm12		/* s2 - um */
	vmulpd	%ymm12, %ymm5, %ymm5		/* product */
	vxorpd	%ymm12, %ymm12, %ymm12
	vcmplepd %ymm12, %ymm5, %ymm5		/* mask = (prod <= 0) */
	vblendvpd %ymm5, %ymm2, %ymm6, %ymm6	/* up = mask ? s2 : up */
	vblendvpd %ymm5, %ymm2, %ymm11, %ymm11	/* um = mask ? s2 : um */

	vmovupd	%ymm6, (%r8,%rax)		/* qp[7i+v..] */
	vmovupd	%ymm11, (%rcx,%rax)		/* qm[7i+v..] */

	addq	$24, %rax
	cmpq	$48, %rax
	jne	.Lpass

	/* ---- floors on density and pressure ------------------------ */
	vmovsd	-8(%rsp), %xmm0
	vmaxsd	(%r8), %xmm0, %xmm1
	vmovsd	%xmm1, (%r8)
	vmovsd	-16(%rsp), %xmm0
	vmaxsd	32(%r8), %xmm0, %xmm1
	vmovsd	%xmm1, 32(%r8)
	vmovsd	-8(%rsp), %xmm0
	vmaxsd	(%rcx), %xmm0, %xmm1
	vmovsd	%xmm1, (%rcx)
	vmovsd	-16(%rsp), %xmm0
	vmaxsd	32(%rcx), %xmm0, %xmm1
	vmovsd	%xmm1, 32(%rcx)

	addq	$56, %rsi
	addq	$56, %r8
	addq	$56, %rcx
	addq	$8, %rdx
	decq	%rdi
	jne	.Lcell

	vzeroupper
.Lret:
	ret
	.size	spark_weno, .-spark_weno

/* ------------------------- constants ------------------------------ */
	.section	.rodata
	.align	32
.LCone:		.quad 0x3ff0000000000000, 0x3ff0000000000000
		.quad 0x3ff0000000000000, 0x3ff0000000000000
	.align	32
.LCtwo:		.quad 0x4000000000000000, 0x4000000000000000
		.quad 0x4000000000000000, 0x4000000000000000
	.align	32
.LCthree:	.quad 0x4008000000000000, 0x4008000000000000
		.quad 0x4008000000000000, 0x4008000000000000
	.align	32
.LCfour:	.quad 0x4010000000000000, 0x4010000000000000
		.quad 0x4010000000000000, 0x4010000000000000
	.align	32
.LCqtr:		.quad 0x3fd0000000000000, 0x3fd0000000000000	/* 0.25 */
		.quad 0x3fd0000000000000, 0x3fd0000000000000
	.align	32
.LC1312:	.quad 0x3ff1555555555555, 0x3ff1555555555555	/* 13/12 */
		.quad 0x3ff1555555555555, 0x3ff1555555555555
	.align	32
.LCeps:		.double 1e-36, 1e-36, 1e-36, 1e-36
	.align	32
.LC01:		.quad 0x3fb999999999999a, 0x3fb999999999999a	/* 0.1 */
		.quad 0x3fb999999999999a, 0x3fb999999999999a
	.align	32
.LC06:		.quad 0x3fe3333333333333, 0x3fe3333333333333	/* 0.6 */
		.quad 0x3fe3333333333333, 0x3fe3333333333333
	.align	32
.LC03:		.quad 0x3fd3333333333333, 0x3fd3333333333333	/* 0.3 */
		.quad 0x3fd3333333333333, 0x3fd3333333333333
	.align	32
.LC13:		.quad 0x3fd5555555555555, 0x3fd5555555555555	/* 2/6 */
		.quad 0x3fd5555555555555, 0x3fd5555555555555
	.align	32
.LCm76:		.quad 0xbff2aaaaaaaaaaab, 0xbff2aaaaaaaaaaab	/* -7/6 */
		.quad 0xbff2aaaaaaaaaaab, 0xbff2aaaaaaaaaaab
	.align	32
.LC116:		.quad 0x3ffd555555555555, 0x3ffd555555555555	/* 11/6 */
		.quad 0x3ffd555555555555, 0x3ffd555555555555
	.align	32
.LCm16:		.quad 0xbfc5555555555555, 0xbfc5555555555555	/* -1/6 */
		.quad 0xbfc5555555555555, 0xbfc5555555555555
	.align	32
.LC56:		.quad 0x3feaaaaaaaaaaaab, 0x3feaaaaaaaaaaaab	/* 5/6 */
		.quad 0x3feaaaaaaaaaaaab, 0x3feaaaaaaaaaaaab
	.align	32
.LCabs:		.quad 0x7fffffffffffffff, 0x7fffffffffffffff
		.quad 0x7fffffffffffffff, 0x7fffffffffffffff

	.section	.note.GNU-stack,"",@progbits

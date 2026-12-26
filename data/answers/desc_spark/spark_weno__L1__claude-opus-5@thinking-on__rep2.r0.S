/* spark_weno: 5th-order WENO-Z reconstruction, x86-64 SysV, AVX/AVX2.
 *
 *  void spark_weno(long n, const double *q, const double *flat,
 *                  double smalldens, double smallpres,
 *                  double *qm, double *qp);
 *
 *  rdi = n, rsi = q, rdx = flat, rcx = qm, r8 = qp,
 *  xmm0 = smalldens, xmm1 = smallpres
 *
 * The 7 variables of a cell are contiguous, so each cell is processed with
 * two 4-wide AVX passes: variables 0..3 and variables 3..6 (variable 3 is
 * computed twice, identically, and stored twice with the same value).
 *
 * Stack scratch (32-byte aligned):
 *    0(%rsp) : broadcast f
 *   32(%rsp) : broadcast 1-f
 *   64(%rsp) : [ smalldens, -inf, -inf, -inf ]   (clamp for lanes v=0..3)
 *   96(%rsp) : [ -inf, smallpres, -inf, -inf ]   (clamp for lanes v=3..6)
 */

	.text

/* ------------------------------------------------------------------ */
/*  one 4-wide chunk at byte offset \off inside the cell, clamp vector */
/*  located at \cl(%rsp)                                              */
/* ------------------------------------------------------------------ */
	.macro	WCHUNK off, cl
	/* s0..s4 of cells i-2 .. i+2 */
	vmovupd	\off(%rsi), %ymm0
	vmovupd	\off+56(%rsi), %ymm1
	vmovupd	\off+112(%rsi), %ymm2
	vmovupd	\off+168(%rsi), %ymm3
	vmovupd	\off+224(%rsi), %ymm4

	/* b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2  -> ymm5 */
	vmulpd	.Lc2(%rip), %ymm1, %ymm9
	vsubpd	%ymm9, %ymm0, %ymm10
	vaddpd	%ymm2, %ymm10, %ymm10
	vmulpd	%ymm10, %ymm10, %ymm10
	vmulpd	.Lc1312(%rip), %ymm10, %ymm5
	vmulpd	.Lc4(%rip), %ymm1, %ymm9
	vsubpd	%ymm9, %ymm0, %ymm10
	vmulpd	.Lc3(%rip), %ymm2, %ymm9
	vaddpd	%ymm9, %ymm10, %ymm10
	vmulpd	%ymm10, %ymm10, %ymm10
	vmulpd	.Lcq(%rip), %ymm10, %ymm10
	vaddpd	%ymm10, %ymm5, %ymm5

	/* b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2  -> ymm6 */
	vmulpd	.Lc2(%rip), %ymm2, %ymm9
	vsubpd	%ymm9, %ymm1, %ymm10
	vaddpd	%ymm3, %ymm10, %ymm10
	vmulpd	%ymm10, %ymm10, %ymm10
	vmulpd	.Lc1312(%rip), %ymm10, %ymm6
	vsubpd	%ymm3, %ymm1, %ymm10
	vmulpd	%ymm10, %ymm10, %ymm10
	vmulpd	.Lcq(%rip), %ymm10, %ymm10
	vaddpd	%ymm10, %ymm6, %ymm6

	/* b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2 -> ymm7 */
	vmulpd	.Lc2(%rip), %ymm3, %ymm9
	vsubpd	%ymm9, %ymm2, %ymm10
	vaddpd	%ymm4, %ymm10, %ymm10
	vmulpd	%ymm10, %ymm10, %ymm10
	vmulpd	.Lc1312(%rip), %ymm10, %ymm7
	vmulpd	.Lc3(%rip), %ymm2, %ymm9
	vmulpd	.Lc4(%rip), %ymm3, %ymm10
	vsubpd	%ymm10, %ymm9, %ymm10
	vaddpd	%ymm4, %ymm10, %ymm10
	vmulpd	%ymm10, %ymm10, %ymm10
	vmulpd	.Lcq(%rip), %ymm10, %ymm10
	vaddpd	%ymm10, %ymm7, %ymm7

	/* tau = |b1-b3| -> ymm8 */
	vsubpd	%ymm7, %ymm5, %ymm8
	vandpd	.Labs(%rip), %ymm8, %ymm8

	/* ck = 1 + tau/(bk+1e-36) */
	vaddpd	.Leps(%rip), %ymm5, %ymm5
	vdivpd	%ymm5, %ymm8, %ymm5
	vaddpd	.Lc1(%rip), %ymm5, %ymm5
	vaddpd	.Leps(%rip), %ymm6, %ymm6
	vdivpd	%ymm6, %ymm8, %ymm6
	vaddpd	.Lc1(%rip), %ymm6, %ymm6
	vaddpd	.Leps(%rip), %ymm7, %ymm7
	vdivpd	%ymm7, %ymm8, %ymm7
	vaddpd	.Lc1(%rip), %ymm7, %ymm7

	/* ---------------- right face -> ymm15 ---------------- */
	vmulpd	.Ld01(%rip), %ymm5, %ymm9	/* a1 = 0.1*c1 */
	vmulpd	.Ld06(%rip), %ymm6, %ymm10	/* a2 = 0.6*c2 */
	vmulpd	.Ld03(%rip), %ymm7, %ymm11	/* a3 = 0.3*c3 */
	vaddpd	%ymm10, %ymm9, %ymm12
	vaddpd	%ymm11, %ymm12, %ymm12
	vmulpd	.Lc6(%rip), %ymm12, %ymm12	/* 6*(a1+a2+a3) */
	/* P1 = 2s0 - 7s1 + 11s2 */
	vmulpd	.Lc2(%rip), %ymm0, %ymm13
	vmulpd	.Lc7(%rip), %ymm1, %ymm14
	vsubpd	%ymm14, %ymm13, %ymm13
	vmulpd	.Lc11(%rip), %ymm2, %ymm14
	vaddpd	%ymm14, %ymm13, %ymm13
	vmulpd	%ymm9, %ymm13, %ymm15
	/* P2 = -s1 + 5s2 + 2s3 */
	vmulpd	.Lc5(%rip), %ymm2, %ymm13
	vsubpd	%ymm1, %ymm13, %ymm13
	vmulpd	.Lc2(%rip), %ymm3, %ymm14
	vaddpd	%ymm14, %ymm13, %ymm13
	vmulpd	%ymm10, %ymm13, %ymm13
	vaddpd	%ymm13, %ymm15, %ymm15
	/* P3 = 2s2 + 5s3 - s4 */
	vmulpd	.Lc2(%rip), %ymm2, %ymm13
	vmulpd	.Lc5(%rip), %ymm3, %ymm14
	vaddpd	%ymm14, %ymm13, %ymm13
	vsubpd	%ymm4, %ymm13, %ymm13
	vmulpd	%ymm11, %ymm13, %ymm13
	vaddpd	%ymm13, %ymm15, %ymm15
	vdivpd	%ymm12, %ymm15, %ymm15
	/* flattening: r = f*r + (1-f)*s2 */
	vmulpd	0(%rsp), %ymm15, %ymm15
	vmulpd	32(%rsp), %ymm2, %ymm13
	vaddpd	%ymm13, %ymm15, %ymm15

	/* ---------------- left face -> ymm5 ---------------- */
	vmulpd	.Ld03(%rip), %ymm5, %ymm9	/* a1 = 0.3*c1 */
	vmulpd	.Ld06(%rip), %ymm6, %ymm10	/* a2 = 0.6*c2 */
	vmulpd	.Ld01(%rip), %ymm7, %ymm11	/* a3 = 0.1*c3 */
	vaddpd	%ymm10, %ymm9, %ymm12
	vaddpd	%ymm11, %ymm12, %ymm12
	vmulpd	.Lc6(%rip), %ymm12, %ymm12
	/* P1 = -s0 + 5s1 + 2s2 */
	vmulpd	.Lc5(%rip), %ymm1, %ymm13
	vsubpd	%ymm0, %ymm13, %ymm13
	vmulpd	.Lc2(%rip), %ymm2, %ymm14
	vaddpd	%ymm14, %ymm13, %ymm13
	vmulpd	%ymm9, %ymm13, %ymm5
	/* P2 = 2s1 + 5s2 - s3 */
	vmulpd	.Lc2(%rip), %ymm1, %ymm13
	vmulpd	.Lc5(%rip), %ymm2, %ymm14
	vaddpd	%ymm14, %ymm13, %ymm13
	vsubpd	%ymm3, %ymm13, %ymm13
	vmulpd	%ymm10, %ymm13, %ymm13
	vaddpd	%ymm13, %ymm5, %ymm5
	/* P3 = 11s2 - 7s3 + 2s4 */
	vmulpd	.Lc11(%rip), %ymm2, %ymm13
	vmulpd	.Lc7(%rip), %ymm3, %ymm14
	vsubpd	%ymm14, %ymm13, %ymm13
	vmulpd	.Lc2(%rip), %ymm4, %ymm14
	vaddpd	%ymm14, %ymm13, %ymm13
	vmulpd	%ymm11, %ymm13, %ymm13
	vaddpd	%ymm13, %ymm5, %ymm5
	vdivpd	%ymm12, %ymm5, %ymm5
	vmulpd	0(%rsp), %ymm5, %ymm5
	vmulpd	32(%rsp), %ymm2, %ymm13
	vaddpd	%ymm13, %ymm5, %ymm5

	/* monotonicity: if (r-s2)*(s2-l) <= 0 then r = l = s2 */
	vsubpd	%ymm2, %ymm15, %ymm9
	vsubpd	%ymm5, %ymm2, %ymm10
	vmulpd	%ymm10, %ymm9, %ymm9
	vxorpd	%ymm10, %ymm10, %ymm10
	vcmppd	$2, %ymm10, %ymm9, %ymm9	/* prod <= 0 */
	vblendvpd %ymm9, %ymm2, %ymm15, %ymm15
	vblendvpd %ymm9, %ymm2, %ymm5, %ymm5

	/* floors on density / pressure lanes (-inf elsewhere) */
	vmaxpd	\cl(%rsp), %ymm15, %ymm15
	vmaxpd	\cl(%rsp), %ymm5, %ymm5

	vmovupd	%ymm15, \off(%r8)		/* qp */
	vmovupd	%ymm5, \off(%rcx)		/* qm */
	.endm

/* ------------------------------------------------------------------ */
	.globl	spark_weno
	.type	spark_weno, @function
	.align	16
spark_weno:
	push	%rbp
	mov	%rsp, %rbp
	sub	$160, %rsp
	and	$-32, %rsp

	test	%rdi, %rdi
	jle	.Lexit

	/* clamp vectors */
	vbroadcastsd	.Lninf(%rip), %ymm3
	vbroadcastsd	%xmm0, %ymm0
	vblendpd	$0xe, %ymm3, %ymm0, %ymm0	/* [sd,-inf,-inf,-inf] */
	vmovapd	%ymm0, 64(%rsp)
	vbroadcastsd	%xmm1, %ymm1
	vblendpd	$0xd, %ymm3, %ymm1, %ymm1	/* [-inf,sp,-inf,-inf] */
	vmovapd	%ymm1, 96(%rsp)

	.align	16
.Lloop:
	vbroadcastsd	(%rdx), %ymm2			/* f */
	vmovapd	%ymm2, 0(%rsp)
	vmovapd	.Lc1(%rip), %ymm3
	vsubpd	%ymm2, %ymm3, %ymm3			/* 1-f */
	vmovapd	%ymm3, 32(%rsp)

	WCHUNK	0, 64					/* v = 0..3 */
	WCHUNK	24, 96					/* v = 3..6 */

	add	$56, %rsi
	add	$56, %rcx
	add	$56, %r8
	add	$8, %rdx
	dec	%rdi
	jnz	.Lloop

.Lexit:
	vzeroupper
	mov	%rbp, %rsp
	pop	%rbp
	ret
	.size	spark_weno, .-spark_weno

/* ------------------------------------------------------------------ */
	.section .rodata
	.align	32
.Lc1:	.double	1.0, 1.0, 1.0, 1.0
	.align	32
.Lc2:	.double	2.0, 2.0, 2.0, 2.0
	.align	32
.Lc3:	.double	3.0, 3.0, 3.0, 3.0
	.align	32
.Lc4:	.double	4.0, 4.0, 4.0, 4.0
	.align	32
.Lc5:	.double	5.0, 5.0, 5.0, 5.0
	.align	32
.Lc6:	.double	6.0, 6.0, 6.0, 6.0
	.align	32
.Lc7:	.double	7.0, 7.0, 7.0, 7.0
	.align	32
.Lc11:	.double	11.0, 11.0, 11.0, 11.0
	.align	32
.Lcq:	.double	0.25, 0.25, 0.25, 0.25
	.align	32
.Lc1312:
	.double	1.08333333333333333333333333333333
	.double	1.08333333333333333333333333333333
	.double	1.08333333333333333333333333333333
	.double	1.08333333333333333333333333333333
	.align	32
.Leps:	.double	1e-36, 1e-36, 1e-36, 1e-36
	.align	32
.Ld01:	.double	0.1, 0.1, 0.1, 0.1
	.align	32
.Ld03:	.double	0.3, 0.3, 0.3, 0.3
	.align	32
.Ld06:	.double	0.6, 0.6, 0.6, 0.6
	.align	32
.Labs:	.quad	0x7fffffffffffffff, 0x7fffffffffffffff
	.quad	0x7fffffffffffffff, 0x7fffffffffffffff
	.align	8
.Lninf:	.quad	0xfff0000000000000

	.section .note.GNU-stack,"",@progbits

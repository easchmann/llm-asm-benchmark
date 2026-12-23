/* spark_weno: 5-point WENO-Z reconstruction, x86-64 AVX2, SysV ABI
 *
 * void spark_weno(long n,              %rdi
 *                 const double *q,     %rsi
 *                 const double *flat,  %rdx
 *                 double smalldens,    %xmm0
 *                 double smallpres,    %xmm1
 *                 double *qm,          %rcx
 *                 double *qp)          %r8
 *
 * Layout: variable v of cell i is q[7*(i+2)+v], so for cell i the stencil
 * cells i-2..i+2 start at byte offsets 0, 56, 112, 168, 224 from
 * p = q + 56*i.  Variables are contiguous in v, hence we vectorize over v:
 *   group A: v = 0..3   (loads at p+0)
 *   group B: v = 3..6   (loads at p+24)
 * The overlap lane (v=3) is computed identically in both groups and the
 * second store simply rewrites the same bit pattern.  The highest address
 * touched is p+248+31 = q + 56*(n-1) + 279 = (7*(n+4)*8 - 1), i.e. exactly
 * the last byte of q, so no out-of-bounds access occurs.
 */

	.section .rodata
	.align	32
.Lv1:		.double 1.0, 1.0, 1.0, 1.0
	.align	32
.Lv2:		.double 2.0, 2.0, 2.0, 2.0
	.align	32
.Lv3:		.double 3.0, 3.0, 3.0, 3.0
	.align	32
.Lv4:		.double 4.0, 4.0, 4.0, 4.0
	.align	32
.Lv5:		.double 5.0, 5.0, 5.0, 5.0
	.align	32
.Lv7:		.double 7.0, 7.0, 7.0, 7.0
	.align	32
.Lv11:		.double 11.0, 11.0, 11.0, 11.0
	.align	32
.Lvq:		.double 0.25, 0.25, 0.25, 0.25
	.align	32
.Lv1312:	.quad 0x3FF1555555555555, 0x3FF1555555555555	/* 13/12 */
		.quad 0x3FF1555555555555, 0x3FF1555555555555
	.align	32
.Lvs6:		.quad 0x3FC5555555555555, 0x3FC5555555555555	/* 1/6  */
		.quad 0x3FC5555555555555, 0x3FC5555555555555
	.align	32
.Lveps:		.double 1e-36, 1e-36, 1e-36, 1e-36
	.align	32
.Lvd1:		.double 0.1, 0.1, 0.1, 0.1
	.align	32
.Lvd2:		.double 0.6, 0.6, 0.6, 0.6
	.align	32
.Lvd3:		.double 0.3, 0.3, 0.3, 0.3
	.align	32
.Lvabs:		.quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
		.quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
	.align	32
.Lvminf:	.quad 0xFFF0000000000000, 0xFFF0000000000000
		.quad 0xFFF0000000000000, 0xFFF0000000000000

	.text

/* ---------------------------------------------------------------------- *
 * GRP off, clamp
 *   %r9  = q + 56*i      %r10 = qm + 56*i     %r11 = qp + 56*i
 *   %ymm15 = broadcast flat[i]
 *   \clamp = floor vector (-inf in lanes that must stay unclamped)
 * ---------------------------------------------------------------------- */
	.macro	GRP off, clamp
	/* stencil values s0..s4 */
	vmovupd	\off+0(%r9), %ymm0
	vmovupd	\off+56(%r9), %ymm1
	vmovupd	\off+112(%r9), %ymm2
	vmovupd	\off+168(%r9), %ymm3
	vmovupd	\off+224(%r9), %ymm4

	/* b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2  -> ymm5 */
	vmulpd	.Lv2(%rip), %ymm1, %ymm5
	vsubpd	%ymm5, %ymm0, %ymm5
	vaddpd	%ymm2, %ymm5, %ymm5
	vmulpd	%ymm5, %ymm5, %ymm5
	vmulpd	.Lv1312(%rip), %ymm5, %ymm5
	vmulpd	.Lv4(%rip), %ymm1, %ymm6
	vsubpd	%ymm6, %ymm0, %ymm6
	vmulpd	.Lv3(%rip), %ymm2, %ymm7
	vaddpd	%ymm7, %ymm6, %ymm6
	vmulpd	%ymm6, %ymm6, %ymm6
	vmulpd	.Lvq(%rip), %ymm6, %ymm6
	vaddpd	%ymm6, %ymm5, %ymm5

	/* b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2  -> ymm6 */
	vmulpd	.Lv2(%rip), %ymm2, %ymm6
	vsubpd	%ymm6, %ymm1, %ymm6
	vaddpd	%ymm3, %ymm6, %ymm6
	vmulpd	%ymm6, %ymm6, %ymm6
	vmulpd	.Lv1312(%rip), %ymm6, %ymm6
	vsubpd	%ymm3, %ymm1, %ymm7
	vmulpd	%ymm7, %ymm7, %ymm7
	vmulpd	.Lvq(%rip), %ymm7, %ymm7
	vaddpd	%ymm7, %ymm6, %ymm6

	/* b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2  -> ymm7 */
	vmulpd	.Lv2(%rip), %ymm3, %ymm7
	vsubpd	%ymm7, %ymm2, %ymm7
	vaddpd	%ymm4, %ymm7, %ymm7
	vmulpd	%ymm7, %ymm7, %ymm7
	vmulpd	.Lv1312(%rip), %ymm7, %ymm7
	vmulpd	.Lv3(%rip), %ymm2, %ymm8
	vmulpd	.Lv4(%rip), %ymm3, %ymm9
	vsubpd	%ymm9, %ymm8, %ymm8
	vaddpd	%ymm4, %ymm8, %ymm8
	vmulpd	%ymm8, %ymm8, %ymm8
	vmulpd	.Lvq(%rip), %ymm8, %ymm8
	vaddpd	%ymm8, %ymm7, %ymm7

	/* tau = |b1 - b3|  -> ymm8 */
	vsubpd	%ymm7, %ymm5, %ymm8
	vandpd	.Lvabs(%rip), %ymm8, %ymm8

	/* ck = 1 + tau/(bk + 1e-36)  -> ymm5, ymm6, ymm7 */
	vaddpd	.Lveps(%rip), %ymm5, %ymm5
	vdivpd	%ymm5, %ymm8, %ymm5
	vaddpd	.Lv1(%rip), %ymm5, %ymm5
	vaddpd	.Lveps(%rip), %ymm6, %ymm6
	vdivpd	%ymm6, %ymm8, %ymm6
	vaddpd	.Lv1(%rip), %ymm6, %ymm6
	vaddpd	.Lveps(%rip), %ymm7, %ymm7
	vdivpd	%ymm7, %ymm8, %ymm7
	vaddpd	.Lv1(%rip), %ymm7, %ymm7

	/* ---------------- right face ---------------- */
	vmulpd	.Lvd1(%rip), %ymm5, %ymm9	/* a1 = 0.1*c1 */
	vmulpd	.Lvd2(%rip), %ymm6, %ymm10	/* a2 = 0.6*c2 */
	vmulpd	.Lvd3(%rip), %ymm7, %ymm11	/* a3 = 0.3*c3 */
	vaddpd	%ymm10, %ymm9, %ymm12
	vaddpd	%ymm11, %ymm12, %ymm12
	vmovupd	.Lv1(%rip), %ymm8
	vdivpd	%ymm12, %ymm8, %ymm12		/* 1/(a1+a2+a3) */
	vmulpd	%ymm12, %ymm9, %ymm9		/* w1 */
	vmulpd	%ymm12, %ymm10, %ymm10		/* w2 */
	vmulpd	%ymm12, %ymm11, %ymm11		/* w3 */

	/* w1 * (2*s0 - 7*s1 + 11*s2)/6 */
	vmulpd	.Lv2(%rip), %ymm0, %ymm8
	vmulpd	.Lv7(%rip), %ymm1, %ymm12
	vsubpd	%ymm12, %ymm8, %ymm8
	vmulpd	.Lv11(%rip), %ymm2, %ymm12
	vaddpd	%ymm12, %ymm8, %ymm8
	vmulpd	.Lvs6(%rip), %ymm8, %ymm8
	vmulpd	%ymm8, %ymm9, %ymm9
	/* w2 * (-s1 + 5*s2 + 2*s3)/6 */
	vmulpd	.Lv5(%rip), %ymm2, %ymm8
	vsubpd	%ymm1, %ymm8, %ymm8
	vmulpd	.Lv2(%rip), %ymm3, %ymm12
	vaddpd	%ymm12, %ymm8, %ymm8
	vmulpd	.Lvs6(%rip), %ymm8, %ymm8
	vmulpd	%ymm8, %ymm10, %ymm10
	vaddpd	%ymm10, %ymm9, %ymm9
	/* w3 * (2*s2 + 5*s3 - s4)/6 */
	vmulpd	.Lv2(%rip), %ymm2, %ymm8
	vmulpd	.Lv5(%rip), %ymm3, %ymm12
	vaddpd	%ymm12, %ymm8, %ymm8
	vsubpd	%ymm4, %ymm8, %ymm8
	vmulpd	.Lvs6(%rip), %ymm8, %ymm8
	vmulpd	%ymm8, %ymm11, %ymm11
	vaddpd	%ymm11, %ymm9, %ymm9		/* r -> ymm9 */

	/* ---------------- left face ---------------- */
	vmulpd	.Lvd3(%rip), %ymm5, %ymm10	/* a1 = 0.3*c1 */
	vmulpd	.Lvd2(%rip), %ymm6, %ymm11	/* a2 = 0.6*c2 */
	vmulpd	.Lvd1(%rip), %ymm7, %ymm12	/* a3 = 0.1*c3 */
	vaddpd	%ymm11, %ymm10, %ymm5
	vaddpd	%ymm12, %ymm5, %ymm5
	vmovupd	.Lv1(%rip), %ymm6
	vdivpd	%ymm5, %ymm6, %ymm5		/* 1/(a1+a2+a3) */
	vmulpd	%ymm5, %ymm10, %ymm10		/* w1 */
	vmulpd	%ymm5, %ymm11, %ymm11		/* w2 */
	vmulpd	%ymm5, %ymm12, %ymm12		/* w3 */

	/* w1 * (-s0 + 5*s1 + 2*s2)/6 */
	vmulpd	.Lv5(%rip), %ymm1, %ymm5
	vsubpd	%ymm0, %ymm5, %ymm5
	vmulpd	.Lv2(%rip), %ymm2, %ymm6
	vaddpd	%ymm6, %ymm5, %ymm5
	vmulpd	.Lvs6(%rip), %ymm5, %ymm5
	vmulpd	%ymm5, %ymm10, %ymm10
	/* w2 * (2*s1 + 5*s2 - s3)/6 */
	vmulpd	.Lv2(%rip), %ymm1, %ymm5
	vmulpd	.Lv5(%rip), %ymm2, %ymm6
	vaddpd	%ymm6, %ymm5, %ymm5
	vsubpd	%ymm3, %ymm5, %ymm5
	vmulpd	.Lvs6(%rip), %ymm5, %ymm5
	vmulpd	%ymm5, %ymm11, %ymm11
	vaddpd	%ymm11, %ymm10, %ymm10
	/* w3 * (11*s2 - 7*s3 + 2*s4)/6 */
	vmulpd	.Lv11(%rip), %ymm2, %ymm5
	vmulpd	.Lv7(%rip), %ymm3, %ymm6
	vsubpd	%ymm6, %ymm5, %ymm5
	vmulpd	.Lv2(%rip), %ymm4, %ymm6
	vaddpd	%ymm6, %ymm5, %ymm5
	vmulpd	.Lvs6(%rip), %ymm5, %ymm5
	vmulpd	%ymm5, %ymm12, %ymm12
	vaddpd	%ymm12, %ymm10, %ymm10		/* l -> ymm10 */

	/* flattening: x <- f*x + (1-f)*s2 */
	vmovupd	.Lv1(%rip), %ymm5
	vsubpd	%ymm15, %ymm5, %ymm5
	vmulpd	%ymm2, %ymm5, %ymm5		/* (1-f)*s2 */
	vmulpd	%ymm15, %ymm9, %ymm9
	vaddpd	%ymm5, %ymm9, %ymm9
	vmulpd	%ymm15, %ymm10, %ymm10
	vaddpd	%ymm5, %ymm10, %ymm10

	/* if (r-s2)*(s2-l) <= 0 -> r = l = s2 */
	vsubpd	%ymm2, %ymm9, %ymm6
	vsubpd	%ymm10, %ymm2, %ymm7
	vmulpd	%ymm7, %ymm6, %ymm6
	vxorpd	%ymm7, %ymm7, %ymm7
	vcmppd	$2, %ymm7, %ymm6, %ymm6
	vblendvpd %ymm6, %ymm2, %ymm9, %ymm9
	vblendvpd %ymm6, %ymm2, %ymm10, %ymm10

	/* floors on density / pressure lanes, then store */
	vmaxpd	\clamp, %ymm9, %ymm9
	vmaxpd	\clamp, %ymm10, %ymm10
	vmovupd	%ymm9, \off(%r11)		/* qp */
	vmovupd	%ymm10, \off(%r10)		/* qm */
	.endm

/* ---------------------------------------------------------------------- */
	.globl	spark_weno
	.type	spark_weno,@function
spark_weno:
	test	%rdi, %rdi
	jle	.Lret

	/* clampA = [smalldens, -inf, -inf, -inf]   (lane 0 = density) */
	/* clampB = [-inf, smallpres, -inf, -inf]   (lane 1 = pressure, v=4) */
	vbroadcastsd %xmm0, %ymm14
	vbroadcastsd %xmm1, %ymm13
	vmovupd	.Lvminf(%rip), %ymm12
	vblendpd $1, %ymm14, %ymm12, %ymm14
	vblendpd $2, %ymm13, %ymm12, %ymm13

	mov	%rsi, %r9			/* q  + 56*i */
	mov	%rcx, %r10			/* qm + 56*i */
	mov	%r8,  %r11			/* qp + 56*i */

	.p2align 4
.Lloop:
	vbroadcastsd (%rdx), %ymm15		/* f = flat[i] */
	GRP	0,  %ymm14			/* v = 0..3 */
	GRP	24, %ymm13			/* v = 3..6 */
	add	$8, %rdx
	add	$56, %r9
	add	$56, %r10
	add	$56, %r11
	dec	%rdi
	jnz	.Lloop

.Lret:
	vzeroupper
	ret
	.size	spark_weno, .-spark_weno

	.section .note.GNU-stack,"",@progbits

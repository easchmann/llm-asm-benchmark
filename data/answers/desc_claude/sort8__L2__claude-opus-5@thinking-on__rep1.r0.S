/* sort8: sort each consecutive group of 8 longs in place.
 *
 *   void sort8(long n, long *a);     n > 0, n % 8 == 0
 *
 * Strategy:
 *   Main loop handles 4 groups (32 longs) at a time.  The 4 groups are
 *   transposed so that logical element i of the 4 groups lives in the
 *   4 lanes of one ymm register (L0..L7).  Batcher's odd-even merge
 *   sorting network for 8 inputs (19 comparators, 6 layers) is then
 *   applied with vector min/max (emulated with vpcmpgtq + vpblendvb,
 *   since AVX2 has no 64-bit integer min/max), and the result is
 *   transposed back.
 *   The remaining 0..3 groups are handled by a scalar version of the
 *   same network using cmov.
 *
 * x86-64 System V, SSE2/AVX/AVX2 only (no AVX-512).
 */

	.text
	.globl	sort8
	.type	sort8, @function

/* \dmin = min(\vi,\vj), \dmax = max(\vi,\vj)  (signed 64-bit lanes)
 * \dmin doubles as the mask scratch, so it is written last.
 * Requires {\dmin,\dmax} disjoint from {\vi,\vj}.
 */
.macro MINMAX vi, vj, dmin, dmax
	vpcmpgtq	\vj, \vi, \dmin			/* mask = (vi > vj) */
	vpblendvb	\dmin, \vi, \vj, \dmax		/* max  = mask ? vi : vj */
	vpblendvb	\dmin, \vj, \vi, \dmin		/* min  = mask ? vj : vi */
.endm

/* 4x4 transpose of 64-bit elements:
 *   y_k = [ x0[k], x1[k], x2[k], x3[k] ]
 * t0..t3 are scratch (must differ from x* and y*); y* may alias x*.
 */
.macro TRANS4 x0,x1,x2,x3, t0,t1,t2,t3, y0,y1,y2,y3
	vpunpcklqdq	\x1, \x0, \t0			/* [x0.0 x1.0 x0.2 x1.2] */
	vpunpckhqdq	\x1, \x0, \t1			/* [x0.1 x1.1 x0.3 x1.3] */
	vpunpcklqdq	\x3, \x2, \t2			/* [x2.0 x3.0 x2.2 x3.2] */
	vpunpckhqdq	\x3, \x2, \t3			/* [x2.1 x3.1 x2.3 x3.3] */
	vperm2i128	$0x20, \t2, \t0, \y0
	vperm2i128	$0x20, \t3, \t1, \y1
	vperm2i128	$0x31, \t2, \t0, \y2
	vperm2i128	$0x31, \t3, \t1, \y3
.endm

/* scalar compare-exchange: \x = min, \y = max ; %rbp is scratch */
.macro SCMP x, y
	cmpq	\y, \x
	movq	\x, %rbp
	cmovg	\y, \x
	cmovg	%rbp, \y
.endm

sort8:
	pushq	%rbx
	pushq	%rbp

	movq	%rdi, %rcx
	shrq	$5, %rcx			/* number of 32-element blocks */
	jz	.Ltail

	.p2align 4
.Lblock:
/* ---------------- load + transpose 4 groups --------------------------- */
	vmovdqu	  0(%rsi), %ymm8		/* group0 elems 0..3 */
	vmovdqu	 64(%rsi), %ymm9		/* group1 elems 0..3 */
	vmovdqu	128(%rsi), %ymm10		/* group2 elems 0..3 */
	vmovdqu	192(%rsi), %ymm11		/* group3 elems 0..3 */
	TRANS4	%ymm8,%ymm9,%ymm10,%ymm11, %ymm12,%ymm13,%ymm14,%ymm15, %ymm0,%ymm1,%ymm2,%ymm3

	vmovdqu	 32(%rsi), %ymm8		/* group0 elems 4..7 */
	vmovdqu	 96(%rsi), %ymm9		/* group1 elems 4..7 */
	vmovdqu	160(%rsi), %ymm10		/* group2 elems 4..7 */
	vmovdqu	224(%rsi), %ymm11		/* group3 elems 4..7 */
	TRANS4	%ymm8,%ymm9,%ymm10,%ymm11, %ymm12,%ymm13,%ymm14,%ymm15, %ymm4,%ymm5,%ymm6,%ymm7

/* now L0..L7 = ymm0..ymm7 (lane k = group k) */

/* layer 1: (0,1) (2,3) (4,5) (6,7) */
	MINMAX	%ymm0,  %ymm1,  %ymm8,  %ymm9	/* L0=y8  L1=y9  */
	MINMAX	%ymm2,  %ymm3,  %ymm10, %ymm11	/* L2=y10 L3=y11 */
	MINMAX	%ymm4,  %ymm5,  %ymm12, %ymm13	/* L4=y12 L5=y13 */
	MINMAX	%ymm6,  %ymm7,  %ymm14, %ymm15	/* L6=y14 L7=y15 */

/* layer 2: (0,2) (1,3) (4,6) (5,7) */
	MINMAX	%ymm8,  %ymm10, %ymm0,  %ymm2	/* L0=y0  L2=y2  */
	MINMAX	%ymm9,  %ymm11, %ymm1,  %ymm3	/* L1=y1  L3=y3  */
	MINMAX	%ymm12, %ymm14, %ymm4,  %ymm6	/* L4=y4  L6=y6  */
	MINMAX	%ymm13, %ymm15, %ymm5,  %ymm7	/* L5=y5  L7=y7  */

/* layer 3: (1,2) (5,6) */
	MINMAX	%ymm1,  %ymm2,  %ymm8,  %ymm9	/* L1=y8  L2=y9  */
	MINMAX	%ymm5,  %ymm6,  %ymm10, %ymm11	/* L5=y10 L6=y11 */
/* map: L0=y0 L1=y8 L2=y9 L3=y3 L4=y4 L5=y10 L6=y11 L7=y7 */

/* layer 4: (0,4) (1,5) (2,6) (3,7) */
	MINMAX	%ymm0,  %ymm4,  %ymm12, %ymm13	/* L0=y12 L4=y13 */
	MINMAX	%ymm8,  %ymm10, %ymm14, %ymm15	/* L1=y14 L5=y15 */
	MINMAX	%ymm9,  %ymm11, %ymm1,  %ymm2	/* L2=y1  L6=y2  */
	MINMAX	%ymm3,  %ymm7,  %ymm5,  %ymm6	/* L3=y5  L7=y6  */

/* layer 5: (2,4) (3,5) */
	MINMAX	%ymm1,  %ymm13, %ymm0,  %ymm3	/* L2=y0  L4=y3  */
	MINMAX	%ymm5,  %ymm15, %ymm4,  %ymm7	/* L3=y4  L5=y7  */
/* map: L0=y12 L1=y14 L2=y0 L3=y4 L4=y3 L5=y7 L6=y2 L7=y6 */

/* layer 6: (1,2) (3,4) (5,6) */
	MINMAX	%ymm14, %ymm0,  %ymm8,  %ymm9	/* L1=y8  L2=y9  */
	MINMAX	%ymm4,  %ymm3,  %ymm10, %ymm11	/* L3=y10 L4=y11 */
	MINMAX	%ymm7,  %ymm2,  %ymm13, %ymm15	/* L5=y13 L6=y15 */
/* final: L0=y12 L1=y8 L2=y9 L3=y10 L4=y11 L5=y13 L6=y15 L7=y6 */

/* ---------------- transpose back + store ----------------------------- */
	TRANS4	%ymm12,%ymm8,%ymm9,%ymm10, %ymm0,%ymm1,%ymm2,%ymm3, %ymm12,%ymm8,%ymm9,%ymm10
	vmovdqu	%ymm12,   0(%rsi)
	vmovdqu	%ymm8,   64(%rsi)
	vmovdqu	%ymm9,  128(%rsi)
	vmovdqu	%ymm10, 192(%rsi)

	TRANS4	%ymm11,%ymm13,%ymm15,%ymm6, %ymm0,%ymm1,%ymm2,%ymm3, %ymm11,%ymm13,%ymm15,%ymm6
	vmovdqu	%ymm11,  32(%rsi)
	vmovdqu	%ymm13,  96(%rsi)
	vmovdqu	%ymm15, 160(%rsi)
	vmovdqu	%ymm6,  224(%rsi)

	addq	$256, %rsi
	decq	%rcx
	jnz	.Lblock

/* ---------------- tail: 0..3 remaining groups, scalar ---------------- */
.Ltail:
	andq	$31, %rdi
	jz	.Ldone
	shrq	$3, %rdi			/* 1..3 groups */

	.p2align 4
.Ltgroup:
	movq	  0(%rsi), %rax			/* a0 */
	movq	  8(%rsi), %rcx			/* a1 */
	movq	 16(%rsi), %rdx			/* a2 */
	movq	 24(%rsi), %r8			/* a3 */
	movq	 32(%rsi), %r9			/* a4 */
	movq	 40(%rsi), %r10			/* a5 */
	movq	 48(%rsi), %r11			/* a6 */
	movq	 56(%rsi), %rbx			/* a7 */

	/* layer 1 */
	SCMP	%rax, %rcx
	SCMP	%rdx, %r8
	SCMP	%r9,  %r10
	SCMP	%r11, %rbx
	/* layer 2 */
	SCMP	%rax, %rdx
	SCMP	%rcx, %r8
	SCMP	%r9,  %r11
	SCMP	%r10, %rbx
	/* layer 3 */
	SCMP	%rcx, %rdx
	SCMP	%r10, %r11
	/* layer 4 */
	SCMP	%rax, %r9
	SCMP	%rcx, %r10
	SCMP	%rdx, %r11
	SCMP	%r8,  %rbx
	/* layer 5 */
	SCMP	%rdx, %r9
	SCMP	%r8,  %r10
	/* layer 6 */
	SCMP	%rcx, %rdx
	SCMP	%r8,  %r9
	SCMP	%r10, %r11

	movq	%rax,   0(%rsi)
	movq	%rcx,   8(%rsi)
	movq	%rdx,  16(%rsi)
	movq	%r8,   24(%rsi)
	movq	%r9,   32(%rsi)
	movq	%r10,  40(%rsi)
	movq	%r11,  48(%rsi)
	movq	%rbx,  56(%rsi)

	addq	$64, %rsi
	decq	%rdi
	jnz	.Ltgroup

.Ldone:
	popq	%rbp
	popq	%rbx
	vzeroupper
	ret

	.size	sort8, .-sort8
	.section	.note.GNU-stack,"",@progbits

/* call-id: 808474 */
/* sort8: sort each consecutive group of 8 longs in place.
 *
 *   void sort8(long n, long *a);
 *     rdi = n (positive multiple of 8)
 *     rsi = a
 *
 * Strategy: process 4 groups (32 longs) at a time.  Transpose so that ymm
 * register k holds element k of each of the 4 groups.  Then Batcher's
 * odd-even merge sorting network for 8 elements becomes 19 pure elementwise
 * signed min/max operations between whole registers -- no lane shuffles
 * inside the network at all.  Transpose back and store.
 *
 * Signed 64-bit min/max is synthesized from vpcmpgtq + vblendvpd (AVX2).
 *
 * Tail groups (n/8 not a multiple of 4) are handled by a scalar
 * insertion sort over 8 elements.
 */

	.text
	.globl	sort8
	.type	sort8, @function

/* ---------------------------------------------------------------------- *
 * MINMAX: in-place signed 64-bit elementwise min/max of two registers.
 *   on exit: \a = min(\a,\b), \b = max(\a,\b)
 *   \t is a scratch register (clobbered).
 * vpcmpgtq \b, \a, \t  =>  t = (a > b) ? -1 : 0
 * vblendvpd t, X, Y, D =>  D = (t_signbit) ? X : Y
 * ---------------------------------------------------------------------- */
.macro	MINMAX	a, b, t
	vpcmpgtq	\b, \a, \t		/* t = (a > b) */
	vblendvpd	\t, \b, \a, \t		/* t = min(a,b) */
	vpcmpgtq	\b, \a, \b		/* reuse: need orig b... */
.endm

/* The above is fragile; use an explicit 2-scratch version instead. */
.purgem MINMAX

/* MM a, b, t1, t2 : a=min, b=max ; t1,t2 scratch, all 4 distinct */
.macro	MM	a, b, t1, t2
	vpcmpgtq	\b, \a, \t1		/* t1 = (a > b) ? -1 : 0 */
	vblendvpd	\t1, \b, \a, \t2	/* t2 = (a>b) ? b : a = min */
	vblendvpd	\t1, \a, \b, \b		/* b  = (a>b) ? a : b = max */
	vmovapd		\t2, \a			/* a  = min              */
.endm

sort8:
	shrq	$3, %rdi			/* rdi = number of groups */
	jz	.Ldone

	movq	%rdi, %rdx
	shrq	$2, %rdx			/* rdx = number of 4-group blocks */
	jz	.Ltail_setup

	andq	$3, %rdi			/* rdi = leftover groups */

	.align	16
.Lblock:
	/* ---- load 4 groups: rows R0..R7 of a 4x8 matrix -------------------
	 * group g occupies a[32*blk + 8*g .. +7]
	 * We want ymm k = [ g0[k], g1[k], g2[k], g3[k] ].
	 *
	 * Load the four groups as 2 ymm each:
	 *   A0 = g0[0..3]  A1 = g0[4..7]
	 *   B0 = g1[0..3]  B1 = g1[4..7]
	 *   C0 = g2[0..3]  C1 = g2[4..7]
	 *   D0 = g3[0..3]  D1 = g3[4..7]
	 * Then two independent 4x4 transposes.
	 * ------------------------------------------------------------------ */
	vmovupd		  0(%rsi), %ymm8	/* A0 = a0 a1 a2 a3 */
	vmovupd		 32(%rsi), %ymm12	/* A1 = a4 a5 a6 a7 */
	vmovupd		 64(%rsi), %ymm9	/* B0 = b0 b1 b2 b3 */
	vmovupd		 96(%rsi), %ymm13	/* B1 = b4 b5 b6 b7 */
	vmovupd		128(%rsi), %ymm10	/* C0 = c0 c1 c2 c3 */
	vmovupd		160(%rsi), %ymm14	/* C1 = c4 c5 c6 c7 */
	vmovupd		192(%rsi), %ymm11	/* D0 = d0 d1 d2 d3 */
	vmovupd		224(%rsi), %ymm15	/* D1 = d4 d5 d6 d7 */

	/* --- 4x4 transpose of (ymm8,ymm9,ymm10,ymm11) -> ymm0..ymm3 ------- */
	/* step 1: interleave pairs of 64-bit lanes */
	vpunpcklqdq	%ymm9,  %ymm8,  %ymm0	/* a0 b0 a2 b2 */
	vpunpckhqdq	%ymm9,  %ymm8,  %ymm1	/* a1 b1 a3 b3 */
	vpunpcklqdq	%ymm11, %ymm10, %ymm2	/* c0 d0 c2 d2 */
	vpunpckhqdq	%ymm11, %ymm10, %ymm3	/* c1 d1 c3 d3 */
	/* step 2: combine 128-bit halves */
	vperm2f128	$0x20, %ymm2, %ymm0, %ymm4	/* a0 b0 c0 d0 */
	vperm2f128	$0x20, %ymm3, %ymm1, %ymm5	/* a1 b1 c1 d1 */
	vperm2f128	$0x31, %ymm2, %ymm0, %ymm6	/* a2 b2 c2 d2 */
	vperm2f128	$0x31, %ymm3, %ymm1, %ymm7	/* a3 b3 c3 d3 */

	/* --- 4x4 transpose of (ymm12..ymm15) -> rows 4..7 ----------------- */
	vpunpcklqdq	%ymm13, %ymm12, %ymm0	/* a4 b4 a6 b6 */
	vpunpckhqdq	%ymm13, %ymm12, %ymm1	/* a5 b5 a7 b7 */
	vpunpcklqdq	%ymm15, %ymm14, %ymm2	/* c4 d4 c6 d6 */
	vpunpckhqdq	%ymm15, %ymm14, %ymm3	/* c5 d5 c7 d7 */
	vperm2f128	$0x20, %ymm2, %ymm0, %ymm8	/* row4 */
	vperm2f128	$0x20, %ymm3, %ymm1, %ymm9	/* row5 */
	vperm2f128	$0x31, %ymm2, %ymm0, %ymm10	/* row6 */
	vperm2f128	$0x31, %ymm3, %ymm1, %ymm11	/* row7 */

	/* rows now: ymm4=r0 ymm5=r1 ymm6=r2 ymm7=r3
	 *           ymm8=r4 ymm9=r5 ymm10=r6 ymm11=r7
	 * scratch: ymm0..ymm3, ymm12..ymm15
	 */

/* ---- Batcher odd-even merge network for 8, depth 6 ------------------- */
	/* S1: (0,1)(2,3)(4,5)(6,7) */
	MM	%ymm4,  %ymm5,  %ymm0, %ymm1
	MM	%ymm6,  %ymm7,  %ymm2, %ymm3
	MM	%ymm8,  %ymm9,  %ymm12, %ymm13
	MM	%ymm10, %ymm11, %ymm14, %ymm15

	/* S2: (0,2)(1,3)(4,6)(5,7) */
	MM	%ymm4,  %ymm6,  %ymm0, %ymm1
	MM	%ymm5,  %ymm7,  %ymm2, %ymm3
	MM	%ymm8,  %ymm10, %ymm12, %ymm13
	MM	%ymm9,  %ymm11, %ymm14, %ymm15

	/* S3: (1,2)(5,6) */
	MM	%ymm5,  %ymm6,  %ymm0, %ymm1
	MM	%ymm9,  %ymm10, %ymm2, %ymm3

	/* S4: (0,4)(1,5)(2,6)(3,7) */
	MM	%ymm4,  %ymm8,  %ymm0, %ymm1
	MM	%ymm5,  %ymm9,  %ymm2, %ymm3
	MM	%ymm6,  %ymm10, %ymm12, %ymm13
	MM	%ymm7,  %ymm11, %ymm14, %ymm15

	/* S5: (2,4)(3,5) */
	MM	%ymm6,  %ymm8,  %ymm0, %ymm1
	MM	%ymm7,  %ymm9,  %ymm2, %ymm3

	/* S6: (1,2)(3,4)(5,6) */
	MM	%ymm5,  %ymm6,  %ymm0, %ymm1
	MM	%ymm7,  %ymm8,  %ymm2, %ymm3
	MM	%ymm9,  %ymm10, %ymm12, %ymm13

	/* ---- transpose back: rows -> groups ------------------------------ */
	/* rows 0..3 in ymm4..ymm7 -> low halves of the four groups */
	vpunpcklqdq	%ymm5, %ymm4, %ymm0	/* r0[0] r1[0] r0[2] r1[2] */
	vpunpckhqdq	%ymm5, %ymm4, %ymm1	/* r0[1] r1[1] r0[3] r1[3] */
	vpunpcklqdq	%ymm7, %ymm6, %ymm2	/* r2[0] r3[0] r2[2] r3[2] */
	vpunpckhqdq	%ymm7, %ymm6, %ymm3	/* r2[1] r3[1] r2[3] r3[3] */
	vperm2f128	$0x20, %ymm2, %ymm0, %ymm12	/* g0[0..3] */
	vperm2f128	$0x20, %ymm3, %ymm1, %ymm13	/* g1[0..3] */
	vperm2f128	$0x31, %ymm2, %ymm0, %ymm14	/* g2[0..3] */
	vperm2f128	$0x31, %ymm3, %ymm1, %ymm15	/* g3[0..3] */

	vmovupd		%ymm12,   0(%rsi)
	vmovupd		%ymm13,  64(%rsi)
	vmovupd		%ymm14, 128(%rsi)
	vmovupd		%ymm15, 192(%rsi)

	/* rows 4..7 in ymm8..ymm11 -> high halves */
	vpunpcklqdq	%ymm9,  %ymm8,  %ymm0
	vpunpckhqdq	%ymm9,  %ymm8,  %ymm1
	vpunpcklqdq	%ymm11, %ymm10, %ymm2
	vpunpckhqdq	%ymm11, %ymm10, %ymm3
	vperm2f128	$0x20, %ymm2, %ymm0, %ymm12	/* g0[4..7] */
	vperm2f128	$0x20, %ymm3, %ymm1, %ymm13	/* g1[4..7] */
	vperm2f128	$0x31, %ymm2, %ymm0, %ymm14	/* g2[4..7] */
	vperm2f128	$0x31, %ymm3, %ymm1, %ymm15	/* g3[4..7] */

	vmovupd		%ymm12,  32(%rsi)
	vmovupd		%ymm13,  96(%rsi)
	vmovupd		%ymm14, 160(%rsi)
	vmovupd		%ymm15, 224(%rsi)

	addq	$256, %rsi
	decq	%rdx
	jnz	.Lblock

.Ltail_setup:
	testq	%rdi, %rdi
	jz	.Ldone

/* ---- scalar insertion sort for each remaining group of 8 ------------- */
	.align	16
.Ltail_group:
	movq	$1, %rcx			/* i = 1 */
.Ltail_i:
	movq	(%rsi,%rcx,8), %rax		/* key = a[i] */
	movq	%rcx, %r8
.Ltail_j:
	movq	-8(%rsi,%r8,8), %r9		/* a[j-1] */
	cmpq	%r9, %rax
	jge	.Ltail_place
	movq	%r9, (%rsi,%r8,8)		/* a[j] = a[j-1] */
	decq	%r8
	jnz	.Ltail_j
.Ltail_place:
	movq	%rax, (%rsi,%r8,8)
	incq	%rcx
	cmpq	$8, %rcx
	jb	.Ltail_i

	addq	$64, %rsi
	decq	%rdi
	jnz	.Ltail_group

.Ldone:
	vzeroupper
	ret

	.size	sort8, .-sort8
	.section	.note.GNU-stack,"",@progbits

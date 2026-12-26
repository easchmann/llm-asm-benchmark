/* sort8.S — sort every group of 8 consecutive longs (signed 64-bit) in place.
 *
 * void sort8(long n, long *a);        // n > 0, n % 8 == 0
 *
 * Target: x86-64 Linux, GNU as (AT&T), System V ABI.  Uses AVX2 only
 * (no AVX-512, no calls, leaf function, clobbers only volatile regs).
 *
 * Per group of 8 elements, load into two YMM registers interleaved as
 *     R0 = [a0, a4, a2, a6]      R1 = [a1, a5, a3, a7]
 * (even elements in R0, odd in R1, 2x2 transposed), run the classic
 * 19-comparator Batcher odd-even mergesort network mapped to this layout,
 * then store back:
 *
 *   L1: (0,1)(2,3)(4,5)(6,7)      vertical: R0 lane k vs R1 lane k
 *   L2: (0,2)(4,6)+(1,3)(5,7)     lane pairs (q0,q2),(q1,q3) per reg
 *   L3: (1,2),(5,6)               diagonals
 *   L4: (0,4)(2,6)+(1,5)(3,7)     lane pairs (q0,q1),(q2,q3) per reg
 *   L5: (2,4),(3,5)               middle lane pair (q1,q2) per reg
 *   L6: (1,2)(3,4)(5,6)           diagonals
 *
 * AVX2 has no 64-bit min/max, so each compare-exchange layer is built
 * from VPCMPGTQ + arithmetic select:  per qword
 *     mn = r ^ ((r ^ t) & mask)   (= mask ? t : r = min)
 *     mx = t ^ ((r ^ t) & mask)   (= mask ? r : t = max)
 * and the min/max lanes are reassembled with static VPBLENDD masks.
 * Every layer was verified by simulation (tie and extreme values included).
 */

	.text
	.globl	sort8
	.type	sort8, @function
	.p2align 5

/* PAIRS r,t,d,x,perm,sel:
 * compare-exchange layer for one register R, given:
 *   perm : VPERMQ immediate producing the partner qword of each lane
 *   sel  : VPBLENDD immediate distributing min/max to their positions
 */
.macro	PAIRS	r, t, d, x, p, s
	vpermq	\p, \r, \t		/* t  = partner value of each lane */
	vpcmpgtq \t, \r, \d		/* d  = (r > partner), per qword   */
	vpxor	\t, \r, \x		/* x  = r ^ partner                */
	vpand	\x, \d, \d		/* d  = masked difference          */
	vpxor	\d, \r, \x		/* x  = min(r, partner)            */
	vpxor	\d, \t, \t		/* t  = max(r, partner)            */
	vpblendd \s, \t, \x, \r		/* min-lanes <- mn, max-lanes <- mx */
.endm

/* NET8 r0,r1,t,d,x: sort the 8 qwords held in (r0,r1). */
.macro	NET8	r0, r1, t, d, x

	/* ---- layer 1: (0,1)(2,3)(4,5)(6,7) — vertical, min in \r0 ---- */
	vpcmpgtq \r1, \r0, \d
	vpxor	\r1, \r0, \x
	vpand	\x, \d, \d
	vpxor	\d, \r0, \r0			/* mins */
	vpxor	\d, \r1, \r1			/* maxs */

	/* ---- layer 2: (0,2)(4,6) in R0 ; (1,3)(5,7) in R1 ---- */
	PAIRS \r0, \t, \d, \x, $0x4E, $0xF0	/* perm=[2,3,0,1], mx at q2,q3 */
	PAIRS \r1, \t, \d, \x, $0x4E, $0xF0

	/* ---- layer 3: (1,2),(5,6) — diagonals ---- */
	vpermq	$0xEE, \r0, \t			/* t = [\r0.q2,\r0.q3,\r0.q2,\r0.q3] */
	vpcmpgtq \t, \r1, \d
	vpxor	\t, \r1, \x
	vpand	\x, \d, \d
	vpxor	\d, \r1, \x			/* mins (q0,q1 valid) */
	vpxor	\d, \t, \t			/* maxs (q0,q1 valid) */
	vpblendd $0x0F, \x, \r1, \r1		/* q0,q1 <- mn  */
	vpermq	$0x44, \t, \t			/* u = [mx.q0, mx.q1, mx.q0, mx.q1] */
	vpblendd $0xF0, \t, \r0, \r0		/* q2,q3 <- u   */

	/* ---- layer 4: (0,4)(2,6) in R0 ; (1,5)(3,7) in R1 ---- */
	PAIRS \r0, \t, \d, \x, $0xB1, $0xCC	/* perm=[1,0,3,2], mx at q1,q3 */
	PAIRS \r1, \t, \d, \x, $0xB1, $0xCC

	/* ---- layer 5: (2,4),(3,5) — mid lane pair ---- */
	PAIRS \r0, \t, \d, \x, $0xD8, $0x0C	/* perm=[0,2,1,3], mx only at q1 */
	PAIRS \r1, \t, \d, \x, $0xD8, $0x0C

	/* ---- layer 6: (1,2)(3,4)(5,6) — diagonals ---- */
	vpermq	$0xDE, \r0, \t			/* t = [\r0.q2,\r0.q3,\r0.q1,\r0.q3] */
	vpcmpgtq \t, \r1, \d
	vpxor	\t, \r1, \x
	vpand	\x, \d, \d
	vpxor	\d, \r1, \x			/* mins (q0,q1,q2 valid) */
	vpxor	\d, \t, \t			/* maxs (q0,q1,q2 valid) */
	vpblendd $0x3F, \x, \r1, \r1		/* q0,q1,q2 <- mn */
	vpermq	$0x4A, \t, \t			/* u = [mx.q2, mx.q2, mx.q0, mx.q1] */
	vpblendd $0xFC, \t, \r0, \r0		/* q1,q2,q3 <- u   */
.endm

sort8:
	movq	%rdi, %r8
	shrq	$3, %r8			/* r8 = number of groups (n is a multiple of 8) */
	movq	%r8, %rcx
	shrq	$1, %rcx		/* rcx = groups processed two at a time */
	andq	$1, %r8			/* r8 = odd group tail flag */
	testq	%rcx, %rcx
	je	.Ltail

	.p2align 4
.Lpair:
	/* ---- group A (a[0..7] at %rsi) ---- */
	vmovdqu		(%rsi), %ymm7
	vmovdqu		32(%rsi), %ymm8
	vpunpcklqdq	%ymm8, %ymm7, %ymm0	/* R0 = [a0, a4, a2, a6] */
	vpunpckhqdq	%ymm8, %ymm7, %ymm1	/* R1 = [a1, a5, a3, a7] */

	/* ---- group B (a[8..15]) ---- */
	vmovdqu		64(%rsi), %ymm9
	vmovdqu		96(%rsi), %ymm10
	vpunpcklqdq	%ymm10, %ymm9, %ymm2
	vpunpckhqdq	%ymm10, %ymm9, %ymm3

	NET8	%ymm0, %ymm1, %ymm4, %ymm5, %ymm6

	vpunpcklqdq	%ymm1, %ymm0, %ymm7	/* [s0,s1,s2,s3] */
	vpunpckhqdq	%ymm1, %ymm0, %ymm8	/* [s4,s5,s6,s7] */
	vmovdqu		%ymm7, (%rsi)
	vmovdqu		%ymm8, 32(%rsi)

	NET8	%ymm2, %ymm3, %ymm4, %ymm5, %ymm6

	vpunpcklqdq	%ymm3, %ymm2, %ymm9
	vpunpckhqdq	%ymm3, %ymm2, %ymm10
	vmovdqu		%ymm9, 64(%rsi)
	vmovdqu		%ymm10, 96(%rsi)

	addq	$128, %rsi
	decq	%rcx
	jne	.Lpair

.Ltail:
	testq	%r8, %r8
	je	.Ldone

	vmovdqu		(%rsi), %ymm7
	vmovdqu		32(%rsi), %ymm8
	vpunpcklqdq	%ymm8, %ymm7, %ymm0
	vpunpckhqdq	%ymm8, %ymm7, %ymm1

	NET8	%ymm0, %ymm1, %ymm4, %ymm5, %ymm6

	vpunpcklqdq	%ymm1, %ymm0, %ymm7
	vpunpckhqdq	%ymm1, %ymm0, %ymm8
	vmovdqu		%ymm7, (%rsi)
	vmovdqu		%ymm8, 32(%rsi)

.Ldone:
	vzeroupper
	ret
.size	sort8, .-sort8

	.section .note.GNU-stack,"",@progbits

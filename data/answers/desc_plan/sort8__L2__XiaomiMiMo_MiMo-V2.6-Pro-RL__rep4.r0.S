/*
 * sort8(long n, long *a)        x86-64, AT&T, System V
 *
 * n is a positive multiple of 8.  For every group g in [0, n/8) the eight
 * elements a[8g], ..., a[8g+7] are permuted in place into ascending order
 * (signed 64-bit order).
 *
 *  - SSE2 / AVX / AVX2 only (no AVX-512), no calls, no stack usage.
 *  - rdi = n, rsi = a; no callee-saved register is touched.
 *
 * Every group is sorted with a fixed 19 comparator Batcher sorting network.
 * Several groups are processed at once: the k-th element of each processed
 * group is put into lane k of a vector register R_k, so a comparator of the
 * network becomes a lane-wise min/max and needs no shuffling at all.
 *   - main loop : 4 groups at a time, 256 bit registers (256 bytes/iter)
 *   - tail      : 2 groups with 128 bit registers, then 1 group with 128 bit
 *                 registers (only 8-byte accesses, never past a[n-1]).
 */

	.text
	.globl	sort8
	.type	sort8, @function

/* Directed lane-wise compare-exchange of two vector registers:
   after it, a = min(a,b) and b = max(a,b) for every 64-bit lane.
   t and m are scratch registers (never data registers).            */
.macro	cmpx  a, b, t, m
	vpcmpgtq	%\b, %\a, %\m	/* m = (a > b) ? ~0 : 0          */
	vpxor		%\b, %\a, %\t	/* t = a ^ b                     */
	vpand		%\m, %\t, %\t	/* t = (a^b) & m   (swap mask)   */
	vpxor		%\t, %\a, %\a	/* a = min(a,b)                  */
	vpxor		%\t, %\b, %\b	/* b = max(a,b)                  */
.endm

sort8:
	mov	%rdi, %rcx
	shr	$3, %rcx		/* rcx = number of groups        */
	mov	%rcx, %rax
	and	$3, %rax		/* rax = leftover groups (0..3)  */
	shr	$2, %rcx		/* rcx = blocks of 4 groups      */
	test	%rcx, %rcx
	jz	.Ltails

	.p2align 4
.Lblock:
	/* ---- load 4 groups = 32 longs = 256 bytes ---- */
	vmovdqu	0(%rsi), %ymm0		/* g0 e0..e3 */
	vmovdqu	32(%rsi), %ymm1		/* g0 e4..e7 */
	vmovdqu	64(%rsi), %ymm2		/* g1 e0..e3 */
	vmovdqu	96(%rsi), %ymm3		/* g1 e4..e7 */
	vmovdqu	128(%rsi), %ymm4	/* g2 e0..e3 */
	vmovdqu	160(%rsi), %ymm5	/* g2 e4..e7 */
	vmovdqu	192(%rsi), %ymm6	/* g3 e0..e3 */
	vmovdqu	224(%rsi), %ymm7	/* g3 e4..e7 */

	/* ---- forward transpose ---- */
	vpunpcklqdq	%ymm2, %ymm0, %ymm8	/* [g0e0 g1e0 g0e2 g1e2] */
	vpunpckhqdq	%ymm2, %ymm0, %ymm9	/* [g0e1 g1e1 g0e3 g1e3] */
	vpunpcklqdq	%ymm3, %ymm1, %ymm10	/* [g0e4 g1e4 g0e6 g1e6] */
	vpunpckhqdq	%ymm3, %ymm1, %ymm11	/* [g0e5 g1e5 g0e7 g1e7] */
	vpunpcklqdq	%ymm6, %ymm4, %ymm12	/* [g2e0 g3e0 g2e2 g3e2] */
	vpunpckhqdq	%ymm6, %ymm4, %ymm13	/* [g2e1 g3e1 g2e3 g3e3] */
	vpunpcklqdq	%ymm7, %ymm5, %ymm14	/* [g2e4 g3e4 g2e6 g3e6] */
	vpunpckhqdq	%ymm7, %ymm5, %ymm15	/* [g2e5 g3e5 g2e7 g3e7] */

	/* ymmk = ( g0ek g1ek g2ek g3ek ) */
	vperm2i128	$0x20, %ymm12, %ymm8, %ymm0	/* R0 */
	vperm2i128	$0x20, %ymm13, %ymm9, %ymm1	/* R1 */
	vperm2i128	$0x31, %ymm12, %ymm8, %ymm2	/* R2 */
	vperm2i128	$0x31, %ymm13, %ymm9, %ymm3	/* R3 */
	vperm2i128	$0x20, %ymm14, %ymm10, %ymm4	/* R4 */
	vperm2i128	$0x20, %ymm15, %ymm11, %ymm5	/* R5 */
	vperm2i128	$0x31, %ymm14, %ymm10, %ymm6	/* R6 */
	vperm2i128	$0x31, %ymm15, %ymm11, %ymm7	/* R7 */

	/* ---- sorting network, 19 comparators, 256 bit ---- */
	cmpx ymm0, ymm1, ymm8, ymm14
	cmpx ymm2, ymm3, ymm8, ymm14
	cmpx ymm4, ymm5, ymm8, ymm14
	cmpx ymm6, ymm7, ymm8, ymm14
	cmpx ymm0, ymm2, ymm8, ymm14
	cmpx ymm1, ymm3, ymm8, ymm14
	cmpx ymm4, ymm6, ymm8, ymm14
	cmpx ymm5, ymm7, ymm8, ymm14
	cmpx ymm1, ymm2, ymm8, ymm14
	cmpx ymm5, ymm6, ymm8, ymm14
	cmpx ymm0, ymm4, ymm8, ymm14
	cmpx ymm1, ymm5, ymm8, ymm14
	cmpx ymm2, ymm6, ymm8, ymm14
	cmpx ymm3, ymm7, ymm8, ymm14
	cmpx ymm2, ymm4, ymm8, ymm14
	cmpx ymm3, ymm5, ymm8, ymm14
	cmpx ymm1, ymm2, ymm8, ymm14
	cmpx ymm3, ymm4, ymm8, ymm14
	cmpx ymm5, ymm6, ymm8, ymm14

	/* ---- inverse transpose ---- */
	vpunpcklqdq	%ymm1, %ymm0, %ymm8	/* [g0e0 g0e1 g2e0 g2e1] */
	vpunpckhqdq	%ymm1, %ymm0, %ymm9	/* [g1e0 g1e1 g3e0 g3e1] */
	vpunpcklqdq	%ymm3, %ymm2, %ymm10	/* [g0e2 g0e3 g2e2 g2e3] */
	vpunpckhqdq	%ymm3, %ymm2, %ymm11	/* [g1e2 g1e3 g3e2 g3e3] */
	vpunpcklqdq	%ymm5, %ymm4, %ymm12	/* [g0e4 g0e5 g2e4 g2e5] */
	vpunpckhqdq	%ymm5, %ymm4, %ymm13	/* [g1e4 g1e5 g3e4 g3e5] */
	vpunpcklqdq	%ymm7, %ymm6, %ymm14	/* [g0e6 g0e7 g2e6 g2e7] */
	vpunpckhqdq	%ymm7, %ymm6, %ymm15	/* [g1e6 g1e7 g3e6 g3e7] */

	vperm2i128	$0x20, %ymm10, %ymm8, %ymm0
	vmovdqu	%ymm0, 0(%rsi)		/* g0 e0..e3 */
	vperm2i128	$0x20, %ymm11, %ymm9, %ymm1
	vmovdqu	%ymm1, 64(%rsi)		/* g1 e0..e3 */
	vperm2i128	$0x31, %ymm10, %ymm8, %ymm2
	vmovdqu	%ymm2, 128(%rsi)	/* g2 e0..e3 */
	vperm2i128	$0x31, %ymm11, %ymm9, %ymm3
	vmovdqu	%ymm3, 192(%rsi)	/* g3 e0..e3 */
	vperm2i128	$0x20, %ymm14, %ymm12, %ymm4
	vmovdqu	%ymm4, 32(%rsi)		/* g0 e4..e7 */
	vperm2i128	$0x20, %ymm15, %ymm13, %ymm5
	vmovdqu	%ymm5, 96(%rsi)		/* g1 e4..e7 */
	vperm2i128	$0x31, %ymm14, %ymm12, %ymm6
	vmovdqu	%ymm6, 160(%rsi)	/* g2 e4..e7 */
	vperm2i128	$0x31, %ymm15, %ymm13, %ymm7
	vmovdqu	%ymm7, 224(%rsi)	/* g3 e4..e7 */

	add	$256, %rsi
	dec	%rcx
	jnz	.Lblock

.Ltails:
	test	$2, %al
	jz	.Lchk1

	/* ============ tail: 2 groups, 128 bytes, 128 bit ============ */
	vmovdqu	0(%rsi), %xmm8		/* A0 A1 */
	vmovdqu	16(%rsi), %xmm9		/* A2 A3 */
	vmovdqu	32(%rsi), %xmm10	/* A4 A5 */
	vmovdqu	48(%rsi), %xmm11	/* A6 A7 */
	vmovdqu	64(%rsi), %xmm12	/* B0 B1 */
	vmovdqu	80(%rsi), %xmm13	/* B2 B3 */
	vmovdqu	96(%rsi), %xmm14	/* B4 B5 */
	vmovdqu	112(%rsi), %xmm15	/* B6 B7 */

	/* xmmk = ( Ak Bk ) */
	vpunpcklqdq	%xmm12, %xmm8, %xmm0
	vpunpckhqdq	%xmm12, %xmm8, %xmm1
	vpunpcklqdq	%xmm13, %xmm9, %xmm2
	vpunpckhqdq	%xmm13, %xmm9, %xmm3
	vpunpcklqdq	%xmm14, %xmm10, %xmm4
	vpunpckhqdq	%xmm14, %xmm10, %xmm5
	vpunpcklqdq	%xmm15, %xmm11, %xmm6
	vpunpckhqdq	%xmm15, %xmm11, %xmm7

	/* ---- sorting network, 19 comparators, 128 bit ---- */
	cmpx xmm0, xmm1, xmm8, xmm14
	cmpx xmm2, xmm3, xmm8, xmm14
	cmpx xmm4, xmm5, xmm8, xmm14
	cmpx xmm6, xmm7, xmm8, xmm14
	cmpx xmm0, xmm2, xmm8, xmm14
	cmpx xmm1, xmm3, xmm8, xmm14
	cmpx xmm4, xmm6, xmm8, xmm14
	cmpx xmm5, xmm7, xmm8, xmm14
	cmpx xmm1, xmm2, xmm8, xmm14
	cmpx xmm5, xmm6, xmm8, xmm14
	cmpx xmm0, xmm4, xmm8, xmm14
	cmpx xmm1, xmm5, xmm8, xmm14
	cmpx xmm2, xmm6, xmm8, xmm14
	cmpx xmm3, xmm7, xmm8, xmm14
	cmpx xmm2, xmm4, xmm8, xmm14
	cmpx xmm3, xmm5, xmm8, xmm14
	cmpx xmm1, xmm2, xmm8, xmm14
	cmpx xmm3, xmm4, xmm8, xmm14
	cmpx xmm5, xmm6, xmm8, xmm14

	/* ---- back to memory order ---- */
	vpunpcklqdq	%xmm1, %xmm0, %xmm8	/* A0 A1 */
	vmovdqu	%xmm8, 0(%rsi)
	vpunpcklqdq	%xmm3, %xmm2, %xmm8	/* A2 A3 */
	vmovdqu	%xmm8, 16(%rsi)
	vpunpcklqdq	%xmm5, %xmm4, %xmm8	/* A4 A5 */
	vmovdqu	%xmm8, 32(%rsi)
	vpunpcklqdq	%xmm7, %xmm6, %xmm8	/* A6 A7 */
	vmovdqu	%xmm8, 48(%rsi)
	vpunpckhqdq	%xmm1, %xmm0, %xmm8	/* B0 B1 */
	vmovdqu	%xmm8, 64(%rsi)
	vpunpckhqdq	%xmm3, %xmm2, %xmm8	/* B2 B3 */
	vmovdqu	%xmm8, 80(%rsi)
	vpunpckhqdq	%xmm5, %xmm4, %xmm8	/* B4 B5 */
	vmovdqu	%xmm8, 96(%rsi)
	vpunpckhqdq	%xmm7, %xmm6, %xmm8	/* B6 B7 */
	vmovdqu	%xmm8, 112(%rsi)

	add	$128, %rsi

.Lchk1:
	test	$1, %al
	jz	.Lret

	/* ============ tail: 1 group, 64 bytes, 128 bit ============ */
	vmovq	0(%rsi), %xmm0
	vmovq	8(%rsi), %xmm1
	vmovq	16(%rsi), %xmm2
	vmovq	24(%rsi), %xmm3
	vmovq	32(%rsi), %xmm4
	vmovq	40(%rsi), %xmm5
	vmovq	48(%rsi), %xmm6
	vmovq	56(%rsi), %xmm7

	/* ---- sorting network, 19 comparators, 128 bit ---- */
	cmpx xmm0, xmm1, xmm8, xmm14
	cmpx xmm2, xmm3, xmm8, xmm14
	cmpx xmm4, xmm5, xmm8, xmm14
	cmpx xmm6, xmm7, xmm8, xmm14
	cmpx xmm0, xmm2, xmm8, xmm14
	cmpx xmm1, xmm3, xmm8, xmm14
	cmpx xmm4, xmm6, xmm8, xmm14
	cmpx xmm5, xmm7, xmm8, xmm14
	cmpx xmm1, xmm2, xmm8, xmm14
	cmpx xmm5, xmm6, xmm8, xmm14
	cmpx xmm0, xmm4, xmm8, xmm14
	cmpx xmm1, xmm5, xmm8, xmm14
	cmpx xmm2, xmm6, xmm8, xmm14
	cmpx xmm3, xmm7, xmm8, xmm14
	cmpx xmm2, xmm4, xmm8, xmm14
	cmpx xmm3, xmm5, xmm8, xmm14
	cmpx xmm1, xmm2, xmm8, xmm14
	cmpx xmm3, xmm4, xmm8, xmm14
	cmpx xmm5, xmm6, xmm8, xmm14

	vmovq	%xmm0, 0(%rsi)
	vmovq	%xmm1, 8(%rsi)
	vmovq	%xmm2, 16(%rsi)
	vmovq	%xmm3, 24(%rsi)
	vmovq	%xmm4, 32(%rsi)
	vmovq	%xmm5, 40(%rsi)
	vmovq	%xmm6, 48(%rsi)
	vmovq	%xmm7, 56(%rsi)

.Lret:
	ret
	.size	sort8, .-sort8

	.section .note.GNU-stack,"",@progbits

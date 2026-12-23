/* sort8.S  --  void sort8(long n, long *a)
 *
 * Sorts every group of 8 consecutive longs into ascending order.
 * n is a positive multiple of 8.
 *
 * Strategy: Batcher odd-even merge sorting network for 8 elements
 * (19 compare-exchanges, depth 6).
 *
 *   layer 1: (0,1)(2,3)(4,5)(6,7)
 *   layer 2: (0,2)(1,3)(4,6)(5,7)
 *   layer 3: (1,2)(5,6)
 *   layer 4: (0,4)(2,6)(1,5)(3,7)
 *   layer 5: (2,4)(3,5)
 *   layer 6: (1,2)(3,4)(5,6)
 *
 * Fast path: 4 groups (32 longs) at a time.  The 4x8 block is transposed
 * with vpunpck?qdq / vperm2i128 so that ymm0..ymm7 hold "element i of the
 * 4 groups".  All 19 comparators then become branch-free, shuffle-free
 * vpcmpgtq + vpblendvb pairs operating on 4 groups in parallel.
 * Tail (0..3 remaining groups): scalar network with cmov.
 */

	.text
	.globl	sort8
	.type	sort8, @function

/* vector compare-exchange: \x = min(\x,\y), \y = max(\x,\y) (per 64-bit lane)
 * uses %ymm8, %ymm9 as scratch */
.macro	VCX x, y
	vpcmpgtq	\y, \x, %ymm8		/* mask = (x > y) */
	vpblendvb	%ymm8, \y, \x, %ymm9	/* ymm9 = min */
	vpblendvb	%ymm8, \x, \y, \y	/* y    = max */
	vmovdqa		%ymm9, \x
.endm

/* scalar compare-exchange, uses %rax as scratch */
.macro	SCX x, y
	mov	\x, %rax
	cmp	\y, \x			/* flags from x - y */
	cmovg	\y, \x			/* x = min(x,y) */
	cmovg	%rax, \y		/* y = max(x,y) */
.endm

sort8:
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13

	mov	%rdi, %rdx		/* rdx = elements remaining */
	cmp	$32, %rdx
	jb	.Ltail

/* ---------------- 4 groups (32 longs, 256 bytes) per iteration ---------- */
	.p2align 4
.Lblock:
	/* ---- load + transpose low halves: a[g][0..3] for g = 0..3 ---- */
	vmovdqu		0(%rsi),   %ymm8	/* g0: e0 e1 e2 e3 */
	vmovdqu		64(%rsi),  %ymm9	/* g1 */
	vmovdqu		128(%rsi), %ymm10	/* g2 */
	vmovdqu		192(%rsi), %ymm11	/* g3 */
	vpunpcklqdq	%ymm9,  %ymm8,  %ymm12	/* g0e0 g1e0 g0e2 g1e2 */
	vpunpckhqdq	%ymm9,  %ymm8,  %ymm13	/* g0e1 g1e1 g0e3 g1e3 */
	vpunpcklqdq	%ymm11, %ymm10, %ymm14	/* g2e0 g3e0 g2e2 g3e2 */
	vpunpckhqdq	%ymm11, %ymm10, %ymm15	/* g2e1 g3e1 g2e3 g3e3 */
	vperm2i128	$0x20, %ymm14, %ymm12, %ymm0	/* e0 of g0..g3 */
	vperm2i128	$0x31, %ymm14, %ymm12, %ymm2	/* e2 */
	vperm2i128	$0x20, %ymm15, %ymm13, %ymm1	/* e1 */
	vperm2i128	$0x31, %ymm15, %ymm13, %ymm3	/* e3 */

	/* ---- load + transpose high halves: a[g][4..7] ---- */
	vmovdqu		32(%rsi),  %ymm8
	vmovdqu		96(%rsi),  %ymm9
	vmovdqu		160(%rsi), %ymm10
	vmovdqu		224(%rsi), %ymm11
	vpunpcklqdq	%ymm9,  %ymm8,  %ymm12
	vpunpckhqdq	%ymm9,  %ymm8,  %ymm13
	vpunpcklqdq	%ymm11, %ymm10, %ymm14
	vpunpckhqdq	%ymm11, %ymm10, %ymm15
	vperm2i128	$0x20, %ymm14, %ymm12, %ymm4	/* e4 */
	vperm2i128	$0x31, %ymm14, %ymm12, %ymm6	/* e6 */
	vperm2i128	$0x20, %ymm15, %ymm13, %ymm5	/* e5 */
	vperm2i128	$0x31, %ymm15, %ymm13, %ymm7	/* e7 */

	/* ---- sorting network, 4 groups in parallel ---- */
	VCX	%ymm0, %ymm1
	VCX	%ymm2, %ymm3
	VCX	%ymm4, %ymm5
	VCX	%ymm6, %ymm7

	VCX	%ymm0, %ymm2
	VCX	%ymm1, %ymm3
	VCX	%ymm4, %ymm6
	VCX	%ymm5, %ymm7

	VCX	%ymm1, %ymm2
	VCX	%ymm5, %ymm6

	VCX	%ymm0, %ymm4
	VCX	%ymm2, %ymm6
	VCX	%ymm1, %ymm5
	VCX	%ymm3, %ymm7

	VCX	%ymm2, %ymm4
	VCX	%ymm3, %ymm5

	VCX	%ymm1, %ymm2
	VCX	%ymm3, %ymm4
	VCX	%ymm5, %ymm6

	/* ---- transpose back + store low halves ---- */
	vpunpcklqdq	%ymm1, %ymm0, %ymm8	/* g0e0 g0e1 g2e0 g2e1 */
	vpunpckhqdq	%ymm1, %ymm0, %ymm9	/* g1e0 g1e1 g3e0 g3e1 */
	vpunpcklqdq	%ymm3, %ymm2, %ymm10	/* g0e2 g0e3 g2e2 g2e3 */
	vpunpckhqdq	%ymm3, %ymm2, %ymm11	/* g1e2 g1e3 g3e2 g3e3 */
	vperm2i128	$0x20, %ymm10, %ymm8,  %ymm12
	vperm2i128	$0x31, %ymm10, %ymm8,  %ymm13
	vperm2i128	$0x20, %ymm11, %ymm9,  %ymm14
	vperm2i128	$0x31, %ymm11, %ymm9,  %ymm15
	vmovdqu		%ymm12, 0(%rsi)		/* g0[0..3] */
	vmovdqu		%ymm13, 128(%rsi)	/* g2[0..3] */
	vmovdqu		%ymm14, 64(%rsi)	/* g1[0..3] */
	vmovdqu		%ymm15, 192(%rsi)	/* g3[0..3] */

	/* ---- transpose back + store high halves ---- */
	vpunpcklqdq	%ymm5, %ymm4, %ymm8
	vpunpckhqdq	%ymm5, %ymm4, %ymm9
	vpunpcklqdq	%ymm7, %ymm6, %ymm10
	vpunpckhqdq	%ymm7, %ymm6, %ymm11
	vperm2i128	$0x20, %ymm10, %ymm8,  %ymm12
	vperm2i128	$0x31, %ymm10, %ymm8,  %ymm13
	vperm2i128	$0x20, %ymm11, %ymm9,  %ymm14
	vperm2i128	$0x31, %ymm11, %ymm9,  %ymm15
	vmovdqu		%ymm12, 32(%rsi)	/* g0[4..7] */
	vmovdqu		%ymm13, 160(%rsi)	/* g2[4..7] */
	vmovdqu		%ymm14, 96(%rsi)	/* g1[4..7] */
	vmovdqu		%ymm15, 224(%rsi)	/* g3[4..7] */

	add	$256, %rsi
	sub	$32, %rdx
	cmp	$32, %rdx
	jae	.Lblock

/* ---------------- tail: 0..3 remaining groups, one at a time ----------- */
.Ltail:
	test	%rdx, %rdx
	je	.Ldone

	.p2align 4
.Lone:
	mov	0(%rsi),  %r8		/* e0 */
	mov	8(%rsi),  %r9		/* e1 */
	mov	16(%rsi), %r10		/* e2 */
	mov	24(%rsi), %r11		/* e3 */
	mov	32(%rsi), %rbx		/* e4 */
	mov	40(%rsi), %rbp		/* e5 */
	mov	48(%rsi), %r12		/* e6 */
	mov	56(%rsi), %r13		/* e7 */

	SCX	%r8,  %r9		/* (0,1) */
	SCX	%r10, %r11		/* (2,3) */
	SCX	%rbx, %rbp		/* (4,5) */
	SCX	%r12, %r13		/* (6,7) */

	SCX	%r8,  %r10		/* (0,2) */
	SCX	%r9,  %r11		/* (1,3) */
	SCX	%rbx, %r12		/* (4,6) */
	SCX	%rbp, %r13		/* (5,7) */

	SCX	%r9,  %r10		/* (1,2) */
	SCX	%rbp, %r12		/* (5,6) */

	SCX	%r8,  %rbx		/* (0,4) */
	SCX	%r10, %r12		/* (2,6) */
	SCX	%r9,  %rbp		/* (1,5) */
	SCX	%r11, %r13		/* (3,7) */

	SCX	%r10, %rbx		/* (2,4) */
	SCX	%r11, %rbp		/* (3,5) */

	SCX	%r9,  %r10		/* (1,2) */
	SCX	%r11, %rbx		/* (3,4) */
	SCX	%rbp, %r12		/* (5,6) */

	mov	%r8,  0(%rsi)
	mov	%r9,  8(%rsi)
	mov	%r10, 16(%rsi)
	mov	%r11, 24(%rsi)
	mov	%rbx, 32(%rsi)
	mov	%rbp, 40(%rsi)
	mov	%r12, 48(%rsi)
	mov	%r13, 56(%rsi)

	add	$64, %rsi
	sub	$8, %rdx
	jne	.Lone

.Ldone:
	vzeroupper
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret

	.size	sort8, .-sort8
	.section	.note.GNU-stack,"",@progbits

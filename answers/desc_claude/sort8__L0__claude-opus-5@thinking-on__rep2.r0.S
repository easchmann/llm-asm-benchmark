/* sort8: apply a 19-comparator sorting network to each block of 8 longs.
 * void sort8(long n, long *a);   n = multiple of 8, n > 0
 * SysV: rdi = n, rsi = a
 * call-id: 874038
 */

	.text

/* ---- vector compare-exchange: min -> \a, max -> \b (per 64-bit lane) ---- */
.macro CEV a, b
	vpcmpgtq	\b, \a, %ymm0		/* mask = (a > b) */
	vpblendvb	%ymm0, \a, \b, %ymm1	/* tmp = mask ? a : b  = max   */
	vpblendvb	%ymm0, \b, \a, \a	/* a   = mask ? b : a  = min   */
	vmovdqa		%ymm1, \b		/* b   = max                   */
.endm

/* ---- scalar compare-exchange: min -> \a, max -> \b (clobbers rax) ---- */
.macro CES a, b
	mov	\a, %rax
	cmp	\b, \a				/* flags from (a - b) */
	cmovg	\b, \a
	cmovg	%rax, \b
.endm

/* ---- the network, vector flavour: v0..v7 = ymm4..ymm11 ---- */
.macro NETV
	CEV	%ymm4,  %ymm5			/* (0,1) */
	CEV	%ymm6,  %ymm7			/* (2,3) */
	CEV	%ymm8,  %ymm9			/* (4,5) */
	CEV	%ymm10, %ymm11			/* (6,7) */
	CEV	%ymm4,  %ymm6			/* (0,2) */
	CEV	%ymm5,  %ymm7			/* (1,3) */
	CEV	%ymm8,  %ymm10			/* (4,6) */
	CEV	%ymm9,  %ymm11			/* (5,7) */
	CEV	%ymm5,  %ymm6			/* (1,2) */
	CEV	%ymm9,  %ymm10			/* (5,6) */
	CEV	%ymm4,  %ymm8			/* (0,4) */
	CEV	%ymm7,  %ymm11			/* (3,7) */
	CEV	%ymm5,  %ymm9			/* (1,5) */
	CEV	%ymm6,  %ymm10			/* (2,6) */
	CEV	%ymm5,  %ymm8			/* (1,4) */
	CEV	%ymm7,  %ymm10			/* (3,6) */
	CEV	%ymm6,  %ymm8			/* (2,4) */
	CEV	%ymm7,  %ymm9			/* (3,5) */
	CEV	%ymm7,  %ymm8			/* (3,4) */
.endm

/* ---- the network, scalar flavour: v0..v7 = r8..r15 ---- */
.macro NETS
	CES	%r8,  %r9			/* (0,1) */
	CES	%r10, %r11			/* (2,3) */
	CES	%r12, %r13			/* (4,5) */
	CES	%r14, %r15			/* (6,7) */
	CES	%r8,  %r10			/* (0,2) */
	CES	%r9,  %r11			/* (1,3) */
	CES	%r12, %r14			/* (4,6) */
	CES	%r13, %r15			/* (5,7) */
	CES	%r9,  %r10			/* (1,2) */
	CES	%r13, %r14			/* (5,6) */
	CES	%r8,  %r12			/* (0,4) */
	CES	%r11, %r15			/* (3,7) */
	CES	%r9,  %r13			/* (1,5) */
	CES	%r10, %r14			/* (2,6) */
	CES	%r9,  %r12			/* (1,4) */
	CES	%r11, %r14			/* (3,6) */
	CES	%r10, %r12			/* (2,4) */
	CES	%r11, %r13			/* (3,5) */
	CES	%r11, %r12			/* (3,4) */
.endm

	.p2align 4
	.globl	sort8
	.type	sort8, @function
sort8:
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	mov	%rdi, %rdx
	shr	$5, %rdx			/* rdx = n/32 = blocks of 4 groups */
	shr	$3, %rdi			/* rdi = n/8  = number of groups   */
	and	$3, %rdi			/* rdi = leftover groups (0..3)    */

	test	%rdx, %rdx
	je	.Ltail

	.p2align 4
.Lblock:
	/* ---------------- load 4 groups (32 longs, 256 bytes) ------------- */
	vmovdqu	  0(%rsi), %ymm8		/* g0[0..3] */
	vmovdqu	 32(%rsi), %ymm9		/* g0[4..7] */
	vmovdqu	 64(%rsi), %ymm10		/* g1[0..3] */
	vmovdqu	 96(%rsi), %ymm11		/* g1[4..7] */
	vmovdqu	128(%rsi), %ymm12		/* g2[0..3] */
	vmovdqu	160(%rsi), %ymm13		/* g2[4..7] */
	vmovdqu	192(%rsi), %ymm14		/* g3[0..3] */
	vmovdqu	224(%rsi), %ymm15		/* g3[4..7] */

	/* ---- transpose low halves -> v0..v3 in ymm4..ymm7 ---------------- */
	vpunpcklqdq	%ymm10, %ymm8,  %ymm0
	vpunpckhqdq	%ymm10, %ymm8,  %ymm1
	vpunpcklqdq	%ymm14, %ymm12, %ymm2
	vpunpckhqdq	%ymm14, %ymm12, %ymm3
	vperm2i128	$0x20, %ymm2, %ymm0, %ymm4	/* v0 */
	vperm2i128	$0x20, %ymm3, %ymm1, %ymm5	/* v1 */
	vperm2i128	$0x31, %ymm2, %ymm0, %ymm6	/* v2 */
	vperm2i128	$0x31, %ymm3, %ymm1, %ymm7	/* v3 */

	/* ---- transpose high halves -> v4..v7 in ymm8..ymm11 -------------- */
	vpunpcklqdq	%ymm11, %ymm9,  %ymm0
	vpunpckhqdq	%ymm11, %ymm9,  %ymm1
	vpunpcklqdq	%ymm15, %ymm13, %ymm2
	vpunpckhqdq	%ymm15, %ymm13, %ymm3
	vperm2i128	$0x20, %ymm2, %ymm0, %ymm8	/* v4 */
	vperm2i128	$0x20, %ymm3, %ymm1, %ymm9	/* v5 */
	vperm2i128	$0x31, %ymm2, %ymm0, %ymm10	/* v6 */
	vperm2i128	$0x31, %ymm3, %ymm1, %ymm11	/* v7 */

	/* ---- run the 19 comparators on all 4 groups in parallel ---------- */
	NETV

	/* ---- transpose back: v0..v3 -> group lows, and store ------------- */
	vpunpcklqdq	%ymm5, %ymm4, %ymm0
	vpunpckhqdq	%ymm5, %ymm4, %ymm1
	vpunpcklqdq	%ymm7, %ymm6, %ymm2
	vpunpckhqdq	%ymm7, %ymm6, %ymm3
	vperm2i128	$0x20, %ymm2, %ymm0, %ymm12	/* g0[0..3] */
	vperm2i128	$0x20, %ymm3, %ymm1, %ymm13	/* g1[0..3] */
	vperm2i128	$0x31, %ymm2, %ymm0, %ymm14	/* g2[0..3] */
	vperm2i128	$0x31, %ymm3, %ymm1, %ymm15	/* g3[0..3] */
	vmovdqu		%ymm12,   0(%rsi)
	vmovdqu		%ymm13,  64(%rsi)
	vmovdqu		%ymm14, 128(%rsi)
	vmovdqu		%ymm15, 192(%rsi)

	/* ---- transpose back: v4..v7 -> group highs, and store ------------ */
	vpunpcklqdq	%ymm9,  %ymm8,  %ymm0
	vpunpckhqdq	%ymm9,  %ymm8,  %ymm1
	vpunpcklqdq	%ymm11, %ymm10, %ymm2
	vpunpckhqdq	%ymm11, %ymm10, %ymm3
	vperm2i128	$0x20, %ymm2, %ymm0, %ymm12	/* g0[4..7] */
	vperm2i128	$0x20, %ymm3, %ymm1, %ymm13	/* g1[4..7] */
	vperm2i128	$0x31, %ymm2, %ymm0, %ymm14	/* g2[4..7] */
	vperm2i128	$0x31, %ymm3, %ymm1, %ymm15	/* g3[4..7] */
	vmovdqu		%ymm12,  32(%rsi)
	vmovdqu		%ymm13,  96(%rsi)
	vmovdqu		%ymm14, 160(%rsi)
	vmovdqu		%ymm15, 224(%rsi)

	add	$256, %rsi
	dec	%rdx
	jne	.Lblock

.Ltail:
	test	%rdi, %rdi
	je	.Ldone

	.p2align 4
.Lgroup:
	mov	 0(%rsi), %r8
	mov	 8(%rsi), %r9
	mov	16(%rsi), %r10
	mov	24(%rsi), %r11
	mov	32(%rsi), %r12
	mov	40(%rsi), %r13
	mov	48(%rsi), %r14
	mov	56(%rsi), %r15

	NETS

	mov	%r8,   0(%rsi)
	mov	%r9,   8(%rsi)
	mov	%r10, 16(%rsi)
	mov	%r11, 24(%rsi)
	mov	%r12, 32(%rsi)
	mov	%r13, 40(%rsi)
	mov	%r14, 48(%rsi)
	mov	%r15, 56(%rsi)

	add	$64, %rsi
	dec	%rdi
	jne	.Lgroup

.Ldone:
	vzeroupper
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	ret
	.size	sort8, .-sort8
	.section	.note.GNU-stack,"",@progbits

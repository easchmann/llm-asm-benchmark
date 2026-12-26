	.text

/* ---- 4x4 transpose of 64-bit lanes (involution): temps ymm12..ymm15 ---- */
.macro T4 i0, i1, i2, i3, o0, o1, o2, o3
	vpunpcklqdq	%ymm\i1, %ymm\i0, %ymm12	/* [i0_0 i1_0 i0_2 i1_2] */
	vpunpckhqdq	%ymm\i1, %ymm\i0, %ymm13	/* [i0_1 i1_1 i0_3 i1_3] */
	vpunpcklqdq	%ymm\i3, %ymm\i2, %ymm14	/* [i2_0 i3_0 i2_2 i3_2] */
	vpunpckhqdq	%ymm\i3, %ymm\i2, %ymm15	/* [i2_1 i3_1 i2_3 i3_3] */
	vperm2i128	$0x20, %ymm14, %ymm12, %ymm\o0
	vperm2i128	$0x20, %ymm15, %ymm13, %ymm\o1
	vperm2i128	$0x31, %ymm14, %ymm12, %ymm\o2
	vperm2i128	$0x31, %ymm15, %ymm13, %ymm\o3
.endm

/* ---- vector compare-exchange: ymm<a> = min, ymm<b> = max (temps 8,9) ---- */
.macro VCX a, b
	vpcmpgtq	%ymm\b, %ymm\a, %ymm8		/* mask = (a > b) */
	vpblendvb	%ymm8, %ymm\a, %ymm\b, %ymm9	/* tmp = mask ? a : b  = max */
	vpblendvb	%ymm8, %ymm\b, %ymm\a, %ymm\a	/* a   = mask ? b : a  = min */
	vmovdqa		%ymm9, %ymm\b
.endm

/* ---- scalar compare-exchange: x = min, y = max (temp rdx) ---- */
.macro SCX x, y
	movq	\x, %rdx
	cmpq	\y, \x
	cmovg	\y, \x
	cmovg	%rdx, \y
.endm

	.globl	sort8
	.type	sort8, @function
sort8:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13

	movq	%rdi, %rcx			/* rcx = elements remaining */
	cmpq	$32, %rcx
	jb	.Ltail

/* ============ vectorized: 4 groups (32 longs) per iteration ============ */
	.p2align 4
.Lvec:
	/* low halves of the 4 groups -> V0..V3 */
	vmovdqu	0(%rsi),   %ymm8
	vmovdqu	64(%rsi),  %ymm9
	vmovdqu	128(%rsi), %ymm10
	vmovdqu	192(%rsi), %ymm11
	T4	8,9,10,11, 0,1,2,3
	/* high halves of the 4 groups -> V4..V7 */
	vmovdqu	32(%rsi),  %ymm8
	vmovdqu	96(%rsi),  %ymm9
	vmovdqu	160(%rsi), %ymm10
	vmovdqu	224(%rsi), %ymm11
	T4	8,9,10,11, 4,5,6,7

	/* 19-comparator network, same order as the reference */
	VCX	0,1
	VCX	2,3
	VCX	4,5
	VCX	6,7
	VCX	0,2
	VCX	1,3
	VCX	4,6
	VCX	5,7
	VCX	1,2
	VCX	5,6
	VCX	0,4
	VCX	3,7
	VCX	1,5
	VCX	2,6
	VCX	1,4
	VCX	3,6
	VCX	2,4
	VCX	3,5
	VCX	3,4

	/* transpose back and store */
	T4	0,1,2,3, 8,9,10,11
	vmovdqu	%ymm8,  0(%rsi)
	vmovdqu	%ymm9,  64(%rsi)
	vmovdqu	%ymm10, 128(%rsi)
	vmovdqu	%ymm11, 192(%rsi)
	T4	4,5,6,7, 8,9,10,11
	vmovdqu	%ymm8,  32(%rsi)
	vmovdqu	%ymm9,  96(%rsi)
	vmovdqu	%ymm10, 160(%rsi)
	vmovdqu	%ymm11, 224(%rsi)

	addq	$256, %rsi
	subq	$32, %rcx
	cmpq	$32, %rcx
	jae	.Lvec

	vzeroupper

/* ===================== scalar tail: 0..3 groups ======================= */
.Ltail:
	testq	%rcx, %rcx
	jz	.Ldone
	.p2align 4
.Lsloop:
	movq	0(%rsi),  %r8
	movq	8(%rsi),  %r9
	movq	16(%rsi), %r10
	movq	24(%rsi), %r11
	movq	32(%rsi), %r12
	movq	40(%rsi), %r13
	movq	48(%rsi), %rbx
	movq	56(%rsi), %rbp

	SCX	%r8,  %r9
	SCX	%r10, %r11
	SCX	%r12, %r13
	SCX	%rbx, %rbp
	SCX	%r8,  %r10
	SCX	%r9,  %r11
	SCX	%r12, %rbx
	SCX	%r13, %rbp
	SCX	%r9,  %r10
	SCX	%r13, %rbx
	SCX	%r8,  %r12
	SCX	%r11, %rbp
	SCX	%r9,  %r13
	SCX	%r10, %rbx
	SCX	%r9,  %r12
	SCX	%r11, %rbx
	SCX	%r10, %r12
	SCX	%r11, %r13
	SCX	%r11, %r12

	movq	%r8,  0(%rsi)
	movq	%r9,  8(%rsi)
	movq	%r10, 16(%rsi)
	movq	%r11, 24(%rsi)
	movq	%r12, 32(%rsi)
	movq	%r13, 40(%rsi)
	movq	%rbx, 48(%rsi)
	movq	%rbp, 56(%rsi)

	addq	$64, %rsi
	subq	$8, %rcx
	jnz	.Lsloop

.Ldone:
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	sort8, .-sort8

	.section	.note.GNU-stack,"",@progbits

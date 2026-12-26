/* sort8.S  --  void sort8(long n, long *a)
 *
 * Sorts each consecutive block of 8 longs in ascending order, in place.
 *
 * Strategy:
 *   Main loop: process 4 groups (32 longs = 256 bytes) at a time.
 *     - load the 4 groups as 8 ymm registers (low/high half of each group)
 *     - 4x4 int64 transposes so that ymm k holds element k of the 4 groups
 *     - run Batcher's odd-even merge sorting network for 8 inputs
 *       (19 comparators, depth 6); each comparator is one vpcmpgtq +
 *       two vblendvpd, operating on 4 groups simultaneously.  Physical
 *       registers are renamed instead of moved, so no register copies.
 *     - transpose back and store
 *   Tail: the remaining (n/8) mod 4 groups are done with the same network
 *     using scalar cmov code.
 *
 * Only SSE2/AVX/AVX2 instructions are used.
 */

	.text
	.p2align 4
	.globl	sort8
	.type	sort8, @function

/* scalar branchless compare-exchange: \a = min, \b = max   (temp: %rbp) */
.macro CX a, b
	mov	\a, %rbp
	cmp	\b, \a
	cmovg	\b, \a
	cmovg	%rbp, \b
.endm

sort8:
	push	%rbx
	push	%rbp

	mov	%rdi, %rax
	shr	$5, %rax		/* number of 4-group blocks = n/32 */
	jz	.Ltail

	.p2align 5
.Lblock:
	/* ---- load 4 groups ---------------------------------------- */
	vmovdqu	  0(%rsi), %ymm0	/* group0 elements 0..3 */
	vmovdqu	 64(%rsi), %ymm1	/* group1 elements 0..3 */
	vmovdqu	128(%rsi), %ymm2	/* group2 elements 0..3 */
	vmovdqu	192(%rsi), %ymm3	/* group3 elements 0..3 */
	vmovdqu	 32(%rsi), %ymm4	/* group0 elements 4..7 */
	vmovdqu	 96(%rsi), %ymm5	/* group1 elements 4..7 */
	vmovdqu	160(%rsi), %ymm6	/* group2 elements 4..7 */
	vmovdqu	224(%rsi), %ymm7	/* group3 elements 4..7 */

	/* ---- transpose low halves: ymm0..3 = elements 0..3 of g0..g3 */
	vpunpcklqdq %ymm1, %ymm0, %ymm8
	vpunpckhqdq %ymm1, %ymm0, %ymm9
	vpunpcklqdq %ymm3, %ymm2, %ymm10
	vpunpckhqdq %ymm3, %ymm2, %ymm11
	vperm2i128 $0x20, %ymm10, %ymm8,  %ymm0
	vperm2i128 $0x20, %ymm11, %ymm9,  %ymm1
	vperm2i128 $0x31, %ymm10, %ymm8,  %ymm2
	vperm2i128 $0x31, %ymm11, %ymm9,  %ymm3

	/* ---- transpose high halves: ymm4..7 = elements 4..7 of g0..g3 */
	vpunpcklqdq %ymm5, %ymm4, %ymm8
	vpunpckhqdq %ymm5, %ymm4, %ymm9
	vpunpcklqdq %ymm7, %ymm6, %ymm10
	vpunpckhqdq %ymm7, %ymm6, %ymm11
	vperm2i128 $0x20, %ymm10, %ymm8,  %ymm4
	vperm2i128 $0x20, %ymm11, %ymm9,  %ymm5
	vperm2i128 $0x31, %ymm10, %ymm8,  %ymm6
	vperm2i128 $0x31, %ymm11, %ymm9,  %ymm7

	/* ============================================================
	 * Batcher odd-even merge sort, 8 inputs, 19 comparators.
	 * logical index -> physical reg mapping starts as identity.
	 * ymm15 is the comparison mask scratch register.
	 * ============================================================ */

	/* layer 1: (0,1)(2,3)(4,5)(6,7) */
	vpcmpgtq  %ymm1, %ymm0, %ymm15		/* (0,1): 0->ymm8 1->ymm9 */
	vblendvpd %ymm15, %ymm1, %ymm0, %ymm8
	vblendvpd %ymm15, %ymm0, %ymm1, %ymm9

	vpcmpgtq  %ymm3, %ymm2, %ymm15		/* (2,3): 2->ymm10 3->ymm11 */
	vblendvpd %ymm15, %ymm3, %ymm2, %ymm10
	vblendvpd %ymm15, %ymm2, %ymm3, %ymm11

	vpcmpgtq  %ymm5, %ymm4, %ymm15		/* (4,5): 4->ymm12 5->ymm13 */
	vblendvpd %ymm15, %ymm5, %ymm4, %ymm12
	vblendvpd %ymm15, %ymm4, %ymm5, %ymm13

	vpcmpgtq  %ymm7, %ymm6, %ymm15		/* (6,7): 6->ymm14 7->ymm0 */
	vblendvpd %ymm15, %ymm7, %ymm6, %ymm14
	vblendvpd %ymm15, %ymm6, %ymm7, %ymm0

	/* layer 2: (0,2)(1,3)(4,6)(5,7) */
	vpcmpgtq  %ymm10, %ymm8, %ymm15		/* (0,2): 0->ymm1 2->ymm2 */
	vblendvpd %ymm15, %ymm10, %ymm8, %ymm1
	vblendvpd %ymm15, %ymm8, %ymm10, %ymm2

	vpcmpgtq  %ymm11, %ymm9, %ymm15		/* (1,3): 1->ymm3 3->ymm4 */
	vblendvpd %ymm15, %ymm11, %ymm9, %ymm3
	vblendvpd %ymm15, %ymm9, %ymm11, %ymm4

	vpcmpgtq  %ymm14, %ymm12, %ymm15	/* (4,6): 4->ymm5 6->ymm6 */
	vblendvpd %ymm15, %ymm14, %ymm12, %ymm5
	vblendvpd %ymm15, %ymm12, %ymm14, %ymm6

	vpcmpgtq  %ymm0, %ymm13, %ymm15		/* (5,7): 5->ymm7 7->ymm8 */
	vblendvpd %ymm15, %ymm0, %ymm13, %ymm7
	vblendvpd %ymm15, %ymm13, %ymm0, %ymm8

	/* layer 3: (1,2)(5,6) */
	vpcmpgtq  %ymm2, %ymm3, %ymm15		/* (1,2): 1->ymm10 2->ymm9 */
	vblendvpd %ymm15, %ymm2, %ymm3, %ymm10
	vblendvpd %ymm15, %ymm3, %ymm2, %ymm9

	vpcmpgtq  %ymm6, %ymm7, %ymm15		/* (5,6): 5->ymm11 6->ymm12 */
	vblendvpd %ymm15, %ymm6, %ymm7, %ymm11
	vblendvpd %ymm15, %ymm7, %ymm6, %ymm12

	/* layer 4: (0,4)(1,5)(2,6)(3,7) */
	vpcmpgtq  %ymm5, %ymm1, %ymm15		/* (0,4): 0->ymm14 4->ymm13 */
	vblendvpd %ymm15, %ymm5, %ymm1, %ymm14
	vblendvpd %ymm15, %ymm1, %ymm5, %ymm13

	vpcmpgtq  %ymm11, %ymm10, %ymm15	/* (1,5): 1->ymm0 5->ymm3 */
	vblendvpd %ymm15, %ymm11, %ymm10, %ymm0
	vblendvpd %ymm15, %ymm10, %ymm11, %ymm3

	vpcmpgtq  %ymm12, %ymm9, %ymm15		/* (2,6): 2->ymm2 6->ymm7 */
	vblendvpd %ymm15, %ymm12, %ymm9, %ymm2
	vblendvpd %ymm15, %ymm9, %ymm12, %ymm7

	vpcmpgtq  %ymm8, %ymm4, %ymm15		/* (3,7): 3->ymm6 7->ymm1 */
	vblendvpd %ymm15, %ymm8, %ymm4, %ymm6
	vblendvpd %ymm15, %ymm4, %ymm8, %ymm1

	/* layer 5: (2,4)(3,5) */
	vpcmpgtq  %ymm13, %ymm2, %ymm15		/* (2,4): 2->ymm5 4->ymm10 */
	vblendvpd %ymm15, %ymm13, %ymm2, %ymm5
	vblendvpd %ymm15, %ymm2, %ymm13, %ymm10

	vpcmpgtq  %ymm3, %ymm6, %ymm15		/* (3,5): 3->ymm11 5->ymm9 */
	vblendvpd %ymm15, %ymm3, %ymm6, %ymm11
	vblendvpd %ymm15, %ymm6, %ymm3, %ymm9

	/* layer 6: (1,2)(3,4)(5,6) */
	vpcmpgtq  %ymm5, %ymm0, %ymm15		/* (1,2): 1->ymm12 2->ymm4 */
	vblendvpd %ymm15, %ymm5, %ymm0, %ymm12
	vblendvpd %ymm15, %ymm0, %ymm5, %ymm4

	vpcmpgtq  %ymm10, %ymm11, %ymm15	/* (3,4): 3->ymm8 4->ymm2 */
	vblendvpd %ymm15, %ymm10, %ymm11, %ymm8
	vblendvpd %ymm15, %ymm11, %ymm10, %ymm2

	vpcmpgtq  %ymm7, %ymm9, %ymm15		/* (5,6): 5->ymm13 6->ymm6 */
	vblendvpd %ymm15, %ymm7, %ymm9, %ymm13
	vblendvpd %ymm15, %ymm9, %ymm7, %ymm6

	/* now: e0=ymm14 e1=ymm12 e2=ymm4  e3=ymm8
	 *      e4=ymm2  e5=ymm13 e6=ymm6  e7=ymm1 */

	/* ---- transpose back (elements 0..3) and store low halves --- */
	vpunpcklqdq %ymm12, %ymm14, %ymm0
	vpunpckhqdq %ymm12, %ymm14, %ymm3
	vpunpcklqdq %ymm8,  %ymm4,  %ymm5
	vpunpckhqdq %ymm8,  %ymm4,  %ymm7
	vperm2i128 $0x20, %ymm5, %ymm0, %ymm9
	vperm2i128 $0x20, %ymm7, %ymm3, %ymm10
	vperm2i128 $0x31, %ymm5, %ymm0, %ymm11
	vperm2i128 $0x31, %ymm7, %ymm3, %ymm15
	vmovdqu	%ymm9,    0(%rsi)
	vmovdqu	%ymm10,  64(%rsi)
	vmovdqu	%ymm11, 128(%rsi)
	vmovdqu	%ymm15, 192(%rsi)

	/* ---- transpose back (elements 4..7) and store high halves -- */
	vpunpcklqdq %ymm13, %ymm2, %ymm0
	vpunpckhqdq %ymm13, %ymm2, %ymm3
	vpunpcklqdq %ymm1,  %ymm6, %ymm5
	vpunpckhqdq %ymm1,  %ymm6, %ymm7
	vperm2i128 $0x20, %ymm5, %ymm0, %ymm9
	vperm2i128 $0x20, %ymm7, %ymm3, %ymm10
	vperm2i128 $0x31, %ymm5, %ymm0, %ymm11
	vperm2i128 $0x31, %ymm7, %ymm3, %ymm15
	vmovdqu	%ymm9,   32(%rsi)
	vmovdqu	%ymm10,  96(%rsi)
	vmovdqu	%ymm11, 160(%rsi)
	vmovdqu	%ymm15, 224(%rsi)

	add	$256, %rsi
	dec	%rax
	jnz	.Lblock

.Ltail:
	shr	$3, %rdi		/* total number of groups */
	and	$3, %rdi		/* leftover groups (0..3) */
	jz	.Ldone

	.p2align 4
.Lone:
	mov	 0(%rsi), %rax
	mov	 8(%rsi), %rcx
	mov	16(%rsi), %rdx
	mov	24(%rsi), %r8
	mov	32(%rsi), %r9
	mov	40(%rsi), %r10
	mov	48(%rsi), %r11
	mov	56(%rsi), %rbx

	/* layer 1 */
	CX	%rax, %rcx
	CX	%rdx, %r8
	CX	%r9,  %r10
	CX	%r11, %rbx
	/* layer 2 */
	CX	%rax, %rdx
	CX	%rcx, %r8
	CX	%r9,  %r11
	CX	%r10, %rbx
	/* layer 3 */
	CX	%rcx, %rdx
	CX	%r10, %r11
	/* layer 4 */
	CX	%rax, %r9
	CX	%rcx, %r10
	CX	%rdx, %r11
	CX	%r8,  %rbx
	/* layer 5 */
	CX	%rdx, %r9
	CX	%r8,  %r10
	/* layer 6 */
	CX	%rcx, %rdx
	CX	%r8,  %r9
	CX	%r10, %r11

	mov	%rax,  0(%rsi)
	mov	%rcx,  8(%rsi)
	mov	%rdx, 16(%rsi)
	mov	%r8,  24(%rsi)
	mov	%r9,  32(%rsi)
	mov	%r10, 40(%rsi)
	mov	%r11, 48(%rsi)
	mov	%rbx, 56(%rsi)

	add	$64, %rsi
	dec	%rdi
	jnz	.Lone

.Ldone:
	vzeroupper
	pop	%rbp
	pop	%rbx
	ret

	.size	sort8, .-sort8
	.section	.note.GNU-stack,"",@progbits

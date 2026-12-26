/* call-id: 082349
 *
 * void sort8(long n, long *a)
 *   rdi = n (positive multiple of 8), rsi = a
 *
 * Sorts every block of 8 consecutive longs ascending.
 *
 * Strategy:
 *   - Main loop: handle 4 groups (32 longs) at a time.  The 4x8 block is
 *     transposed with AVX2 so that ymm register i holds element i of each
 *     of the 4 groups.  A 19-comparator (depth 7) sorting network for 8
 *     inputs is then applied with vector min/max (vpcmpgtq + vblendvpd),
 *     sorting 4 groups simultaneously.  The result is transposed back.
 *   - Tail loop: 0..3 remaining groups are sorted with the same network
 *     using scalar cmov-based compare-exchanges.
 */

	.text
	.globl	sort8
	.type	sort8, @function

/* vector compare-exchange:
 *   \s receives min(\x,\y)   (new home of logical element formerly in \x)
 *   \y receives max(\x,\y)
 *   \x becomes dead, %ymm15 is scratch
 */
.macro	VCMP x, y, s
	vpcmpgtq	\y, \x, %ymm15		/* mask = (x > y) */
	vblendvpd	%ymm15, \y, \x, \s	/* s = mask ? y : x = min */
	vblendvpd	%ymm15, \x, \y, \y	/* y = mask ? x : y = max */
.endm

/* scalar compare-exchange: x = min(x,y), y = max(x,y), clobbers %rax */
.macro	SCMP x, y
	mov	\x, %rax
	cmp	\y, \x
	cmovg	\y, \x
	cmovg	%rax, \y
.endm

sort8:
	push	%r12
	push	%r13
	push	%r14

	shr	$3, %rdi		/* rdi = number of groups */
	mov	%rdi, %rdx
	shr	$2, %rdi		/* rdi = iterations of 4 groups */
	and	$3, %rdx		/* rdx = leftover groups (0..3)  */
	test	%rdi, %rdi
	jz	.Ltail

	.p2align 4
.Lvecloop:
/* ---- load + transpose low halves (elements 0..3 of groups 0..3) ---- */
	vmovdqu	  0(%rsi), %ymm0
	vmovdqu	 64(%rsi), %ymm1
	vmovdqu	128(%rsi), %ymm2
	vmovdqu	192(%rsi), %ymm3
	vpunpcklqdq	%ymm1, %ymm0, %ymm9
	vpunpckhqdq	%ymm1, %ymm0, %ymm10
	vpunpcklqdq	%ymm3, %ymm2, %ymm11
	vpunpckhqdq	%ymm3, %ymm2, %ymm12
	vperm2i128	$0x20, %ymm11, %ymm9,  %ymm0	/* V0 */
	vperm2i128	$0x20, %ymm12, %ymm10, %ymm1	/* V1 */
	vperm2i128	$0x31, %ymm11, %ymm9,  %ymm2	/* V2 */
	vperm2i128	$0x31, %ymm12, %ymm10, %ymm3	/* V3 */

/* ---- load + transpose high halves (elements 4..7 of groups 0..3) ---- */
	vmovdqu	 32(%rsi), %ymm4
	vmovdqu	 96(%rsi), %ymm5
	vmovdqu	160(%rsi), %ymm6
	vmovdqu	224(%rsi), %ymm7
	vpunpcklqdq	%ymm5, %ymm4, %ymm9
	vpunpckhqdq	%ymm5, %ymm4, %ymm10
	vpunpcklqdq	%ymm7, %ymm6, %ymm11
	vpunpckhqdq	%ymm7, %ymm6, %ymm12
	vperm2i128	$0x20, %ymm11, %ymm9,  %ymm4	/* V4 */
	vperm2i128	$0x20, %ymm12, %ymm10, %ymm5	/* V5 */
	vperm2i128	$0x31, %ymm11, %ymm9,  %ymm6	/* V6 */
	vperm2i128	$0x31, %ymm12, %ymm10, %ymm7	/* V7 */

/* ---- 19-comparator sorting network, 4 groups at a time ----
 * positions: p0..p7 ; register homes are rotated as values move
 * start: p = [y0,y1,y2,y3,y4,y5,y6,y7], spare = y8
 */
	/* layer 1: (0,1)(2,3)(4,5)(6,7) */
	VCMP	%ymm0, %ymm1, %ymm8
	VCMP	%ymm2, %ymm3, %ymm0
	VCMP	%ymm4, %ymm5, %ymm2
	VCMP	%ymm6, %ymm7, %ymm4
	/* p = [y8,y1,y0,y3,y2,y5,y4,y7], spare = y6 */

	/* layer 2: (0,2)(1,3)(4,6)(5,7) */
	VCMP	%ymm8, %ymm0, %ymm6
	VCMP	%ymm1, %ymm3, %ymm8
	VCMP	%ymm2, %ymm4, %ymm1
	VCMP	%ymm5, %ymm7, %ymm2
	/* p = [y6,y8,y0,y3,y1,y2,y4,y7], spare = y5 */

	/* layer 3: (1,2)(5,6)(0,4)(3,7) */
	VCMP	%ymm8, %ymm0, %ymm5
	VCMP	%ymm2, %ymm4, %ymm8
	VCMP	%ymm6, %ymm1, %ymm2
	VCMP	%ymm3, %ymm7, %ymm6
	/* p = [y2,y5,y0,y6,y1,y8,y4,y7], spare = y3 */

	/* layer 4: (1,5)(2,6) */
	VCMP	%ymm5, %ymm8, %ymm3
	VCMP	%ymm0, %ymm4, %ymm5
	/* p = [y2,y3,y5,y6,y1,y8,y4,y7], spare = y0 */

	/* layer 5: (1,4)(3,6) */
	VCMP	%ymm3, %ymm1, %ymm0
	VCMP	%ymm6, %ymm4, %ymm3
	/* p = [y2,y0,y5,y3,y1,y8,y4,y7], spare = y6 */

	/* layer 6: (2,4)(3,5) */
	VCMP	%ymm5, %ymm1, %ymm6
	VCMP	%ymm3, %ymm8, %ymm5
	/* p = [y2,y0,y6,y5,y1,y8,y4,y7], spare = y3 */

	/* layer 7: (3,4) */
	VCMP	%ymm5, %ymm1, %ymm3
	/* final: p = [y2,y0,y6,y3,y1,y8,y4,y7] */

/* ---- transpose back and store low halves ---- */
	vpunpcklqdq	%ymm0, %ymm2, %ymm9
	vpunpckhqdq	%ymm0, %ymm2, %ymm10
	vpunpcklqdq	%ymm3, %ymm6, %ymm11
	vpunpckhqdq	%ymm3, %ymm6, %ymm12
	vperm2i128	$0x20, %ymm11, %ymm9,  %ymm13
	vmovdqu		%ymm13,   0(%rsi)
	vperm2i128	$0x20, %ymm12, %ymm10, %ymm14
	vmovdqu		%ymm14,  64(%rsi)
	vperm2i128	$0x31, %ymm11, %ymm9,  %ymm13
	vmovdqu		%ymm13, 128(%rsi)
	vperm2i128	$0x31, %ymm12, %ymm10, %ymm14
	vmovdqu		%ymm14, 192(%rsi)

/* ---- transpose back and store high halves ---- */
	vpunpcklqdq	%ymm8, %ymm1, %ymm9
	vpunpckhqdq	%ymm8, %ymm1, %ymm10
	vpunpcklqdq	%ymm7, %ymm4, %ymm11
	vpunpckhqdq	%ymm7, %ymm4, %ymm12
	vperm2i128	$0x20, %ymm11, %ymm9,  %ymm13
	vmovdqu		%ymm13,  32(%rsi)
	vperm2i128	$0x20, %ymm12, %ymm10, %ymm14
	vmovdqu		%ymm14,  96(%rsi)
	vperm2i128	$0x31, %ymm11, %ymm9,  %ymm13
	vmovdqu		%ymm13, 160(%rsi)
	vperm2i128	$0x31, %ymm12, %ymm10, %ymm14
	vmovdqu		%ymm14, 224(%rsi)

	add	$256, %rsi
	dec	%rdi
	jnz	.Lvecloop

.Ltail:
	test	%rdx, %rdx
	jz	.Ldone

	.p2align 4
.Ltailloop:
	mov	 0(%rsi), %rcx
	mov	 8(%rsi), %r8
	mov	16(%rsi), %r9
	mov	24(%rsi), %r10
	mov	32(%rsi), %r11
	mov	40(%rsi), %r12
	mov	48(%rsi), %r13
	mov	56(%rsi), %r14

	/* layer 1 */
	SCMP	%rcx, %r8
	SCMP	%r9,  %r10
	SCMP	%r11, %r12
	SCMP	%r13, %r14
	/* layer 2 */
	SCMP	%rcx, %r9
	SCMP	%r8,  %r10
	SCMP	%r11, %r13
	SCMP	%r12, %r14
	/* layer 3 */
	SCMP	%r8,  %r9
	SCMP	%r12, %r13
	SCMP	%rcx, %r11
	SCMP	%r10, %r14
	/* layer 4 */
	SCMP	%r8,  %r12
	SCMP	%r9,  %r13
	/* layer 5 */
	SCMP	%r8,  %r11
	SCMP	%r10, %r13
	/* layer 6 */
	SCMP	%r9,  %r11
	SCMP	%r10, %r12
	/* layer 7 */
	SCMP	%r10, %r11

	mov	%rcx,  0(%rsi)
	mov	%r8,   8(%rsi)
	mov	%r9,  16(%rsi)
	mov	%r10, 24(%rsi)
	mov	%r11, 32(%rsi)
	mov	%r12, 40(%rsi)
	mov	%r13, 48(%rsi)
	mov	%r14, 56(%rsi)

	add	$64, %rsi
	dec	%rdx
	jnz	.Ltailloop

.Ldone:
	vzeroupper
	pop	%r14
	pop	%r13
	pop	%r12
	ret

	.size	sort8, .-sort8
	.section	.note.GNU-stack,"",@progbits

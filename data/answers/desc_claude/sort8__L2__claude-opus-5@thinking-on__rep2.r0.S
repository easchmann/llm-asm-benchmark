/* sort8.S -- sort each consecutive group of 8 int64 values in place.
 *
 *   void sort8(long n, long *a);   n = positive multiple of 8
 *
 * Strategy:
 *   - Main loop handles 4 groups (32 longs) per iteration.  The 4 groups are
 *     transposed into 8 AVX2 registers so that register j holds element j of
 *     each of the 4 groups.  A 19-comparator optimal sorting network for 8
 *     inputs is then applied lane-wise with vpcmpgtq + vpblendvb (no cross
 *     lane traffic), and the result is transposed back and stored.
 *   - A scalar cmov-based version of the same network handles the 0..3
 *     leftover groups.
 *
 * Network (Batcher odd-even mergesort, 19 comparators, depth 6):
 *   (0,1)(2,3)(4,5)(6,7) / (0,2)(1,3)(4,6)(5,7) / (1,2)(5,6)
 *   (0,4)(1,5)(2,6)(3,7) / (2,4)(3,5) / (1,2)(3,4)(5,6)
 */

	.text

/* ---- vector compare-exchange: a = min(a,b), b = max(a,b) (signed 64-bit) */
.macro VCX a, b
	vpcmpgtq	\b, \a, %ymm8		/* ymm8 = (a > b) ? -1 : 0   */
	vpblendvb	%ymm8, \a, \b, %ymm9	/* ymm9 = max(a,b)          */
	vpblendvb	%ymm8, \b, \a, \a	/* a    = min(a,b)          */
	vmovdqa		%ymm9, \b
.endm

/* ---- 4x4 transpose of 64-bit lanes (involution): out_j[k] = in_k[j] */
.macro TR4 i0, i1, i2, i3
	vpunpcklqdq	\i1, \i0, %ymm8
	vpunpckhqdq	\i1, \i0, %ymm9
	vpunpcklqdq	\i3, \i2, %ymm10
	vpunpckhqdq	\i3, \i2, %ymm11
	vperm2i128	$0x20, %ymm10, %ymm8,  \i0
	vperm2i128	$0x20, %ymm11, %ymm9,  \i1
	vperm2i128	$0x31, %ymm10, %ymm8,  \i2
	vperm2i128	$0x31, %ymm11, %ymm9,  \i3
.endm

/* ---- scalar compare-exchange: x = min(x,y), y = max(x,y); temp = %rbp */
.macro SCX x, y
	cmp		\y, \x
	mov		\x, %rbp
	cmovg		\y, \x
	cmovg		%rbp, \y
.endm

	.globl	sort8
	.type	sort8, @function
	.align	16
sort8:
	push	%rbx
	push	%rbp

	mov	%rdi, %rax		/* n                                */
	mov	%rax, %r11
	shr	$5, %r11		/* r11 = n/32 : 4-group blocks      */
	and	$31, %rax
	shr	$3, %rax
	mov	%rax, %rdi		/* rdi = leftover groups (0..3)     */

	test	%r11, %r11
	je	.Ltail

	.align	16
.Lvecloop:
	/* load 4 groups: low halves -> ymm0..3, high halves -> ymm4..7 */
	vmovdqu	  0(%rsi), %ymm0
	vmovdqu	 64(%rsi), %ymm1
	vmovdqu	128(%rsi), %ymm2
	vmovdqu	192(%rsi), %ymm3
	vmovdqu	 32(%rsi), %ymm4
	vmovdqu	 96(%rsi), %ymm5
	vmovdqu	160(%rsi), %ymm6
	vmovdqu	224(%rsi), %ymm7

	TR4	%ymm0, %ymm1, %ymm2, %ymm3
	TR4	%ymm4, %ymm5, %ymm6, %ymm7
	/* now ymm_j = element j of each of the 4 groups */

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
	VCX	%ymm1, %ymm5
	VCX	%ymm2, %ymm6
	VCX	%ymm3, %ymm7

	VCX	%ymm2, %ymm4
	VCX	%ymm3, %ymm5

	VCX	%ymm1, %ymm2
	VCX	%ymm3, %ymm4
	VCX	%ymm5, %ymm6

	TR4	%ymm0, %ymm1, %ymm2, %ymm3
	TR4	%ymm4, %ymm5, %ymm6, %ymm7

	vmovdqu	%ymm0,   0(%rsi)
	vmovdqu	%ymm1,  64(%rsi)
	vmovdqu	%ymm2, 128(%rsi)
	vmovdqu	%ymm3, 192(%rsi)
	vmovdqu	%ymm4,  32(%rsi)
	vmovdqu	%ymm5,  96(%rsi)
	vmovdqu	%ymm6, 160(%rsi)
	vmovdqu	%ymm7, 224(%rsi)

	add	$256, %rsi
	dec	%r11
	jne	.Lvecloop

.Ltail:
	vzeroupper
	test	%rdi, %rdi
	je	.Ldone

	.align	16
.Ltailloop:
	mov	 0(%rsi), %rax
	mov	 8(%rsi), %rcx
	mov	16(%rsi), %rdx
	mov	24(%rsi), %r8
	mov	32(%rsi), %r9
	mov	40(%rsi), %r10
	mov	48(%rsi), %r11
	mov	56(%rsi), %rbx

	SCX	%rax, %rcx
	SCX	%rdx, %r8
	SCX	%r9,  %r10
	SCX	%r11, %rbx

	SCX	%rax, %rdx
	SCX	%rcx, %r8
	SCX	%r9,  %r11
	SCX	%r10, %rbx

	SCX	%rcx, %rdx
	SCX	%r10, %r11

	SCX	%rax, %r9
	SCX	%rcx, %r10
	SCX	%rdx, %r11
	SCX	%r8,  %rbx

	SCX	%rdx, %r9
	SCX	%r8,  %r10

	SCX	%rcx, %rdx
	SCX	%r8,  %r9
	SCX	%r10, %r11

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
	jne	.Ltailloop

.Ldone:
	pop	%rbp
	pop	%rbx
	ret
	.size	sort8, .-sort8

	.section	.note.GNU-stack,"",@progbits

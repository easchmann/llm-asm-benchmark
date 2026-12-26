	.section	.rodata
	.p2align	4
.LC_abs_mask:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
.LC_half:
	.quad	0x3fe0000000000000	/* 0.5 */
.LC_neg_tenth:
	.quad	0xbfb999999999999a	/* -0.1 */

	.text
	.globl	spark_shockdetect
	.type	spark_shockdetect, @function
spark_shockdetect:
	/*
	 * rdi = n, rsi = q, rdx = shock, xmm0 = tiny
	 * r8 points to cell i-1; its center and right neighbors are
	 * 56 and 112 bytes farther along, respectively.
	 */
	movq	%rsi, %r8

.Lloop:
	movq	$0, (%rdx)

	/* Load the three pressures and find their minimum. */
	movsd	32(%r8), %xmm1		/* p(i-1) */
	movsd	88(%r8), %xmm2		/* p(i) */
	movsd	144(%r8), %xmm3		/* p(i+1) */

	movapd	%xmm1, %xmm4
	minsd	%xmm2, %xmm4
	minsd	%xmm3, %xmm4		/* minimum pressure */

	/*
	 * Test abs(p(i+1)-p(i-1)) >= minimum pressure, which is
	 * equivalent to the specified comparison after multiplication
	 * of both sides by 0.5.
	 */
	movapd	%xmm3, %xmm5
	subsd	%xmm1, %xmm5
	andpd	.LC_abs_mask(%rip), %xmm5
	comisd	%xmm4, %xmm5
	jb	.Lnext

	/*
	 * Form gamma*p/max(density,tiny) for each cell.  Since square
	 * root is monotonic, the minimum sound speed is the square root
	 * of the minimum of these three values.
	 */
	movsd	0(%r8), %xmm6
	maxsd	%xmm0, %xmm6
	movsd	40(%r8), %xmm7
	mulsd	%xmm1, %xmm7
	divsd	%xmm6, %xmm7

	movsd	56(%r8), %xmm6
	maxsd	%xmm0, %xmm6
	movsd	96(%r8), %xmm8
	mulsd	%xmm2, %xmm8
	divsd	%xmm6, %xmm8

	movsd	112(%r8), %xmm6
	maxsd	%xmm0, %xmm6
	movsd	152(%r8), %xmm9
	mulsd	%xmm3, %xmm9
	divsd	%xmm6, %xmm9

	minsd	%xmm8, %xmm7
	minsd	%xmm9, %xmm7
	sqrtsd	%xmm7, %xmm7		/* minimum sound speed */

	/* Test 0.5*(u(i+1)-u(i-1)) <= -0.1*minimum_sound_speed. */
	movsd	120(%r8), %xmm5
	subsd	8(%r8), %xmm5
	mulsd	.LC_half(%rip), %xmm5

	movapd	%xmm7, %xmm6
	mulsd	.LC_neg_tenth(%rip), %xmm6

	comisd	%xmm5, %xmm6
	jb	.Lnext
	movq	$1, (%rdx)

.Lnext:
	addq	$56, %r8
	addq	$8, %rdx
	decq	%rdi
	jne	.Lloop
	ret
	.size	spark_shockdetect, .-spark_shockdetect

	.section	.note.GNU-stack,"",@progbits

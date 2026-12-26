	.section .rodata
	.p2align 4
.Lfft_negate_low:
	.quad	0x8000000000000000
	.quad	0x0000000000000000

	.text
	.globl	fft
	.type	fft, @function
	.p2align 4
fft:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/*
	 * r12 = n
	 * r13 = tw
	 * r14 = y
	 * rdx = x (until the input has been copied)
	 */
	movq	%rdi, %r12
	movq	%rsi, %r13
	movq	%rcx, %r14

	/*
	 * Copy x to y in bit-reversed order.
	 * r8  = linear output index i
	 * r9  = bit-reversed input index j
	 * rax = output byte offset
	 */
	xorl	%r8d, %r8d
	xorl	%r9d, %r9d
	xorl	%eax, %eax

.Lcopy_bit_reversed:
	movq	%r9, %r11
	shlq	$4, %r11
	movupd	(%rdx,%r11), %xmm0
	movupd	%xmm0, (%r14,%rax)

	incq	%r8
	cmpq	%r12, %r8
	je	.Lcopy_done

	addq	$16, %rax

	/* Increment the bit-reversed index j. */
	movq	%r12, %r10
	shrq	%r10
.Lreverse_carry:
	testq	%r10, %r9
	jz	.Lreverse_flip
	xorq	%r10, %r9
	shrq	%r10
	jmp	.Lreverse_carry
.Lreverse_flip:
	xorq	%r10, %r9
	jmp	.Lcopy_bit_reversed

.Lcopy_done:
	cmpq	$1, %r12
	je	.Ldone

	/* rsi = one-past-the-end pointer for y. */
	movq	%r12, %rsi
	shlq	$4, %rsi
	addq	%r14, %rsi

	/*
	 * Iterative radix-2 decimation-in-time butterflies.
	 *
	 * r15 = current transform length
	 * rbx = twiddle stride, n / length
	 * rbp = half the current transform length
	 */
	movq	$2, %r15
	movq	%r12, %rbx
	shrq	%rbx

.Lstage:
	movq	%r15, %rbp
	shrq	%rbp
	movq	%r14, %rdx		/* rdx = current block base */

.Lblock:
	movq	%rdx, %r9		/* left element pointer */
	movq	%rdx, %r10
	movq	%rbp, %r8
	shlq	$4, %r8
	addq	%r8, %r10		/* right element pointer */

	movq	%r13, %r11		/* twiddle pointer */
	movq	%rbx, %r8
	shlq	$4, %r8		/* twiddle byte stride */
	movq	%rbp, %rax		/* butterflies remaining in block */

.Lbutterfly:
	/*
	 * xmm0 = [ar, ai]
	 * xmm1 = [br, bi]
	 * xmm2 = [wr, wi]
	 */
	movupd	(%r9), %xmm0
	movupd	(%r10), %xmm1
	movupd	(%r11), %xmm2

	/* xmm3 = [br*wr, br*wi]. */
	movapd	%xmm1, %xmm3
	unpcklpd %xmm3, %xmm3
	mulpd	%xmm2, %xmm3

	/* xmm4 = [bi*wi, bi*wr]. */
	movapd	%xmm1, %xmm4
	unpckhpd %xmm4, %xmm4
	movapd	%xmm2, %xmm5
	shufpd	$1, %xmm5, %xmm5	/* [wi, wr] */
	mulpd	%xmm5, %xmm4

	/* xmm3 = b*w = [br*wr-bi*wi, br*wi+bi*wr]. */
	xorpd	.Lfft_negate_low(%rip), %xmm4
	addpd	%xmm4, %xmm3

	/* Write a+b*w and a-b*w. */
	movapd	%xmm0, %xmm1
	addpd	%xmm3, %xmm0
	subpd	%xmm3, %xmm1
	movupd	%xmm0, (%r9)
	movupd	%xmm1, (%r10)

	addq	$16, %r9
	addq	$16, %r10
	addq	%r8, %r11
	decq	%rax
	jnz	.Lbutterfly

	/* Advance to the next block in this stage. */
	movq	%r15, %r8
	shlq	$4, %r8
	addq	%r8, %rdx
	cmpq	%rsi, %rdx
	jne	.Lblock

	/* The stage whose length is n is the final stage. */
	cmpq	%r15, %r12
	je	.Ldone
	shlq	%r15
	shrq	%rbx
	jmp	.Lstage

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	fft, .-fft
	.section .note.GNU-stack,"",@progbits

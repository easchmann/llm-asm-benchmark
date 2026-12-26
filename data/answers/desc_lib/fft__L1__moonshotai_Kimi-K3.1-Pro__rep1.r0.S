	.text
	.globl	fft
	.type	fft, @function

/*
 * Radix-2 decimation-in-time FFT.
 *
 * The input is first copied to y in bit-reversed order.  Each subsequent
 * pass performs in-place complex butterflies in y.  At a pass with
 * butterfly length len, the twiddle factors are
 *
 *     tw[j * (n / len)],       0 <= j < len/2.
 *
 * Register usage after the prologue:
 *   r12 = n, r13 = tw, r14 = y
 *   r15 = len, rbp = n / len, rbx = len / 2
 */
fft:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		/* n */
	movq	%rsi, %r13		/* tw */
	movq	%rcx, %r14		/* y */

	cmpq	$1, %r12
	jne	.Lcopy_setup

	/* n == 1: w(0) = 1, so the transform is just a copy. */
	movupd	(%rdx), %xmm0
	movupd	%xmm0, (%rcx)
	jmp	.Ldone

.Lcopy_setup:
	/*
	 * Copy x[bit_reverse(j)] to y[j].  r8 is the bit-reversed
	 * counter, while rax counts the sequential output elements.
	 */
	xorl	%eax, %eax		/* j = 0 */
	xorl	%r8d, %r8d		/* reversed index = 0 */

.Lcopy_loop:
	movq	%r8, %r9
	shlq	$4, %r9			/* complex index -> byte offset */
	movupd	(%rdx,%r9), %xmm0
	movupd	%xmm0, (%rcx)

	addq	$16, %rcx
	incq	%rax
	cmpq	%r12, %rax
	jae	.Lfft_setup

	/* Increment the bit-reversed counter. */
	movq	%r12, %r9
	shrq	$1, %r9			/* initial mask = n / 2 */

.Lreverse_carry:
	testq	%r9, %r8
	jz	.Lreverse_flip
	xorq	%r9, %r8		/* clear a trailing reversed 1 bit */
	shrq	%r9
	jmp	.Lreverse_carry

.Lreverse_flip:
	xorq	%r9, %r8		/* set the first reversed 0 bit */
	jmp	.Lcopy_loop

.Lfft_setup:
	movq	$2, %r15		/* len = 2 */
	movq	%r12, %rbp
	shrq	$1, %rbp		/* stride = n / len = n / 2 */

	movq	%r12, %r9
	shlq	$4, %r9
	addq	%r14, %r9		/* r9 = one past the last y complex */

.Lstage:
	movq	%r15, %rbx
	shrq	$1, %rbx		/* half = len / 2 */

	movq	%rbp, %r11
	shlq	$4, %r11		/* twiddle pointer increment in bytes */

	movq	%rbx, %r10
	shlq	$4, %r10		/* half * sizeof(complex) */

	movq	%r14, %rdi		/* base of current block */

.Lblock:
	movq	%rdi, %r8		/* r8 -> a */
	leaq	(%rdi,%r10), %rdx	/* rdx -> b */
	movq	%r13, %rsi		/* rsi -> current twiddle */
	xorl	%ecx, %ecx		/* j = 0 */

.Lbutterfly:
	/*
	 * Compute t = b * w, where all values are complex:
	 *
	 *   t.real = b.real*w.real - b.imag*w.imag
	 *   t.imag = b.real*w.imag + b.imag*w.real
	 */
	movsd	0(%rdx), %xmm0		/* b.real */
	movsd	8(%rdx), %xmm1		/* b.imag */
	movsd	0(%rsi), %xmm2		/* w.real */
	movsd	8(%rsi), %xmm3		/* w.imag */

	movapd	%xmm0, %xmm4
	mulsd	%xmm2, %xmm4
	movapd	%xmm1, %xmm5
	mulsd	%xmm3, %xmm5
	subsd	%xmm5, %xmm4		/* xmm4 = t.real */

	movapd	%xmm0, %xmm5
	mulsd	%xmm3, %xmm5
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm5		/* xmm5 = t.imag */

	/* a <- a + t, b <- a - t (using the original a). */
	movsd	0(%r8), %xmm0		/* a.real */
	movsd	8(%r8), %xmm1		/* a.imag */

	movapd	%xmm0, %xmm2
	addsd	%xmm4, %xmm2
	movsd	%xmm2, 0(%r8)

	movapd	%xmm1, %xmm3
	addsd	%xmm5, %xmm3
	movsd	%xmm3, 8(%r8)

	subsd	%xmm4, %xmm0
	movsd	%xmm0, 0(%rdx)
	subsd	%xmm5, %xmm1
	movsd	%xmm1, 8(%rdx)

	addq	$16, %r8
	addq	$16, %rdx
	addq	%r11, %rsi

	incq	%rcx
	cmpq	%rbx, %rcx
	jb	.Lbutterfly

	/* Advance to the next block of len complex values. */
	movq	%r15, %rax
	shlq	$4, %rax
	addq	%rax, %rdi
	cmpq	%r9, %rdi
	jb	.Lblock

	/* Next power-of-two pass. */
	addq	%r15, %r15
	shrq	$1, %rbp
	cmpq	%r12, %r15
	jbe	.Lstage

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	fft, .-fft
	.section	.note.GNU-stack,"",@progbits

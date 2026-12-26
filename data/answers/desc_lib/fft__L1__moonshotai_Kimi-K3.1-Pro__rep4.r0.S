	.text
	.globl	fft
	.type	fft, @function
fft:
	pushq	%rbp

	movq	%rdi, %r8		/* r8  = n */
	movq	%rsi, %r9		/* r9  = tw */
	movq	%rdx, %r10		/* r10 = x */
	movq	%rcx, %r11		/* r11 = y */

	cmpq	$1, %r8
	jne	.Lgeneral_case

	movupd	(%r10), %xmm0
	movupd	%xmm0, (%r11)
	jmp	.Lreturn

.Lgeneral_case:
	/*
	 * Bit-reversal permutation:
	 *     y[i] = x[bit_reverse(i)]
	 * rdx is the bit-reversed index, updated incrementally.
	 */
	xorl	%eax, %eax		/* i */
	xorl	%edx, %edx		/* bit-reversed source index */

.Lcopy_loop:
	movq	%rdx, %rsi
	shlq	$4, %rsi		/* 16 bytes per complex number */
	movupd	(%r10,%rsi), %xmm0

	movq	%rax, %rdi
	shlq	$4, %rdi
	movupd	%xmm0, (%r11,%rdi)

	incq	%rax
	cmpq	%r8, %rax
	je	.Lcopy_done

	movq	%r8, %rsi
	shrq	$1, %rsi		/* bit = n / 2 */

.Lreverse_update:
	testq	%rsi, %rdx
	jz	.Lreverse_flip
	xorq	%rsi, %rdx
	shrq	$1, %rsi
	jmp	.Lreverse_update

.Lreverse_flip:
	xorq	%rsi, %rdx
	jmp	.Lcopy_loop

.Lcopy_done:
	/*
	 * Iterative radix-2 decimation-in-time FFT.
	 *
	 * rdi = current transform length
	 * rsi = half the current transform length
	 * rdx = twiddle-table stride
	 * rax = first element of the current block
	 * rcx = index within the half-block
	 */
	movq	$2, %rdi
	movq	%r8, %rdx
	shrq	$1, %rdx

.Lstage_loop:
	cmpq	%r8, %rdi
	ja	.Lreturn

	movq	%rdi, %rsi
	shrq	$1, %rsi
	xorl	%eax, %eax

.Lblock_loop:
	xorl	%ecx, %ecx

.Lbutterfly_loop:
	/* Load the twiddle factor tw[rcx * rdx]. */
	movq	%rcx, %r10
	imulq	%rdx, %r10
	shlq	$4, %r10
	addq	%r9, %r10
	movsd	(%r10), %xmm2		/* twiddle real */
	movsd	8(%r10), %xmm3		/* twiddle imaginary */

	/* r10 = address of a, rbp = address of b. */
	leaq	(%rax,%rcx), %r10
	shlq	$4, %r10
	addq	%r11, %r10

	movq	%rsi, %rbp
	shlq	$4, %rbp
	addq	%r10, %rbp

	/*
	 * Complex product b * twiddle:
	 *   xmm0 = real part
	 *   xmm4 = imaginary part
	 */
	movsd	(%rbp), %xmm0		/* b real */
	movsd	8(%rbp), %xmm1		/* b imaginary */

	movapd	%xmm0, %xmm4
	mulsd	%xmm2, %xmm0		/* br * tr */
	mulsd	%xmm3, %xmm4		/* br * ti */

	movapd	%xmm1, %xmm5
	mulsd	%xmm3, %xmm1		/* bi * ti */
	mulsd	%xmm2, %xmm5		/* bi * tr */

	subsd	%xmm1, %xmm0		/* br*tr - bi*ti */
	addsd	%xmm5, %xmm4		/* br*ti + bi*tr */

	/* a <- a + product, b <- a - product. */
	movsd	(%r10), %xmm6
	movsd	8(%r10), %xmm7

	movapd	%xmm6, %xmm1
	movapd	%xmm7, %xmm2

	addsd	%xmm0, %xmm6
	subsd	%xmm0, %xmm1
	addsd	%xmm4, %xmm7
	subsd	%xmm4, %xmm2

	movsd	%xmm6, (%r10)
	movsd	%xmm7, 8(%r10)
	movsd	%xmm1, (%rbp)
	movsd	%xmm2, 8(%rbp)

	incq	%rcx
	cmpq	%rsi, %rcx
	jb	.Lbutterfly_loop

	addq	%rdi, %rax
	cmpq	%r8, %rax
	jb	.Lblock_loop

	shlq	$1, %rdi
	shrq	$1, %rdx
	jmp	.Lstage_loop

.Lreturn:
	popq	%rbp
	ret
	.size	fft, .-fft

	.section	.note.GNU-stack,"",@progbits

	.text
	.globl	fft
	.type	fft, @function

/*
 * void fft(long n, const double *tw, const double *x, double *y)
 *
 * A bit-reversing copy into y is followed by an iterative, in-place
 * radix-2 decimation-in-time transform.  At a stage of length len,
 * twiddle factor m is tw[m * (n / len)].
 */
fft:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		/* n */
	movq	%rsi, %r13		/* tw */
	movq	%rdx, %r14		/* x */
	movq	%rcx, %r15		/* y */

	cmpq	$1, %r12
	jne	.Lfft_general

	/* The n == 1 transform is just a copy. */
	movupd	(%r14), %xmm0
	movupd	%xmm0, (%r15)
	jmp	.Lfft_return

.Lfft_general:
	/* Mask used to negate only the low double of an SSE2 vector. */
	movdqa	.Lfft_negate_low(%rip), %xmm7

	/*
	 * Bit-reversing copy:
	 *     y[reverse(i)] = x[i]
	 * rbx = i, rbp = reverse(i).
	 */
	xorl	%ebx, %ebx
	xorl	%ebp, %ebp

.Lfft_copy_loop:
	movq	%rbx, %rax
	shlq	$4, %rax		/* 16 bytes per complex number */
	movupd	(%r14,%rax), %xmm0

	movq	%rbp, %rax
	shlq	$4, %rax
	movupd	%xmm0, (%r15,%rax)

	incq	%rbx
	cmpq	%r12, %rbx
	jae	.Lfft_copy_done

	/* Increment the bit-reversed index. */
	movq	%r12, %rcx
	shrq	$1, %rcx

.Lfft_reverse_update:
	testq	%rcx, %rbp
	jz	.Lfft_reverse_flip
	xorq	%rcx, %rbp
	shrq	$1, %rcx
	jmp	.Lfft_reverse_update

.Lfft_reverse_flip:
	xorq	%rcx, %rbp
	jmp	.Lfft_copy_loop

.Lfft_copy_done:
	movq	$2, %r8		/* len */
	movq	%r12, %r10
	shrq	$1, %r10		/* twiddle index step = n / len */

	movq	%r12, %rcx
	shlq	$4, %rcx		/* total size of y in bytes */

.Lfft_stage:
	movq	%r8, %r9
	shrq	$1, %r9		/* half = len / 2 */

	movq	%r10, %r11
	shlq	$4, %r11		/* twiddle pointer stride in bytes */

	xorl	%ebx, %ebx		/* block offset in y, in bytes */

.Lfft_block:
	leaq	(%r15,%rbx), %rdi	/* pointer to first half */

	movq	%r9, %rax
	shlq	$4, %rax
	leaq	(%rdi,%rax), %rdx	/* pointer to second half */

	movq	%r13, %rsi		/* current twiddle factor */
	xorl	%ebp, %ebp		/* m */

.Lfft_butterfly:
	/*
	 * xmm0 = a = [ar, ai]
	 * xmm1 = b = [br, bi], subsequently replaced by tw[m]*b
	 * xmm2 = w = [wr, wi]
	 */
	movupd	(%rdi), %xmm0
	movupd	(%rdx), %xmm1
	movupd	(%rsi), %xmm2

	/* xmm3 = [wr, wr], xmm4 = [wi, wi]. */
	movapd	%xmm2, %xmm3
	unpcklpd	%xmm2, %xmm3
	movapd	%xmm2, %xmm4
	unpckhpd	%xmm2, %xmm4

	/* xmm5 = [bi, br]. */
	movapd	%xmm1, %xmm5
	shufpd	$1, %xmm5, %xmm5

	/*
	 * xmm1 = [br*wr,     bi*wr]
	 * xmm5 = [bi*wi,     br*wi]
	 *
	 * Negating the low lane of xmm5 and adding gives:
	 * xmm1 = [br*wr-bi*wi, bi*wr+br*wi].
	 */
	mulpd	%xmm3, %xmm1
	mulpd	%xmm4, %xmm5
	xorpd	%xmm7, %xmm5
	addpd	%xmm5, %xmm1

	/* First output = a + w*b, second output = a - w*b. */
	movapd	%xmm0, %xmm2
	addpd	%xmm1, %xmm0
	subpd	%xmm1, %xmm2
	movupd	%xmm0, (%rdi)
	movupd	%xmm2, (%rdx)

	addq	$16, %rdi
	addq	$16, %rdx
	addq	%r11, %rsi
	incq	%rbp
	cmpq	%r9, %rbp
	jb	.Lfft_butterfly

	/* Advance to the next block of len complex numbers. */
	movq	%r8, %rax
	shlq	$4, %rax
	addq	%rax, %rbx
	cmpq	%rcx, %rbx
	jb	.Lfft_block

	/* Stop after the stage whose length is n. */
	cmpq	%r12, %r8
	je	.Lfft_return

	addq	%r8, %r8		/* len *= 2 */
	shrq	$1, %r10		/* twiddle step /= 2 */
	jmp	.Lfft_stage

.Lfft_return:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	fft, .-fft

	.section	.rodata
	.p2align	4
.Lfft_negate_low:
	.quad	0x8000000000000000
	.quad	0x0000000000000000

	.section	.note.GNU-stack,"",@progbits

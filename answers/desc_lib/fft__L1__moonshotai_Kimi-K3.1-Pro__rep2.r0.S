	.section .rodata
	.p2align 4
.Lnegate_low:
	.quad	0x8000000000000000
	.quad	0

	.text
	.globl	fft
	.type	fft, @function
fft:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		/* n */
	movq	%rsi, %r13		/* tw */
	movq	%rdx, %r14		/* x */
	movq	%rcx, %r15		/* y */

	cmpq	$1, %r12
	jne	.Lfft_bit_reverse

	movups	(%r14), %xmm0
	movups	%xmm0, (%r15)
	jmp	.Lfft_done

	/*
	 * Copy x to y in bit-reversed order.
	 * r8 = source index, r9 = bit-reversed destination index.
	 */
.Lfft_bit_reverse:
	xorl	%r8d, %r8d
	xorl	%r9d, %r9d

.Lfft_copy_loop:
	movq	%r8, %rax
	shlq	$4, %rax
	movups	(%r14,%rax), %xmm0

	movq	%r9, %rax
	shlq	$4, %rax
	movups	%xmm0, (%r15,%rax)

	incq	%r8
	cmpq	%r12, %r8
	jae	.Lfft_copy_done

	movq	%r12, %r11
	shrq	$1, %r11

.Lfft_reverse_test:
	testq	%r11, %r9
	jz	.Lfft_reverse_flip
	xorq	%r11, %r9
	shrq	%r11
	jmp	.Lfft_reverse_test

.Lfft_reverse_flip:
	xorq	%r11, %r9
	jmp	.Lfft_copy_loop

	/*
	 * Iterative radix-2 Cooley-Tukey transform.
	 *
	 * rbx = current transform length
	 * rbp = half the current length
	 * r8  = n / current length (twiddle stride)
	 * r9  = block base
	 * r10 = position within a half-block
	 */
.Lfft_copy_done:
	movq	$2, %rbx

.Lfft_stage:
	cmpq	%r12, %rbx
	ja	.Lfft_done

	movq	%rbx, %rbp
	shrq	$1, %rbp

	movq	%r12, %rax
	xorl	%edx, %edx
	divq	%rbx
	movq	%rax, %r8

	xorl	%r9d, %r9d

.Lfft_block:
	xorl	%r10d, %r10d

.Lfft_butterfly:
	/* Address of twiddle factor tw[(r10 * r8)]. */
	movq	%r10, %rax
	imulq	%r8, %rax
	shlq	$4, %rax
	leaq	(%r13,%rax), %rsi

	/* Addresses of the two complex inputs/outputs. */
	leaq	(%r9,%r10), %rax
	shlq	$4, %rax
	leaq	(%r15,%rax), %rdi

	movq	%rbp, %rcx
	shlq	$4, %rcx
	leaq	(%rdi,%rcx), %rdx

	/*
	 * xmm0 = a
	 * xmm1 = b
	 * xmm2 = w = (wr, wi)
	 *
	 * Form t = b*w without requiring aligned array addresses.
	 */
	movupd	(%rdi), %xmm0
	movupd	(%rdx), %xmm1
	movupd	(%rsi), %xmm2

	movapd	%xmm1, %xmm3
	unpcklpd %xmm3, %xmm3		/* (br, br) */

	movapd	%xmm1, %xmm4
	unpckhpd %xmm4, %xmm4		/* (bi, bi) */

	movapd	%xmm2, %xmm5
	shufpd	$1, %xmm5, %xmm5	/* (wi, wr) */

	mulpd	%xmm2, %xmm3		/* (br*wr, br*wi) */
	mulpd	%xmm5, %xmm4		/* (bi*wi, bi*wr) */

	xorpd	.Lnegate_low(%rip), %xmm4
	addpd	%xmm4, %xmm3		/* t = b*w */

	movapd	%xmm0, %xmm6
	addpd	%xmm3, %xmm0		/* a + t */
	subpd	%xmm3, %xmm6		/* a - t */

	movupd	%xmm0, (%rdi)
	movupd	%xmm6, (%rdx)

	incq	%r10
	cmpq	%rbp, %r10
	jb	.Lfft_butterfly

	addq	%rbx, %r9
	cmpq	%r12, %r9
	jb	.Lfft_block

	addq	%rbx, %rbx
	jmp	.Lfft_stage

.Lfft_done:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	fft, .-fft

	.section .note.GNU-stack,"",@progbits

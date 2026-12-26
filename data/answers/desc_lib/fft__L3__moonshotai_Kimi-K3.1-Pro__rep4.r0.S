	.section .rodata
	.p2align 4
.Lfft_negate_real:
	.quad	0x8000000000000000, 0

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

	/*
	 * Copy x to y in bit-reversed order.  The loop over set bits
	 * implements the usual incremental bit-reversed counter.
	 */
	xorl	%ebx, %ebx		/* i = 0 */
	xorl	%ebp, %ebp		/* rev = 0 */
.Lfft_copy:
	movq	%rbx, %rax
	salq	$4, %rax		/* 16 bytes per complex number */
	movupd	(%r14,%rax), %xmm0

	movq	%rbp, %rcx
	salq	$4, %rcx
	movupd	%xmm0, (%r15,%rcx)

	incq	%rbx
	cmpq	%r12, %rbx
	je	.Lfft_copy_done

	movq	%r12, %r8
	shrq	$1, %r8			/* bit = n / 2 */
.Lfft_reverse_bits:
	testq	%r8, %rbp
	jz	.Lfft_reverse_done
	xorq	%r8, %rbp		/* clear a trailing one */
	shrq	$1, %r8
	jmp	.Lfft_reverse_bits
.Lfft_reverse_done:
	xorq	%r8, %rbp		/* set the first zero bit */
	jmp	.Lfft_copy

.Lfft_copy_done:
	cmpq	$1, %r12
	je	.Lfft_done

	/*
	 * Iterative decimation-in-time FFT.
	 *
	 * rbx = current transform length (len)
	 * rbp = len / 2
	 * r8  = n / len, the stride in the twiddle table
	 * r9  = base of the current subtransform
	 * r10 = butterfly index within that subtransform
	 */
	movq	$2, %rbx
	movq	%r12, %r8
	shrq	$1, %r8

.Lfft_stage:
	movq	%rbx, %rbp
	shrq	$1, %rbp
	xorl	%r9d, %r9d

.Lfft_base:
	xorl	%r10d, %r10d

.Lfft_butterfly:
	/* Byte address of a = y[base + m]. */
	leaq	(%r9,%r10), %rax
	salq	$4, %rax

	/* Byte address of b = y[base + m + len/2]. */
	movq	%rbp, %rcx
	salq	$4, %rcx
	addq	%rax, %rcx

	/* Byte address of tw[m * (n/len)]. */
	movq	%r10, %rdx
	imulq	%r8, %rdx
	salq	$4, %rdx

	movupd	(%r15,%rax), %xmm0	/* a = [ar, ai] */
	movupd	(%r15,%rcx), %xmm1	/* b = [br, bi] */
	movupd	(%r13,%rdx), %xmm2	/* w = [wr, wi] */

	movapd	%xmm2, %xmm3
	shufpd	$0, %xmm3, %xmm3	/* [wr, wr] */
	movapd	%xmm2, %xmm4
	shufpd	$3, %xmm4, %xmm4	/* [wi, wi] */
	movapd	%xmm1, %xmm5
	shufpd	$1, %xmm5, %xmm5	/* [bi, br] */

	mulpd	%xmm1, %xmm3		/* [wr*br, wr*bi] */
	mulpd	%xmm5, %xmm4		/* [wi*bi, wi*br] */

	/* Form t = w*b = [wr*br-wi*bi, wr*bi+wi*br]. */
	xorpd	.Lfft_negate_real(%rip), %xmm4
	addpd	%xmm4, %xmm3

	movapd	%xmm0, %xmm5
	addpd	%xmm3, %xmm5		/* a + t */
	subpd	%xmm3, %xmm0		/* a - t */

	movupd	%xmm5, (%r15,%rax)
	movupd	%xmm0, (%r15,%rcx)

	incq	%r10
	cmpq	%rbp, %r10
	jb	.Lfft_butterfly

	addq	%rbx, %r9
	cmpq	%r12, %r9
	jb	.Lfft_base

	addq	%rbx, %rbx		/* len *= 2 */
	shrq	%r8			/* twiddle stride /= 2 */
	cmpq	%r12, %rbx
	jbe	.Lfft_stage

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

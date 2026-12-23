	.section .rodata
	.p2align 4
.Lfft_negate_real:
	.quad	0x8000000000000000
	.quad	0

	.text
	.globl	fft
	.type	fft, @function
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

	/*
	 * Copy x to y in bit-reversed order.  Each complex number is
	 * copied with one 16-byte move.  rdx is the bit-reversed index.
	 */
	xorl	%eax, %eax		/* j */
	xorl	%edx, %edx		/* bit-reversed j */
.Lcopy_bit_reversed:
	movq	%rax, %r8
	shlq	$4, %r8
	movups	(%r14,%r8), %xmm0

	movq	%rdx, %r9
	shlq	$4, %r9
	movups	%xmm0, (%r15,%r9)

	incq	%rax
	cmpq	%r12, %rax
	jae	.Lcopy_done

	/* Advance the bit-reversed counter. */
	movq	%r12, %r10
	shrq	%r10
.Lreverse_test:
	testq	%r10, %rdx
	jz	.Lreverse_flip
	xorq	%r10, %rdx
	shrq	%r10
	jmp	.Lreverse_test
.Lreverse_flip:
	xorq	%r10, %rdx
	jmp	.Lcopy_bit_reversed

.Lcopy_done:
	cmpq	$1, %r12
	je	.Lfft_done

	/*
	 * Iterative radix-2 decimation-in-time transform.
	 *
	 * rbx = current subtransform length
	 * rbp = half of that length
	 * r11 = byte stride between successive entries of tw
	 * rdi = address just past the last complex element of y
	 */
	movq	%r12, %rdi
	shlq	$4, %rdi
	addq	%r15, %rdi

	movq	$2, %rbx
	movq	%r12, %r11
	shlq	$3, %r11

.Lstage:
	movq	%rbx, %rbp
	shrq	%rbp
	movq	%r15, %r8		/* first u in this block */

.Lblock:
	movq	%rbp, %r9
	shlq	$4, %r9
	addq	%r8, %r9		/* corresponding v */
	movq	%r13, %r10		/* current twiddle factor */
	movq	%rbp, %rcx		/* butterflies in this block */

.Lbutterfly:
	/*
	 * Form v * (wr + i*wi).  The two packed doubles in xmm2
	 * become the real and imaginary parts of that product.
	 */
	movupd	(%r9), %xmm0		/* [vr, vi] */
	movupd	(%r10), %xmm1		/* [wr, wi] */

	movapd	%xmm0, %xmm2
	movapd	%xmm1, %xmm3
	shufpd	$0, %xmm2, %xmm2	/* [vr, vr] */
	shufpd	$1, %xmm3, %xmm3	/* [wi, wr] */
	shufpd	$3, %xmm0, %xmm0	/* [vi, vi] */

	mulpd	%xmm1, %xmm2		/* [vr*wr, vr*wi] */
	mulpd	%xmm3, %xmm0		/* [vi*wi, vi*wr] */
	xorpd	.Lfft_negate_real(%rip), %xmm0
	addpd	%xmm0, %xmm2		/* [vr*wr-vi*wi, vr*wi+vi*wr] */

	movupd	(%r8), %xmm4		/* u */
	movapd	%xmm4, %xmm5
	addpd	%xmm2, %xmm4		/* u + product */
	subpd	%xmm2, %xmm5		/* u - product */
	movupd	%xmm4, (%r8)
	movupd	%xmm5, (%r9)

	addq	$16, %r8
	addq	$16, %r9
	addq	%r11, %r10
	decq	%rcx
	jnz	.Lbutterfly

	/* r9 is now the start of the next block. */
	movq	%r9, %r8
	cmpq	%rdi, %r8
	jb	.Lblock

	shlq	$1, %rbx
	shrq	$1, %r11
	cmpq	%r12, %rbx
	jbe	.Lstage

.Lfft_done:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	fft, .-fft

	.section .note.GNU-stack,"",@progbits

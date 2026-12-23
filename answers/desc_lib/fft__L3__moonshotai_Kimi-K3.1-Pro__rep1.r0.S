	.section .rodata
	.p2align 4
.Lnegate_low:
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

	movq	%rdi, %rbx		/* n */
	movq	%rsi, %r12		/* twiddle table */
	movq	%rcx, %r13		/* output array */

	cmpq	$1, %rbx
	jne	.Lcopy_setup

	movupd	(%rdx), %xmm0
	movupd	%xmm0, (%r13)
	jmp	.Ldone

	/*
	 * Copy x to y in bit-reversed order.  r10 is the bit-reversed
	 * complex-element index corresponding to the current input element.
	 */
.Lcopy_setup:
	movq	%rdx, %r8		/* current input pointer */
	movq	%rbx, %r9		/* elements remaining */
	xorl	%r10d, %r10d		/* reversed index */

.Lcopy_loop:
	movupd	(%r8), %xmm0
	movq	%r10, %rax
	shlq	$4, %rax
	movupd	%xmm0, (%r13,%rax)

	addq	$16, %r8
	decq	%r9
	jz	.Lstages_setup

	/* Increment the bit-reversed counter. */
	movq	%rbx, %r11
	shrq	$1, %r11
.Lreverse_carry:
	testq	%r11, %r10
	jz	.Lreverse_toggle
	xorq	%r11, %r10
	shrq	%r11
	jmp	.Lreverse_carry
.Lreverse_toggle:
	xorq	%r11, %r10
	jmp	.Lcopy_loop

	/*
	 * Iterative radix-2 decimation-in-time butterflies.
	 *
	 * r14 = current transform length
	 * r15 = half of that length
	 * rbp = stride between successive entries of the twiddle table
	 * r10 = complex-element offset of the current block
	 */
.Lstages_setup:
	movq	$2, %r14
	movq	%rbx, %rbp
	shrq	$1, %rbp

.Lstage:
	movq	%r14, %r15
	shrq	$1, %r15
	xorl	%r10d, %r10d

.Lblock:
	movq	%r10, %rax
	shlq	$4, %rax
	leaq	(%r13,%rax), %r8	/* pointer to a */

	movq	%r15, %r9
	shlq	$4, %r9
	leaq	(%r8,%r9), %r9		/* pointer to b */

	movq	%r12, %rdx		/* current twiddle pointer */
	movq	%rbp, %r11
	shlq	$4, %r11		/* twiddle-pointer increment */
	movq	%r15, %rsi		/* butterflies in this block */

.Lbutterfly:
	/*
	 * xmm0 = b * w, where b = [br, bi] and w = [wr, wi].
	 * The result is [br*wr - bi*wi, bi*wr + br*wi].
	 */
	movupd	(%r9), %xmm0
	movapd	%xmm0, %xmm2
	movupd	(%rdx), %xmm1
	movapd	%xmm1, %xmm3

	unpcklpd %xmm1, %xmm1		/* [wr, wr] */
	unpckhpd %xmm3, %xmm3		/* [wi, wi] */
	shufpd	$1, %xmm2, %xmm2	/* [bi, br] */

	mulpd	%xmm1, %xmm0		/* [br*wr, bi*wr] */
	mulpd	%xmm3, %xmm2		/* [bi*wi, br*wi] */
	xorpd	.Lnegate_low(%rip), %xmm2
	addpd	%xmm2, %xmm0

	movupd	(%r8), %xmm4		/* a */
	movapd	%xmm4, %xmm5
	addpd	%xmm0, %xmm4		/* a + b*w */
	subpd	%xmm0, %xmm5		/* a - b*w */
	movupd	%xmm4, (%r8)
	movupd	%xmm5, (%r9)

	addq	$16, %r8
	addq	$16, %r9
	addq	%r11, %rdx
	decq	%rsi
	jnz	.Lbutterfly

	addq	%r14, %r10
	cmpq	%rbx, %r10
	jb	.Lblock

	cmpq	%rbx, %r14
	je	.Ldone
	shlq	$1, %r14
	shrq	$1, %rbp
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

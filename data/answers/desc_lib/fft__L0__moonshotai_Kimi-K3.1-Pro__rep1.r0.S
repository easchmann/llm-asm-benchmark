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

	movq	%rdi, %r12		/* r12 = n */
	movq	%rsi, %r13		/* r13 = tw */
	movq	%rdx, %r14		/* r14 = x */
	movq	%rcx, %r15		/* r15 = y */

	/*
	 * Bit-reversal permutation.  rdx is the bit-reversed index
	 * corresponding to the sequential index rbp.  Advancing rdx
	 * after each copy is an increment in bit-reversed order.
	 */
	xorl	%ebp, %ebp		/* i = 0 */
	xorl	%edx, %edx		/* r = 0 */

.Lpermute:
	movq	%rbp, %rax
	shlq	$4, %rax		/* byte offset of x complex[i] */
	movq	%rdx, %rsi
	shlq	$4, %rsi		/* byte offset of y complex[r] */

	movq	(%r14,%rax), %rcx
	movq	%rcx, (%r15,%rsi)
	movq	8(%r14,%rax), %rcx
	movq	%rcx, 8(%r15,%rsi)

	incq	%rbp
	cmpq	%r12, %rbp
	jge	.Lbutterflies_init

	movq	%r12, %rcx
	shrq	$1, %rcx		/* mask = n / 2 */

.Lpermute_advance:
	testq	%rcx, %rdx
	jz	.Lpermute_set_bit
	xorq	%rcx, %rdx		/* clear a trailing reversed 1 bit */
	shrq	$1, %rcx
	jmp	.Lpermute_advance

.Lpermute_set_bit:
	xorq	%rcx, %rdx		/* set the first reversed 0 bit */
	jmp	.Lpermute

.Lbutterflies_init:
	movl	$2, %ebx		/* len = 2 */
	movl	$1, %ebp		/* half = 1 */
	movq	%r12, %r14
	shrq	$1, %r14		/* step = n / 2 */

.Llen_loop:
	cmpq	%r12, %rbx
	jg	.Ldone

	xorl	%edi, %edi		/* s = 0 */

.Ls_loop:
	cmpq	%r12, %rdi
	jge	.Lnext_len

	xorl	%esi, %esi		/* j = 0 */

.Lj_loop:
	cmpq	%rbp, %rsi
	jge	.Lnext_s

	/* Twiddle byte offset: 16 * j * step. */
	movq	%rsi, %rax
	imulq	%r14, %rax
	shlq	$4, %rax

	/* Form byte offsets and pointers for a and b. */
	leaq	(%rdi,%rsi), %rcx	/* s + j */
	movq	%rcx, %rdx
	shlq	$4, %rcx
	addq	%rbp, %rdx		/* s + j + half */
	shlq	$4, %rdx
	leaq	(%r15,%rcx), %r8	/* a */
	leaq	(%r15,%rdx), %r9	/* b */

	/* xmm0 = wr, xmm1 = wi, xmm2 = b[0], xmm3 = b[1]. */
	movsd	(%r13,%rax), %xmm0
	movsd	8(%r13,%rax), %xmm1
	movsd	(%r9), %xmm2
	movsd	8(%r9), %xmm3

	/* xmm4 = tr = wr*b[0] - wi*b[1]. */
	movapd	%xmm0, %xmm4
	mulsd	%xmm2, %xmm4
	movapd	%xmm1, %xmm5
	mulsd	%xmm3, %xmm5
	subsd	%xmm5, %xmm4

	/* xmm0 = ti = wr*b[1] + wi*b[0]. */
	mulsd	%xmm3, %xmm0
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0

	/* Load the original a values. */
	movsd	(%r8), %xmm1
	movsd	8(%r8), %xmm2

	/* b[0] = a[0] - tr; b[1] = a[1] - ti. */
	movapd	%xmm1, %xmm3
	subsd	%xmm4, %xmm3
	movsd	%xmm3, (%r9)
	movapd	%xmm2, %xmm5
	subsd	%xmm0, %xmm5
	movsd	%xmm5, 8(%r9)

	/* a[0] = a[0] + tr; a[1] = a[1] + ti. */
	addsd	%xmm4, %xmm1
	movsd	%xmm1, (%r8)
	addsd	%xmm0, %xmm2
	movsd	%xmm2, 8(%r8)

	incq	%rsi
	jmp	.Lj_loop

.Lnext_s:
	addq	%rbx, %rdi		/* s += len */
	jmp	.Ls_loop

.Lnext_len:
	addq	%rbx, %rbx		/* len *= 2 */
	addq	%rbp, %rbp		/* half *= 2 */
	shrq	$1, %r14		/* step /= 2 */
	jmp	.Llen_loop

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	fft, .-fft
	.section	.note.GNU-stack,"",@progbits

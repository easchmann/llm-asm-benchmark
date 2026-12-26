	.text
	.globl	fft
	.type	fft, @function

/*
 * void fft(long n, const double *tw, const double *x, double *y)
 *
 * Copy x to y, reorder y into bit-reversed order, and perform an
 * in-place iterative radix-2 decimation-in-time FFT.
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
	movq	%rcx, %r15		/* y */

	/* Copy all 2*n doubles from x to y. */
	movq	%rdx, %rsi
	movq	%r15, %rdi
	movq	%r12, %rcx
	addq	%rcx, %rcx
	rep movsq

	/*
	 * In-place bit-reversal permutation.
	 * r8 = i, r9 = bit_reversed_i.
	 */
	xorl	%r8d, %r8d
	xorl	%r9d, %r9d

.Lbitrev_loop:
	cmpq	%r9, %r8
	jae	.Lbitrev_no_swap

	movq	%r8, %rax
	shlq	$4, %rax
	leaq	(%r15,%rax), %r10

	movq	%r9, %rax
	shlq	$4, %rax
	leaq	(%r15,%rax), %r11

	movupd	(%r10), %xmm0
	movupd	(%r11), %xmm1
	movupd	%xmm1, (%r10)
	movupd	%xmm0, (%r11)

.Lbitrev_no_swap:
	/* Increment the bit-reversed index. */
	movq	%r12, %rax
	shrq	$1, %rax		/* rax = n/2 */

.Lbitrev_update:
	testq	%rax, %r9
	jz	.Lbitrev_update_done
	xorq	%rax, %r9
	shrq	$1, %rax
	jmp	.Lbitrev_update

.Lbitrev_update_done:
	xorq	%rax, %r9

	incq	%r8
	cmpq	%r12, %r8
	jb	.Lbitrev_loop

	/*
	 * Butterfly stages.
	 * rbx = current transform length, initially 2.
	 * rbp = half the current length.
	 * r14 = n / length, the stride between twiddle factors.
	 */
	movl	$2, %ebx
	movq	%r12, %r14
	shrq	$1, %r14

.Lstage_loop:
	cmpq	%r12, %rbx
	ja	.Lfft_done

	movq	%rbx, %rbp
	shrq	$1, %rbp

	movq	%rbp, %r10
	shlq	$4, %r10		/* byte offset between a and b */

	xorl	%r8d, %r8d		/* base of current subtransform */

.Lbase_loop:
	xorl	%r9d, %r9d		/* j */

.Lbutterfly_loop:
	/* Load tw[j * (n/length)] as [wr, wi]. */
	movq	%r9, %rax
	imulq	%r14, %rax
	shlq	$4, %rax
	leaq	(%r13,%rax), %rcx
	movupd	(%rcx), %xmm2

	/* Addresses of a = y[base+j] and b = y[base+j+half]. */
	leaq	(%r8,%r9), %rax
	shlq	$4, %rax
	leaq	(%r15,%rax), %r11
	leaq	(%r11,%r10), %rdx

	movupd	(%r11), %xmm0		/* a = [ar, ai] */
	movupd	(%rdx), %xmm1		/* b = [br, bi] */

	/*
	 * Form b*w using packed double operations:
	 *   real = br*wr - bi*wi
	 *   imag = br*wi + bi*wr
	 */
	movapd	%xmm1, %xmm3
	unpcklpd %xmm1, %xmm1		/* [br, br] */
	unpckhpd %xmm3, %xmm3		/* [bi, bi] */

	movapd	%xmm2, %xmm4
	shufpd	$1, %xmm4, %xmm4	/* [wi, wr] */

	mulpd	%xmm2, %xmm1		/* [br*wr, br*wi] */
	mulpd	%xmm4, %xmm3		/* [bi*wi, bi*wr] */
	xorpd	.Lsign_mask(%rip), %xmm3
	addpd	%xmm3, %xmm1		/* p = b*w */

	movapd	%xmm0, %xmm3
	addpd	%xmm1, %xmm0		/* a + p */
	subpd	%xmm1, %xmm3		/* a - p */

	movupd	%xmm0, (%r11)
	movupd	%xmm3, (%rdx)

	incq	%r9
	cmpq	%rbp, %r9
	jb	.Lbutterfly_loop

	addq	%rbx, %r8
	cmpq	%r12, %r8
	jb	.Lbase_loop

	addq	%rbx, %rbx
	shrq	$1, %r14
	jmp	.Lstage_loop

.Lfft_done:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	fft, .-fft

	.section	.rodata
	.p2align	4
.Lsign_mask:
	.quad	0x8000000000000000
	.quad	0

	.section	.note.GNU-stack,"",@progbits

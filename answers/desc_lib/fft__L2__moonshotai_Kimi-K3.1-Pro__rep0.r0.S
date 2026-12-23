	.text
	.globl	fft
	.type	fft, @function
	.p2align 4
fft:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		# n
	movq	%rsi, %r13		# tw
	movq	%rcx, %r14		# y

	cmpq	$1, %r12
	jne	.Lbit_reverse_setup

	movupd	(%rdx), %xmm0
	movupd	%xmm0, (%r14)
	jmp	.Lreturn

	/*
	 * Bit-reversal permutation: y[j] = x[reverse(j)].
	 * r9 is the bit-reversed index, r10 is the advancing y pointer.
	 */
.Lbit_reverse_setup:
	xorl	%r9d, %r9d
	movq	%r14, %r10
	movq	%r12, %r8

.Lbit_reverse_copy:
	movq	%r9, %rax
	shlq	$4, %rax
	movupd	(%rdx,%rax), %xmm0
	movupd	%xmm0, (%r10)
	addq	$16, %r10

	decq	%r8
	jz	.Lstages_setup

	movq	%r12, %r11
	shrq	%r11
.Lreverse_increment:
	testq	%r11, %r9
	jz	.Lreverse_flip
	xorq	%r11, %r9
	shrq	%r11
	jmp	.Lreverse_increment
.Lreverse_flip:
	xorq	%r11, %r9
	jmp	.Lbit_reverse_copy

	/*
	 * Iterative radix-2 decimation-in-time butterflies.
	 * r15 = current transform length, rbx = n / length.
	 */
.Lstages_setup:
	movq	$2, %r15
	movq	%r12, %rbx
	shrq	%rbx

.Lstage:
	movq	%r15, %r8
	shrq	%r8			# half = length / 2
	movq	%r8, %r9
	shlq	$4, %r9			# byte distance between a and b
	movq	%rbx, %r10
	shlq	$4, %r10		# byte stride in tw
	xorl	%r11d, %r11d		# block offset in bytes

.Lblock:
	leaq	(%r14,%r11), %rcx	# pointer to a
	movq	%r13, %rsi		# pointer to current twiddle
	movq	%r8, %rdx		# butterfly count

.Lbutterfly:
	leaq	(%rcx,%r9), %rax	# pointer to b

	/* xmm0 = a, xmm1 = b, xmm2 = w, all as [real, imag]. */
	movupd	(%rcx), %xmm0
	movupd	(%rax), %xmm1
	movupd	(%rsi), %xmm2

	/*
	 * Form w*b in xmm1.
	 * After the multiplications:
	 *   xmm1 = [br*wr, bi*wr]
	 *   xmm3 = [bi*wi, br*wi]
	 * The final shuffle selects the real difference and imaginary sum.
	 */
	movapd	%xmm1, %xmm3
	shufpd	$1, %xmm3, %xmm3	# [bi, br]
	movapd	%xmm2, %xmm4
	unpcklpd %xmm4, %xmm4		# [wr, wr]
	unpckhpd %xmm2, %xmm2		# [wi, wi]
	mulpd	%xmm4, %xmm1
	mulpd	%xmm2, %xmm3

	movapd	%xmm1, %xmm2
	addpd	%xmm3, %xmm2
	subpd	%xmm3, %xmm1
	shufpd	$2, %xmm2, %xmm1	# xmm1 = w*b

	movapd	%xmm0, %xmm2
	addpd	%xmm1, %xmm2		# a + w*b
	subpd	%xmm1, %xmm0		# a - w*b
	movupd	%xmm2, (%rcx)
	movupd	%xmm0, (%rax)

	addq	$16, %rcx
	addq	%r10, %rsi
	decq	%rdx
	jnz	.Lbutterfly

	/* Advance to the next block of the current stage. */
	movq	%r15, %rax
	shlq	$4, %rax
	addq	%rax, %r11
	movq	%r12, %rax
	shlq	$4, %rax
	cmpq	%rax, %r11
	jb	.Lblock

	cmpq	%r12, %r15
	je	.Lreturn
	shlq	%r15
	shrq	%rbx
	jmp	.Lstage

.Lreturn:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	fft, .-fft

	.section .note.GNU-stack,"",@progbits

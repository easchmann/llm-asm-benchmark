	.text
	.globl	fft
	.type	fft, @function
fft:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/*
	 * Bit-reversed permutation.  r9 is the bit-reversed index
	 * corresponding to the sequential input pointed to by r11.
	 * The reverse counter is incremented without an inner bit loop.
	 */
	movq	%rdx, %r11
	movq	%rdi, %r8
	xorl	%r9d, %r9d

.Lpermute:
	movq	%r9, %rax
	shlq	$4, %rax
	movdqu	(%r11), %xmm0
	movdqu	%xmm0, (%rcx,%rax)
	addq	$16, %r11

	decq	%r8
	jz	.Lpermutation_done

	movq	%rdi, %rax
	shrq	$1, %rax
.Lreverse_carry:
	testq	%rax, %r9
	jz	.Lreverse_carry_done
	xorq	%rax, %r9
	shrq	$1, %rax
	jmp	.Lreverse_carry
.Lreverse_carry_done:
	xorq	%rax, %r9
	jmp	.Lpermute

.Lpermutation_done:
	/*
	 * r8   = len
	 * r9   = half
	 * r10  = half * 16, the byte offset from a to b
	 * r11  = s
	 * r12  = remaining j iterations
	 * r13  = pointer to a
	 * r14  = pointer to the current twiddle factor
	 * r15  = pointer to b
	 * rbx  = twiddle-pointer stride, step * 16 bytes
	 */
	movq	%rdi, %rbx
	shlq	$3, %rbx
	movl	$2, %r8d
	cmpq	%rdi, %r8
	jg	.Ldone

.Llength_loop:
	movq	%r8, %r9
	shrq	$1, %r9
	movq	%r9, %r10
	shlq	$4, %r10
	xorl	%r11d, %r11d

.Lblock_loop:
	movq	%r11, %r13
	shlq	$4, %r13
	addq	%rcx, %r13
	movq	%rsi, %r14
	movq	%r9, %r12

.Lbutterfly_loop:
	leaq	(%r13,%r10), %r15

	movsd	(%r14), %xmm0		/* wr */
	movsd	8(%r14), %xmm1		/* wi */
	movsd	(%r15), %xmm2		/* b real */
	movsd	8(%r15), %xmm3		/* b imaginary */
	movsd	(%r13), %xmm4		/* a real */
	movsd	8(%r13), %xmm5		/* a imaginary */

	movapd	%xmm0, %xmm6
	mulsd	%xmm2, %xmm6		/* wr * b[0] */
	movapd	%xmm1, %xmm7
	mulsd	%xmm3, %xmm7		/* wi * b[1] */
	subsd	%xmm7, %xmm6		/* tr */

	mulsd	%xmm3, %xmm0		/* wr * b[1] */
	mulsd	%xmm2, %xmm1		/* wi * b[0] */
	addsd	%xmm1, %xmm0		/* ti */

	movapd	%xmm4, %xmm2
	subsd	%xmm6, %xmm2
	movsd	%xmm2, (%r15)

	movapd	%xmm5, %xmm3
	subsd	%xmm0, %xmm3
	movsd	%xmm3, 8(%r15)

	addsd	%xmm6, %xmm4
	movsd	%xmm4, (%r13)

	addsd	%xmm0, %xmm5
	movsd	%xmm5, 8(%r13)

	addq	$16, %r13
	addq	%rbx, %r14
	decq	%r12
	jnz	.Lbutterfly_loop

	addq	%r8, %r11
	cmpq	%rdi, %r11
	jl	.Lblock_loop

	cmpq	%rdi, %r8
	je	.Ldone
	shlq	$1, %r8
	shrq	$1, %rbx
	jmp	.Llength_loop

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	fft, .-fft

	.section	.note.GNU-stack,"",@progbits

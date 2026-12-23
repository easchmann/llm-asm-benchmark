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
	 * Copy x into y in bit-reversed order.
	 * r8 = input index, r9 = bit-reversed output index.
	 */
	xorl	%r8d, %r8d
	xorl	%r9d, %r9d

.Lcopy_loop:
	movq	%r8, %rax
	shlq	$4, %rax
	movupd	(%r14,%rax), %xmm0

	movq	%r9, %rax
	shlq	$4, %rax
	movupd	%xmm0, (%r15,%rax)

	incq	%r8
	cmpq	%r12, %r8
	jae	.Lcopy_done

	/* Advance the bit-reversed index. */
	movq	%r12, %r10
	shrq	$1, %r10
.Lreverse_bits:
	testq	%r10, %r9
	jz	.Lreverse_done
	xorq	%r10, %r9
	shrq	$1, %r10
	jmp	.Lreverse_bits
.Lreverse_done:
	xorq	%r10, %r9
	jmp	.Lcopy_loop

.Lcopy_done:
	cmpq	$1, %r12
	je	.Ldone

	/*
	 * Iterative radix-2 decimation-in-time butterflies.
	 *
	 * rbx = current transform length
	 * rbp = half of that length
	 * r10 = n / length, the twiddle-table index increment
	 */
	movq	$2, %rbx
	movq	$1, %rbp
	movq	%r12, %r10
	shrq	$1, %r10

.Llength_loop:
	movq	%r10, %r11
	shlq	$4, %r11		/* twiddle pointer increment in bytes */
	xorl	%r8d, %r8d		/* first complex index of this block */

.Lblock_loop:
	movq	%r8, %rax
	shlq	$4, %rax
	leaq	(%r15,%rax), %rsi	/* pointer to upper input/output */
	leaq	(%rsi,%rbx,8), %rdi	/* pointer to lower input/output */
	movq	%r13, %rdx		/* twiddle pointer */
	movq	%rbp, %rcx		/* butterfly count */

.Lbutterfly_loop:
	/* Complex multiplication: xmm4 = twiddle * lower. */
	movupd	(%rdx), %xmm2		/* [wr, wi] */
	movupd	(%rdi), %xmm3		/* [vr, vi] */

	movapd	%xmm2, %xmm4
	movapd	%xmm2, %xmm5
	shufpd	$0, %xmm4, %xmm4	/* [wr, wr] */
	shufpd	$3, %xmm5, %xmm5	/* [wi, wi] */

	mulpd	%xmm3, %xmm4		/* [wr*vr, wr*vi] */
	shufpd	$1, %xmm3, %xmm3	/* [vi, vr] */
	mulpd	%xmm5, %xmm3		/* [wi*vi, wi*vr] */
	xorpd	.Lsign_low(%rip), %xmm3	/* [-wi*vi, wi*vr] */
	addpd	%xmm3, %xmm4		/* [tr, ti] */

	movupd	(%rsi), %xmm5		/* upper */
	movapd	%xmm5, %xmm6
	addpd	%xmm4, %xmm5		/* upper + product */
	subpd	%xmm4, %xmm6		/* upper - product */
	movupd	%xmm5, (%rsi)
	movupd	%xmm6, (%rdi)

	addq	$16, %rsi
	addq	$16, %rdi
	addq	%r11, %rdx
	decq	%rcx
	jnz	.Lbutterfly_loop

	addq	%rbx, %r8
	cmpq	%r12, %r8
	jb	.Lblock_loop

	cmpq	%r12, %rbx
	je	.Ldone

	addq	%rbx, %rbx		/* double transform length */
	addq	%rbp, %rbp		/* double half length */
	shrq	$1, %r10		/* halve twiddle stride */
	jmp	.Llength_loop

.Ldone:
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
.Lsign_low:
	.quad	0x8000000000000000
	.quad	0

	.section	.note.GNU-stack,"",@progbits

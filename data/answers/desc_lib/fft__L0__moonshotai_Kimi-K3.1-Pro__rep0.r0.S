	.text
	.globl	fft
	.type	fft, @function
	.p2align	4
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
	 * Bit-reversed copy.  r9 is i and r10 is the corresponding
	 * bit-reversed index.  The reversal is advanced as a binary counter.
	 */
	xorl	%r9d, %r9d
	xorl	%r10d, %r10d
.Lcopy_loop:
	movq	%r9, %rax
	shlq	$4, %rax
	movups	(%r14,%rax), %xmm0

	movq	%r10, %rax
	shlq	$4, %rax
	movups	%xmm0, (%r15,%rax)

	incq	%r9
	cmpq	%r12, %r9
	jae	.Lcopy_done

	movq	%r12, %r11
	shrq	$1, %r11
.Lreverse_advance:
	testq	%r11, %r10
	jz	.Lreverse_flip
	xorq	%r11, %r10
	shrq	$1, %r11
	jmp	.Lreverse_advance
.Lreverse_flip:
	xorq	%r11, %r10
	jmp	.Lcopy_loop

.Lcopy_done:
	cmpq	$1, %r12
	je	.Ldone

	/*
	 * rbx = len, rbp = half, r9 = s, r10 = j.
	 * r8 is the twiddle-pointer increment in bytes:
	 *     16 * (n / len)
	 */
	movl	$2, %ebx
	movq	%r12, %r8
	shrq	$1, %r8
	shlq	$4, %r8

.Lstage_loop:
	movq	%rbx, %rbp
	shrq	$1, %rbp
	xorl	%r9d, %r9d

.Lblock_loop:
	/* r11 = a, rdx = b, rcx = current twiddle pointer. */
	movq	%r9, %rax
	shlq	$4, %rax
	leaq	(%r15,%rax), %r11

	movq	%rbp, %rax
	shlq	$4, %rax
	leaq	(%r11,%rax), %rdx

	movq	%r13, %rcx
	xorl	%r10d, %r10d

	.p2align	4
.Lbutterfly_loop:
	/*
	 * xmm0 = [wr, wr]
	 * xmm1 = [wi, wi]
	 * xmm2 = [br, bi]
	 * xmm3 = [bi, br]
	 */
	vmovddup	(%rcx), %xmm0
	vmovddup	8(%rcx), %xmm1
	vmovupd	(%rdx), %xmm2
	vpermilpd	$1, %xmm2, %xmm3

	/* Form [wr*br - wi*bi, wr*bi + wi*br]. */
	vmulpd	%xmm2, %xmm0, %xmm0
	vmulpd	%xmm3, %xmm1, %xmm1
	vaddsubpd	%xmm1, %xmm0, %xmm0

	/* Load a, then store a+t and a-t. */
	vmovupd	(%r11), %xmm2
	vsubpd	%xmm0, %xmm2, %xmm3
	vaddpd	%xmm0, %xmm2, %xmm2
	vmovupd	%xmm2, (%r11)
	vmovupd	%xmm3, (%rdx)

	addq	$16, %r11
	addq	$16, %rdx
	addq	%r8, %rcx
	incq	%r10
	cmpq	%rbp, %r10
	jb	.Lbutterfly_loop

	addq	%rbx, %r9
	cmpq	%r12, %r9
	jb	.Lblock_loop

	addq	%rbx, %rbx
	shrq	$1, %r8
	cmpq	%r12, %rbx
	jbe	.Lstage_loop

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	fft, .-fft

	.section	.note.GNU-stack,"",@progbits

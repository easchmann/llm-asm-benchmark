	.text
	.globl	fft
	.type	fft, @function
	.p2align	4
fft:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r8		/* n */
	movq	%rsi, %r10		/* tw */
	movq	%rdx, %r9		/* x */
	movq	%rcx, %r11		/* y */

	/* Copy x to y, one complex number (16 bytes) at a time. */
	movq	%r8, %rdi
	shlq	$4, %rdi		/* total size in bytes */
	xorl	%eax, %eax
.Lcopy_loop:
	vmovupd	(%r9,%rax), %xmm0
	vmovupd	%xmm0, (%r11,%rax)
	addq	$16, %rax
	cmpq	%rdi, %rax
	jb	.Lcopy_loop

	addq	%rdi, %r11		/* r11 = end of y */
	movq	%rcx, %r9		/* r9 = y */
	cmpq	$1, %r8
	je	.Ldone

	/*
	 * Bit-reversal permutation in y.
	 * rax = i, rdx = j.  The standard incremental update of j
	 * avoids explicitly reversing the bits of every index.
	 */
	xorl	%eax, %eax
	xorl	%edx, %edx
.Lreverse_loop:
	cmpq	%rdx, %rax
	jae	.Lno_swap

	movq	%rax, %rcx
	shlq	$4, %rcx
	vmovupd	(%r9,%rcx), %xmm0
	movq	%rdx, %rsi
	shlq	$4, %rsi
	vmovupd	(%r9,%rsi), %xmm1
	vmovupd	%xmm1, (%r9,%rcx)
	vmovupd	%xmm0, (%r9,%rsi)

.Lno_swap:
	movq	%r8, %rcx
	shrq	$1, %rcx
.Lreverse_bits:
	movq	%rdx, %rsi
	andq	%rcx, %rsi
	jz	.Lreverse_flip
	xorq	%rcx, %rdx
	shrq	$1, %rcx
	jmp	.Lreverse_bits
.Lreverse_flip:
	xorq	%rcx, %rdx

	incq	%rax
	cmpq	%r8, %rax
	jb	.Lreverse_loop

	/*
	 * Iterative radix-2 decimation-in-time FFT.
	 *
	 * r12 = half transform size
	 * r14 = twiddle stride in complex numbers
	 * r13 = twiddle stride in bytes
	 * r15 = start of the current block
	 */
	movq	$1, %r12
	movq	%r8, %r14
	shrq	$1, %r14

.Lstage_loop:
	movq	%r14, %r13
	shlq	$4, %r13
	movq	%r9, %r15

.Lblock_loop:
	movq	%r12, %rax
	shlq	$4, %rax
	leaq	(%r15,%rax), %rbx	/* upper half of block */
	movq	%r15, %rdi		/* lower half of block */
	movq	%r10, %rsi		/* current twiddle factor */
	movq	%r12, %rdx		/* butterflies remaining */

.Lbutterfly_loop:
	/* xmm0 = a, xmm1 = b, xmm2 = [wr, wi]. */
	vmovupd	(%rdi), %xmm0
	vmovupd	(%rbx), %xmm1
	vmovupd	(%rsi), %xmm2

	/*
	 * Form b*w without FMA:
	 *   real = br*wr - bi*wi
	 *   imag = br*wi + bi*wr
	 */
	vmovddup	%xmm1, %xmm3		/* [br, br] */
	vunpckhpd	%xmm1, %xmm1, %xmm4	/* [bi, bi] */
	vmulpd		%xmm2, %xmm3, %xmm3
	vpermilpd	$1, %xmm2, %xmm2	/* [wi, wr] */
	vmulpd		%xmm2, %xmm4, %xmm4
	vaddsubpd	%xmm4, %xmm3, %xmm3	/* xmm3 = b*w */

	vmovapd	%xmm0, %xmm5
	vaddpd	%xmm3, %xmm0, %xmm0	/* a + b*w */
	vsubpd	%xmm3, %xmm5, %xmm5	/* a - b*w */
	vmovupd	%xmm0, (%rdi)
	vmovupd	%xmm5, (%rbx)

	addq	$16, %rdi
	addq	$16, %rbx
	addq	%r13, %rsi
	decq	%rdx
	jnz	.Lbutterfly_loop

	/* Advance by 2*half complex numbers. */
	movq	%r12, %rax
	shlq	$5, %rax
	addq	%rax, %r15
	cmpq	%r11, %r15
	jb	.Lblock_loop

	shlq	$1, %r12
	shrq	$1, %r14
	cmpq	%r8, %r12
	jb	.Lstage_loop

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	fft, .-fft

	.section	.note.GNU-stack,"",@progbits

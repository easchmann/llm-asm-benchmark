/*
 * void fft(long n, const double *tw, const double *x, double *y);
 *
 * x86-64, System V AMD64 ABI, GNU assembler, AT&T syntax.
 *
 *   %rdi = n    transform length, power of two, >= 1
 *   %rsi = tw   n/2 complex numbers, tw[m] = exp(-2*pi*i*m/n)
 *   %rdx = x    n complex input numbers, interleaved
 *   %rcx = y    n complex output numbers, interleaved (write only)
 *
 * Algorithm: iterative radix-2 decimation-in-time Cooley-Tukey.
 * First the input is copied into y in bit-reversed order, then every
 * butterfly is performed in place on y, which leaves the result in
 * natural order.
 *
 * One butterfly of a stage of length len pairs
 *      a = y[base + j]
 *      b = y[base + j + len/2]
 * and multiplies b with
 *      w = exp(-2*pi*i*j/len) = tw[j * (n/len)].
 *
 * Registers used for the stage walking (all in bytes):
 *      %rbp = 16*len          block length
 *      %r8  = 16*(len/2)      distance between the two halves
 *      %r9  = 16*(n/len)      twiddle element stride
 *      %r10 = n/len           blocks per stage (also loop termination)
 *      %r11 = len/2           butterflies per block
 * All of them update trivially as len doubles.
 *
 * No function is called from here.
 */

	.text
	.p2align 4
	.globl	fft
	.type	fft, @function
fft:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* xmm15 = [-0.0, +0.0] : sign mask that negates the real part. */
	pcmpeqd	%xmm15, %xmm15
	psllq	$63, %xmm15
	psrldq	$8, %xmm15

	/* ---- n == 1: single complex copy ---- */
	cmpq	$1, %rdi
	jne	.Lrev_copy
	movupd	(%rdx), %xmm0
	movupd	%xmm0, (%rcx)
	jmp	.Ldone

	.p2align 4
	/*
	 * ---- y[k] = x[bitrev(k)] ----
	 * %r10 = j (the bit-reversed source index), %r11 = next store slot.
	 */
.Lrev_copy:
	xorl	%r10d, %r10d
	movq	%rcx, %r11
	movq	%rdi, %r9
	movq	%rdi, %r8
	shrq	%r8			/* %r8 = n/2 : outermost bit mask */

.Lrev_loop:
	leaq	(%r10,%r10), %rax
	movupd	(%rdx,%rax,8), %xmm0
	movupd	%xmm0, (%r11)
	addq	$16, %r11

	/* increment j in bit-reversed order */
	movq	%r8, %rax
.Lrev_carry:
	movq	%r10, %rbx
	andq	%rax, %rbx
	jz	.Lrev_next
	xorq	%rax, %r10		/* clear this bit ... */
	shrq	%rax			/* ... and continue with the next */
	jmp	.Lrev_carry
.Lrev_next:
	xorq	%rax, %r10		/* set the lowest zero bit */
	decq	%r9
	jnz	.Lrev_loop

	/*
	 * ---- stages of length len = 2, 4, ..., n ----
	 */
	movq	$32, %rbp		/* 16*len , len = 2        */
	movq	$16, %r8		/* 16*(len/2), len = 2     */
	movq	%rdi, %r9
	shlq	$3, %r9			/* 16*(n/len) = 8*n        */
	movq	%rdi, %r10
	shrq	%r10			/* n/len = n/2 blocks      */
	movq	$1, %r11		/* len/2 = 1 butterfly     */

	.p2align 4
.Lstage:
	movq	%rcx, %r12		/* start of the current block */
	movq	%r10, %r14		/* blocks left               */

.Lblock:
	leaq	(%r12,%r8), %r15	/* b = upper half          */
	movq	%r12, %rbx		/* a = lower half          */
	movq	%rsi, %r13		/* w = twiddle pointer     */
	movq	%r11, %rax		/* butterflies left        */

	.p2align 4
.Lbutterfly:
	/* load */
	movupd	(%rbx), %xmm0		/* a = [ar, ai]            */
	movupd	(%r15), %xmm1		/* b = [br, bi]            */
	movupd	(%r13), %xmm2		/* w = [wr, wi]            */

	/* t = w * b = [wr*br - wi*bi , wr*bi + wi*br] */
	movapd	%xmm2, %xmm3
	unpcklpd %xmm3, %xmm3		/* [wr, wr]                */
	mulpd	%xmm1, %xmm3		/* [wr*br, wr*bi]          */

	movapd	%xmm2, %xmm4
	unpckhpd %xmm4, %xmm4		/* [wi, wi]                */
	movapd	%xmm1, %xmm5
	shufpd	$1, %xmm5, %xmm5	/* [bi, br]                */
	mulpd	%xmm5, %xmm4		/* [wi*bi, wi*br]          */
	xorpd	%xmm15, %xmm4		/* [-wi*bi, wi*br]         */
	addpd	%xmm4, %xmm3		/* t                       */

	/* butterfly */
	movapd	%xmm0, %xmm6
	addpd	%xmm3, %xmm0		/* a + t                   */
	subpd	%xmm3, %xmm6		/* a - t                   */
	movupd	%xmm0, (%rbx)
	movupd	%xmm6, (%r15)

	addq	$16, %rbx
	addq	$16, %r15
	addq	%r9, %r13		/* next twiddle            */
	decq	%rax
	jnz	.Lbutterfly

	addq	%rbp, %r12		/* first element of the
					   next block              */
	decq	%r14
	jnz	.Lblock

	/* ---- next stage: len doubles ---- */
	addq	%rbp, %rbp		/* block length            */
	addq	%r8, %r8		/* half length             */
	shrq	%r9			/* twiddle stride          */
	addq	%r11, %r11		/* butterflies per block   */
	shrq	%r10			/* blocks per stage        */
	jnz	.Lstage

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

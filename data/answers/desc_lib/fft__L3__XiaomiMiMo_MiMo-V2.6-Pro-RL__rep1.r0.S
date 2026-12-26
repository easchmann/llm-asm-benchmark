/*
 * void fft(long n, const double *tw, const double *x, double *y);
 *
 * x86-64 (System V AMD64 ABI), GNU assembler, AT&T syntax, SSE2 only.
 *
 *   %rdi = n   : transform length, a power of two, >= 1
 *   %rsi = tw  : n/2 complex numbers, tw[m] = exp(-2*pi*i*m/n)
 *   %rdx = x   : n complex numbers, interleaved (2 doubles each)
 *   %rcx = y   : n complex numbers, interleaved; output only
 *
 * Algorithm: iterative radix-2 Cooley-Tukey decimation-in-time.
 * x is copied into y in bit-reversed order; every butterfly is then done
 * in place on y, which leaves the result in natural (non-reversed) order.
 *
 * A butterfly of length 'len' at position j needs the twiddle
 *     exp(-2*pi*i*j/len) = exp(-2*pi*i*(j*n/len)/n) = tw[j*n/len],
 * i.e. within a stage the tw table is walked with stride n/len.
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

	/* xmm15 = [-0.0, +0.0] : sign mask used to subtract the product
	   of the imaginary parts in the lower lane of the complex multiply */
	pcmpeqd	%xmm15, %xmm15
	psllq	$63, %xmm15
	psrldq	$8, %xmm15

	cmpq	$2, %rdi
	jge	.Lbitrev_copy

	/* ---- n == 1 : trivial copy ---- */
	movupd	(%rdx), %xmm0
	movupd	%xmm0, (%rcx)
	jmp	.Lepilogue

.Lbitrev_copy:
	/*
	 * y[k] = x[bitrev(k)] ; the source index j walks in bit-reversed
	 * order, the destination pointer advances linearly.
	 */
	xorl	%r10d, %r10d		/* j = 0                          */
	movq	%rcx, %r11		/* store pointer = y              */
	movq	%rdi, %r9		/* elements still to copy         */
	movq	%rdi, %r8
	shrq	%r8			/* r8 = n/2 = initial mask        */

.Lcopy_loop:
	leaq	(%r10,%r10), %rax	/* rax = 2*j                      */
	movupd	(%rdx,%rax,8), %xmm0	/* x[j]                           */
	movupd	%xmm0, (%r11)		/* y[k]                           */
	addq	$16, %r11

	/* increment j in bit-reversed order */
	movq	%r8, %rax
.Lcarry:
	movq	%r10, %rbx
	andq	%rax, %rbx
	jz	.Lcarry_done
	xorq	%rax, %r10
	shrq	%rax
	jmp	.Lcarry
.Lcarry_done:
	xorq	%rax, %r10		/* j ^= mask                      */

	decq	%r9
	jnz	.Lcopy_loop

	/*
	 * ---- stage of length 2 (its twiddle is always 1) ----
	 * pairs of adjacent elements: y[2k] , y[2k+1]
	 */
	movq	%rcx, %r11
	movq	%rdi, %r9
	shrq	%r9			/* n/2 butterflies                */

.Lstage2:
	movupd	(%r11), %xmm0		/* a                              */
	movupd	16(%r11), %xmm1		/* b                              */
	movapd	%xmm0, %xmm2
	addpd	%xmm1, %xmm0		/* a + b                          */
	subpd	%xmm1, %xmm2		/* a - b                          */
	movupd	%xmm0, (%r11)
	movupd	%xmm2, 16(%r11)
	addq	$32, %r11
	decq	%r9
	jnz	.Lstage2

	/* ---- stages of length 4, 8, ... , n ---- */
	cmpq	$4, %rdi
	jl	.Lepilogue		/* n == 2 is already finished     */

	movq	$4, %rbx		/* len = 4                        */
	movq	%rdi, %r9		/* blocks = n/len = n/4           */
	shrq	%r9
	shrq	%r9
	movq	%rdi, %r15		/* twiddle stride in bytes        */
	shlq	$2, %r15		/* = 16*n/len = 16*n/4            */

.Lstage:
	movq	%rbx, %rbp
	shlq	$3, %rbp		/* 8*len = byte distance between  */
					/* the two halves of a block      */
	movq	%rbx, %r8		/* len/4 loop iterations,         */
	shrq	%r8			/* 2 butterflies per iteration    */
	shrq	%r8

	movq	%r9, %r10		/* block counter                  */
	movq	%rcx, %r12		/* A = beginning of lower half    */

.Lblock:
	leaq	(%r12,%rbp), %r13	/* B = beginning of upper half    */
	movq	%rsi, %r14		/* twiddle pointer                */

.Lbutterfly:
	/* ---------- first butterfly ---------- */
	movupd	(%r12), %xmm0		/* a0 */
	movupd	(%r13), %xmm1		/* b0 */
	movupd	(%r14), %xmm2		/* w0 */

	movapd	%xmm2, %xmm3
	unpcklpd %xmm3, %xmm3		/* [wr, wr]                       */
	mulpd	%xmm1, %xmm3		/* [wr*br, wr*bi]                 */

	movapd	%xmm2, %xmm4
	unpckhpd %xmm4, %xmm4		/* [wi, wi]                       */
	movapd	%xmm1, %xmm5
	shufpd	$1, %xmm5, %xmm5	/* [bi, br]                       */
	mulpd	%xmm5, %xmm4		/* [wi*bi, wi*br]                 */
	xorpd	%xmm15, %xmm4		/* [wi*bi -> -wi*bi, wi*br]       */
	addpd	%xmm4, %xmm3		/* t0 = w0*b0 = [re, im]          */

	/* ---------- second butterfly ---------- */
	movupd	16(%r12), %xmm9		/* a1 */
	movupd	16(%r13), %xmm10	/* b1 */
	movupd	(%r14,%r15), %xmm11	/* w1 (stride apart from w0)      */

	movapd	%xmm11, %xmm12
	unpcklpd %xmm12, %xmm12
	mulpd	%xmm10, %xmm12		/* [wr*br, wr*bi]                 */

	movapd	%xmm11, %xmm13
	unpckhpd %xmm13, %xmm13
	movapd	%xmm10, %xmm14
	shufpd	$1, %xmm14, %xmm14
	mulpd	%xmm14, %xmm13		/* [wi*bi, wi*br]                 */
	xorpd	%xmm15, %xmm13
	addpd	%xmm13, %xmm12		/* t1 = w1*b1 = [re, im]          */

	/* ---------- a + t , a - t ---------- */
	movapd	%xmm0, %xmm6
	addpd	%xmm3, %xmm0		/* a0 + t0 */
	subpd	%xmm3, %xmm6		/* a0 - t0 */
	movapd	%xmm9, %xmm7
	addpd	%xmm12, %xmm9		/* a1 + t1 */
	subpd	%xmm12, %xmm7		/* a1 - t1 */

	movupd	%xmm0, (%r12)
	movupd	%xmm6, (%r13)
	movupd	%xmm9, 16(%r12)
	movupd	%xmm7, 16(%r13)

	addq	$32, %r12
	addq	$32, %r13
	leaq	(%r14,%r15,2), %r14	/* two twiddle steps              */

	decq	%r8
	jnz	.Lbutterfly

	/*
	 * next block of this stage; r12 has already advanced by
	 * 32*(len/4) = 8*len = %rbp, so one more %rbp completes the
	 * 16*len stride between blocks.
	 */
	addq	%rbp, %r12
	decq	%r10
	jnz	.Lblock

	/* next stage */
	addq	%rbx, %rbx		/* len *= 2                       */
	shrq	%r9			/* blocks /= 2                    */
	shrq	%r15			/* twiddle stride /= 2            */
	cmpq	%rdi, %rbx
	jle	.Lstage

.Lepilogue:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	fft, .-fft

	.section	.note.GNU-stack,"",@progbits

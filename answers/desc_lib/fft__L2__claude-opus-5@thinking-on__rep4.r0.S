/* fft.S - radix-2 Cooley-Tukey DIT FFT, x86-64 SysV, AVX
 *
 * void fft(long n, const double *tw, const double *x, double *y)
 *   rdi = n, rsi = tw, rdx = x, rcx = y
 *
 * y_k = sum_j x_j * omega^(j*k),  omega = exp(-2*pi*i/n)
 * tw_m = omega^m for 0 <= m < n/2
 *
 * Algorithm:
 *   1) copy x into y in bit-reversed order
 *   2) in-place butterfly stages on y, len = 2,4,...,n
 *      stage "len" needs omega_len^j = omega^(j*(n/len)) = tw[j*(n/len)]
 */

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

	movq	%rdi, %r8		/* r8  = n                    */
	xorl	%r9d, %r9d		/* r9  = j (bit-reversed idx) */
	xorl	%r10d, %r10d		/* r10 = i                    */
	movq	%rdx, %r11		/* r11 = running x pointer     */

/* ---- bit-reversed copy: y[rev(i)] = x[i] ---------------------------- */
.Lbrev:
	movq	%r9, %rbx
	shlq	$4, %rbx		/* 16*j */
	vmovupd	(%r11), %xmm0		/* x[i] (re,im) */
	vmovupd	%xmm0, (%rcx,%rbx)
	addq	$16, %r11
	incq	%r10
	cmpq	%r8, %r10
	jae	.Lbrev_done
	movq	%r8, %rax
	shrq	$1, %rax		/* bit = n>>1 */
.Lbrev_lp:
	testq	%rax, %r9
	jz	.Lbrev_or
	xorq	%rax, %r9
	shrq	$1, %rax
	jmp	.Lbrev_lp
.Lbrev_or:
	orq	%rax, %r9
	jmp	.Lbrev
.Lbrev_done:
	cmpq	$1, %r8
	jbe	.Ldone			/* n == 1: plain copy done */

/* ---- stage len = 2 (twiddle is exactly 1) --------------------------- */
	movq	%r8, %r11
	shlq	$4, %r11
	addq	%rcx, %r11		/* r11 = y + 16*n  (end)   */
	movq	%rcx, %rax		/* rax = cursor            */
.Ls1:
	vmovupd	(%rax), %xmm0		/* a */
	vmovupd	16(%rax), %xmm1		/* b */
	vaddpd	%xmm1, %xmm0, %xmm2	/* a+b */
	vsubpd	%xmm1, %xmm0, %xmm3	/* a-b */
	vmovupd	%xmm2, (%rax)
	vmovupd	%xmm3, 16(%rax)
	addq	$32, %rax
	cmpq	%r11, %rax
	jb	.Ls1

	cmpq	$4, %r8
	jb	.Ldone			/* n == 2: finished */

/* ---- stages len = 4 .. n ------------------------------------------- */
	movq	%r8, %r15
	shlq	$2, %r15		/* r15 = 16*(n/4) = twiddle byte step */
	movq	$4, %r12		/* r12 = len */
.Lstage:
	cmpq	%r8, %r12
	ja	.Ldone
	movq	%r12, %r13
	shlq	$3, %r13		/* r13 = 16*half = 8*len  */
	movq	%r12, %r14
	shlq	$4, %r14		/* r14 = 16*len (block size) */
	movq	%rcx, %rbx		/* rbx = block base */
	movq	%r8, %rbp
	shlq	$4, %rbp
	addq	%rcx, %rbp		/* rbp = y + 16*n */
.Lblock:
	movq	%rbx, %r10		/* a pointer */
	leaq	(%rbx,%r13), %r9	/* b pointer = a + 16*half */
	movq	%rsi, %r11		/* twiddle pointer */
	movq	%r13, %rax		/* bytes left (multiple of 32) */
.Linner:
	/* load two twiddles: w0 = tw[j*stride], w1 = tw[(j+1)*stride] */
	vmovupd	(%r11), %xmm2
	vinsertf128 $1, (%r11,%r15), %ymm2, %ymm2	/* [w0r,w0i,w1r,w1i] */
	vmovddup %ymm2, %ymm3		/* [w0r,w0r,w1r,w1r] */
	vunpckhpd %ymm2, %ymm2, %ymm4	/* [w0i,w0i,w1i,w1i] */

	vmovupd	(%r9), %ymm5		/* b = [br0,bi0,br1,bi1] */
	vshufpd	$5, %ymm5, %ymm5, %ymm6	/* [bi0,br0,bi1,br1]     */
	vmulpd	%ymm3, %ymm5, %ymm5	/* [br*wr, bi*wr, ...]   */
	vmulpd	%ymm4, %ymm6, %ymm6	/* [bi*wi, br*wi, ...]   */
	vaddsubpd %ymm6, %ymm5, %ymm7	/* v = [br*wr-bi*wi, bi*wr+br*wi, ...] */

	vmovupd	(%r10), %ymm0		/* u = a */
	vaddpd	%ymm7, %ymm0, %ymm1	/* u + v */
	vsubpd	%ymm7, %ymm0, %ymm0	/* u - v */
	vmovupd	%ymm1, (%r10)
	vmovupd	%ymm0, (%r9)

	addq	$32, %r10
	addq	$32, %r9
	leaq	(%r11,%r15,2), %r11	/* advance twiddles by 2*stride */
	subq	$32, %rax
	jnz	.Linner

	addq	%r14, %rbx
	cmpq	%rbp, %rbx
	jb	.Lblock

	shrq	$1, %r15		/* stride halves           */
	shlq	$1, %r12		/* len doubles             */
	jmp	.Lstage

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

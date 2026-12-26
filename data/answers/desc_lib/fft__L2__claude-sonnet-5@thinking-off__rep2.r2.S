/*
 * void fft(long n, const double *tw, const double *x, double *y)
 *
 * Recursive radix-2 decimation-in-time FFT.
 */

	.text
	.globl	fft
	.type	fft, @function

/*
 * fft_rec(n, tw, stride, x, xstride, y)
 *   n      : rdi
 *   tw     : rsi
 *   stride : rdx
 *   x      : rcx
 *   xstride: r8
 *   y      : r9
 */
	.type	fft_rec, @function
fft_rec:
	cmpq	$1, %rdi
	jne	.Lrec_general

	movupd	(%rcx), %xmm0
	movupd	%xmm0, (%r9)
	ret

.Lrec_general:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%rbp
	subq	$8, %rsp       /* keep stack 16-byte aligned (6 pushes + this = 56, need +8) */

	/* keep original args in callee-saved regs */
	movq	%rdi, %rbx     /* n */
	movq	%rsi, %r12     /* tw */
	movq	%rdx, %r13     /* stride */
	movq	%rcx, %r14     /* x */
	movq	%r8,  %r15     /* xstride */
	movq	%r9,  %rbp     /* y */

	movq	%rbx, %rax
	sarq	$1, %rax       /* half = n/2 */
	movq	%rax, %rdi     /* save half across calls in... need another reg */

	/* We don't have a free callee-saved register left, so stash half on stack. */
	movq	%rax, (%rsp)

	/* Recurse for even part: fft_rec(half, tw, stride*2, x, xstride*2, y) */
	movq	%rax, %rdi
	movq	%r12, %rsi
	movq	%r13, %rdx
	addq	%rdx, %rdx     /* stride*2 */
	movq	%r14, %rcx     /* x (even starts at x) */
	movq	%r15, %r8
	addq	%r8, %r8       /* xstride*2 */
	movq	%rbp, %r9      /* y (even goes to y[0..half)) */
	call	fft_rec

	/* reload half (rax may have been clobbered) */
	movq	(%rsp), %rax

	/* Recurse for odd part: fft_rec(half, tw, stride*2, x+xstride*16, xstride*2, y+half*16) */
	movq	%rax, %rdi             /* half */
	movq	%r12, %rsi             /* tw */
	movq	%r13, %rdx
	addq	%rdx, %rdx              /* stride*2 */
	movq	%r15, %r10
	shlq	$4, %r10                /* xstride*16 */
	leaq	(%r14, %r10), %rcx       /* x + xstride*16 */
	movq	%r15, %r8
	addq	%r8, %r8                /* xstride*2 */
	movq	%rax, %r11
	shlq	$4, %r11
	leaq	(%rbp, %r11), %r9        /* y + half*16 */
	call	fft_rec

	/* reload half again */
	movq	(%rsp), %rax

	/* Combine step:
	 * for k in [0, half):
	 *   t = tw[stride*k] * y[half + k]
	 *   E = y[k]
	 *   y[k]      = E + t
	 *   y[half+k] = E - t
	 */
	movq	%r13, %r9
	shlq	$4, %r9          /* step_bytes = stride*16 */

	movq	%r12, %r10       /* current tw pointer, starts at tw+0 */

	movq	%rbp, %r11       /* pointer to y[k] */
	movq	%rax, %r14
	shlq	$4, %r14
	leaq	(%rbp, %r14), %r14   /* y + half*16 : pointer to y[half+k] */

	movq	%rax, %rcx       /* loop counter = half */
	testq	%rcx, %rcx
	jz	.Lcombine_done

.Lcombine_loop:
	movsd	(%r10), %xmm0        /* tw_re */
	movsd	8(%r10), %xmm1       /* tw_im */

	movsd	(%r14), %xmm2        /* O_re */
	movsd	8(%r14), %xmm3       /* O_im */

	movapd	%xmm0, %xmm4
	mulsd	%xmm2, %xmm4         /* tw_re*O_re */
	movapd	%xmm1, %xmm5
	mulsd	%xmm3, %xmm5         /* tw_im*O_im */
	subsd	%xmm5, %xmm4         /* t_re */

	movapd	%xmm0, %xmm6
	mulsd	%xmm3, %xmm6         /* tw_re*O_im */
	movapd	%xmm1, %xmm7
	mulsd	%xmm2, %xmm7         /* tw_im*O_re */
	addsd	%xmm7, %xmm6         /* t_im */

	movsd	(%r11), %xmm0        /* E_re */
	movsd	8(%r11), %xmm1       /* E_im */

	movapd	%xmm0, %xmm2
	addsd	%xmm4, %xmm2         /* re */
	movapd	%xmm1, %xmm3
	addsd	%xmm6, %xmm3         /* im */
	movsd	%xmm2, (%r11)
	movsd	%xmm3, 8(%r11)

	movapd	%xmm0, %xmm2
	subsd	%xmm4, %xmm2         /* re */
	movapd	%xmm1, %xmm3
	subsd	%xmm6, %xmm3         /* im */
	movsd	%xmm2, (%r14)
	movsd	%xmm3, 8(%r14)

	addq	$16, %r11
	addq	$16, %r14
	addq	%r9, %r10

	decq	%rcx
	jnz	.Lcombine_loop

.Lcombine_done:
	addq	$8, %rsp
	popq	%rbp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	fft_rec, . - fft_rec

/*
 * void fft(long n, const double *tw, const double *x, double *y)
 *
 * Top-level entry: calls fft_rec(n, tw, 1, x, 1, y)
 */
fft:
	/* fft's args:  rdi=n, rsi=tw, rdx=x, rcx=y
	 * fft_rec args: rdi=n, rsi=tw, rdx=stride, rcx=x, r8=xstride, r9=y
	 */
	movq	%rcx, %r9       /* y */
	movq	%rdx, %rcx      /* x */
	movq	$1, %rdx        /* stride = 1 */
	movq	$1, %r8         /* xstride = 1 */
	/* rdi = n already correct, rsi = tw already correct */
	jmp	fft_rec

	.size	fft, . - fft

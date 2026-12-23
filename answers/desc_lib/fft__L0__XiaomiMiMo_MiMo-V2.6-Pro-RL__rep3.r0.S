/*  x86-64 (AVX) radix-2 Cooley-Tukey FFT.
 *
 *  void fft(long n, const double *tw, const double *x, double *y);
 *
 *  SysV AMD64 ABI:  rdi = n, rsi = tw, rdx = x, rcx = y
 *  complex data is interleaved (re, im), i.e. 2*n doubles per array.
 */

	.text
	.p2align 4
	.globl	fft
	.type	fft, @function
fft:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* r12 = y + 16*n : one past the last complex value (byte address) */
	movq	%rdi, %r12
	shlq	$4, %r12
	addq	%rcx, %r12

	/* ------------------------------------------------------------------
	   bit reversed copy:  y[2*r] = x[2*i],  r = bitreverse(i)

	   The reversed counter r is advanced in bit-reversed order, which
	   costs O(1) on average instead of O(bits).
	   ------------------------------------------------------------------ */
	movq	%rdx, %r10		/* walking pointer into x */
	movq	%rcx, %r11		/* walking pointer into y */
	xorl	%eax, %eax		/* i = 0 */
	xorl	%r8d, %r8d		/* r = 0 */
.Lrev:
	vmovupd	(%r10), %xmm0		/* x[2*i], x[2*i+1] */
	vmovupd	%xmm0, (%r11)		/* y[2*r], y[2*r+1] */
	addq	$16, %r10
	addq	$1, %rax
	cmpq	%rdi, %rax
	jae	.Lrevdone

	movq	%rdi, %r9
	shrq	$1, %r9			/* r9 = n/2 : highest bit of r */
.Lrevinc:
	testq	%r9, %r8
	jz	.Lrevset
	xorq	%r9, %r8		/* clear that bit */
	shrq	$1, %r9
	jmp	.Lrevinc
.Lrevset:
	orq	%r9, %r8		/* set the new bit (0 when wrapping) */
	movq	%r8, %rdx
	shlq	$4, %rdx
	leaq	(%rcx, %rdx), %r11	/* yp = y + 16*r */
	jmp	.Lrev
.Lrevdone:

	/* ------------------------------------------------------------------
	   first butterfly stage: len = 2, half = 1, w = tw[0] + i*tw[1]
	   (every butterfly of this stage uses the same twiddle factor)
	   ------------------------------------------------------------------ */
	cmpq	$1, %rdi
	jbe	.Lret			/* n == 1: only the copy was needed */

	vmovupd	(%rsi), %xmm5		/* w = (wr, wi) */
	movq	%rcx, %r10		/* a pointer */
.Lb2:
	vmovupd	(%r10), %xmm0		/* a */
	vmovupd	16(%r10), %xmm1		/* b */
	vpermilpd $1, %xmm1, %xmm2	/* (b.im, b.re) */
	vmulpd	%xmm1, %xmm5, %xmm3	/* A = (wr*b.re, wi*b.im) */
	vmulpd	%xmm2, %xmm5, %xmm4	/* B = (wr*b.im, wi*b.re) */
	vunpcklpd %xmm4, %xmm3, %xmm6	/* U = (A0, B0) */
	vunpckhpd %xmm4, %xmm3, %xmm7	/* V = (A1, B1) */
	vaddsubpd %xmm7, %xmm6, %xmm2	/* t = (A0-A1, B0+B1) = (tr, ti) */
	vaddpd	%xmm2, %xmm0, %xmm6	/* a + t */
	vsubpd	%xmm2, %xmm0, %xmm7	/* a - t */
	vmovupd	%xmm6, (%r10)
	vmovupd	%xmm7, 16(%r10)
	addq	$32, %r10
	cmpq	%r12, %r10
	jne	.Lb2

	/* ------------------------------------------------------------------
	   remaining stages:  half = len/2 >= 2,  step = n/len
	   Two butterflies are done at once with a 256-bit vector;
	   the two complex values a[j], a[j+1] (resp. b[j], b[j+1]) are
	   contiguous in memory, the two twiddle factors sit at a stride
	   of 16*step bytes in tw.

	   registers:
	     r8  = half                r13 = 16*step (bytes)
	     r14 = 16*half (bytes)     r15 = n/2     (max half)
	     r10 = a pointer  r11 = b pointer  rax = twiddle pointer
	   ------------------------------------------------------------------ */
	movq	%rdi, %r15
	shrq	$1, %r15		/* r15 = n/2 */
	movq	$2, %r8			/* half = 2  (len = 4) */
	movq	%rdi, %r13
	shlq	$3, %r13
	shrq	$1, %r13		/* r13 = 4n = 16*(n/4) */
	jmp	.Lcond

.Lwarm:
	shlq	$1, %r8			/* half *= 2   -> len *= 2 */
	shrq	$1, %r13		/* 16*step /= 2 -> step /= 2 */
.Lcond:
	cmpq	%r15, %r8
	ja	.Lret			/* len > n : finished */

	movq	%r8, %r14
	shlq	$4, %r14		/* r14 = 16*half : distance a..b and half the block height */

	movq	%rcx, %r10		/* a pointer = y + 16*s */
.Lblk:
	leaq	(%r10, %r14), %r11	/* b pointer = a + 16*half */
	movq	%rsi, %rax		/* twiddle pointer, restarts at tw for each block */
	movq	%r8, %rbx
	shrq	$1, %rbx		/* half/2 vector iterations (2 butterflies each) */
.Lpr:
	vmovupd	(%r10), %ymm0		/* a[j], a[j+1] */
	vmovupd	(%r11), %ymm1		/* b[j], b[j+1] */
	vmovupd	(%rax), %xmm2		/* wr_j , wi_j */
	vmovupd	(%rax, %r13), %xmm3	/* wr_j+1, wi_j+1 */
	vinsertf128 $1, %xmm3, %ymm2, %ymm2	/* w = (wr_j,wi_j,wr_j+1,wi_j+1) */

	vpermilpd $5, %ymm1, %ymm3	/* (b.im, b.re) per complex */
	vmulpd	%ymm1, %ymm2, %ymm4	/* A = w * b          = (wr*br, wi*bi, ...) */
	vmulpd	%ymm3, %ymm2, %ymm5	/* B = w * swap(b)    = (wr*bi, wi*br, ...) */
	vunpcklpd %ymm5, %ymm4, %ymm6	/* U = (A0, B0, A2, B2) */
	vunpckhpd %ymm5, %ymm4, %ymm7	/* V = (A1, B1, A3, B3) */
	vaddsubpd %ymm7, %ymm6, %ymm3	/* t = (A0-A1, B0+B1, A2-A3, B2+B3) = (tr,ti,..) */

	vaddpd	%ymm3, %ymm0, %ymm6	/* a + t */
	vsubpd	%ymm3, %ymm0, %ymm7	/* a - t */
	vmovupd	%ymm6, (%r10)
	vmovupd	%ymm7, (%r11)

	addq	$32, %r10		/* next two complex values of a */
	addq	$32, %r11
	leaq	(%rax, %r13, 2), %rax	/* twiddle pointer += 2*(16*step) */
	decq	%rbx
	jnz	.Lpr

	addq	%r14, %r10		/* next block (len complex values) */
	cmpq	%r12, %r10
	jne	.Lblk
	jmp	.Lwarm

.Lret:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	fft, .-fft
	.section	.note.GNU-stack,"",@progbits

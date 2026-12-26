/*
 *  void fft(long n, const double *tw, const double *x, double *y)
 *
 *  n  (%rdi) : number of complex points (power of two, >= 1)
 *  tw (%rsi) : n/2 complex roots   tw[m] = omega^m,  omega = exp(-2*pi*i/n)
 *  x  (%rdx) : input  (2*n doubles, interleaved re,im)
 *  y  (%rcx) : output (2*n doubles, interleaved re,im)
 *
 *  Algorithm: iterative radix-2 decimation-in-time Cooley-Tukey
 *
 *    1. copy x -> y in bit reversed order
 *    2. for len = 2, 4, 8, ..., n:  butterfly stages of length len
 *
 *  Inside a length-len stage the twiddle used at position j is
 *      omega_len^j = omega_n^(j*n/len) = tw[j * (n/len)]        (j < len/2)
 *  which always falls inside the n/2 entry table.
 *
 *  Register map
 *    %rdi  n                      %rsi  tw
 *    %rcx  y                      %rbx  8*len        (bytes)
 *    %r12  8*n        (bytes)     %r13  16*n/len     (bytes, twiddle stride)
 *    %r14  y + 16*n   (bytes)     %r15  block pointer
 *    %r8,%r9,%r10,%rax, %ymm0..%ymm7 scratch
 *
 *  The vector core handles 2 complex points per iteration using AVX.
 */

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
	 * 1.  y[bitrev(i)] = x[i]      (complex element size is 16 bytes)
	 *     %r8 holds 2*bitrev, so the store displacement is 8*%r8 = 16*bitrev.
	 *     The reversed counter is kept in its doubled form as well, so the
	 *     running mask starts at n (= 2*(n/2)) and always matches %r8.
	 */
	movq	%rdi, %rax		/* remaining elements          */
	xorl	%r8d, %r8d		/* 2*bitrev = 0                */
	movq	%rdx, %r10		/* read pointer, walks x       */
.Lcopy:
	vmovupd	(%r10), %xmm0
	vmovupd	%xmm0, (%rcx,%r8,8)
	addq	$16, %r10
	decq	%rax
	jz	.Lcopy_done
	movq	%rdi, %r9		/* 2*mask = n                  */
.Lcarry:
	testq	%r8, %r9
	jz	.Lcarried
	xorq	%r9, %r8
	shrq	%r9
	jmp	.Lcarry
.Lcarried:
	xorq	%r9, %r8
	jmp	.Lcopy
.Lcopy_done:

	cmpq	$2, %rdi
	jb	.Ldone			/* n == 1: the copy was all    */

	movq	%rdi, %r14
	shlq	$4, %r14
	addq	%rcx, %r14		/* r14 = y + 16*n (end)        */

	/*
	 * 2. first stage, len == 2.  The twiddle is always 1, so
	 *    [u|v] -> [u+v | u-v].  One 32-bit... one 32-byte load contains
	 *    both members of a 2-point group.
	 */
	movq	%rcx, %r8
.Lstage2:
	vmovupd	 (%r8), %ymm3			/* ymm3 = [ u | v ]        */
	vperm2f128 $1, %ymm3, %ymm3, %ymm4	/* ymm4 = [ v | u ]        */
	vaddpd	%ymm4, %ymm3, %ymm5		/* ymm5 = [u+v | v+u]      */
	vsubpd	%ymm3, %ymm4, %ymm6		/* ymm6 = [v-u | u-v]      */
	vblendpd $12, %ymm6, %ymm5, %ymm7	/* ymm7 = [u+v | u-v]      */
	vmovupd	%ymm7, (%r8)
	addq	$32, %r8
	cmpq	%r14, %r8
	jb	.Lstage2

	/*
	 * 3. remaining stages, len = 4, 8, ..., n.
	 *    %rbx = 8*len (bytes) = 16*len/2 = size of one half of a block
	 *                 = number of bytes of one block half, i.e. the
	 *                   distance between the two halves of a block,
	 *                   and the byte length of the inner butterfly loop.
	 *    %r13 = 16*n/len = byte distance between consecutive twiddles
	 *    %r12 = 8*n = value %rbx reaches when len == n
	 */
	movq	%rdi, %r13
	shlq	$2, %r13		/* 16*n/len with len = 4       */
	movq	%rdi, %r12
	shlq	$3, %r12		/* 8*n                         */
	movq	$32, %rbx		/* 8*len with len = 4          */
	cmpq	%r12, %rbx
	ja	.Ldone			/* n == 2: only stage 2 needed */

	.p2align 4
.Lstages:
	movq	%rcx, %r15		/* block pointer               */
.Lblocks:
	movq	%r15, %r8		/* low half of the block       */
	leaq	(%r15,%rbx,1), %r9	/* high half of the block      */
	movq	%rsi, %r10		/* twiddle pointer, j = 0      */
	movq	%rbx, %rax
	shrq	$5, %rax		/* 2 complex per iteration     */

	.p2align 4
.Lbutterfly:
	/* w0 = tw[j*s], w1 = tw[(j+1)*s]                                  */
	vmovupd	(%r10), %xmm0			/* [w0r w0i]               */
	vmovupd	(%r10,%r13), %xmm2		/* [w1r w1i]               */
	vinsertf128 $1, %xmm2, %ymm0, %ymm0	/* [w0r w0i w1r w1i]       */
	vmovupd	(%r8), %ymm3			/* u0,u1 = [ur ui ur ui]   */
	vmovupd	(%r9), %ymm4			/* v0,v1                   */
	vpermilpd $0, %ymm0, %ymm1		/* [w0r w0r w1r w1r]       */
	vpermilpd $15, %ymm0, %ymm2		/* [w0i w0i w1i w1i]       */
	vmulpd	%ymm1, %ymm4, %ymm5		/* P = v * w.re            */
	vmulpd	%ymm2, %ymm4, %ymm6		/* Q = v * w.im            */
	vpermilpd $5, %ymm6, %ymm6		/* swap inside each pair    */
	vaddsubpd %ymm6, %ymm5, %ymm7		/* t = w*v (complex)       */
	vaddpd	%ymm7, %ymm3, %ymm0
	vmovupd	%ymm0, (%r8)			/* u + t                   */
	vsubpd	%ymm7, %ymm3, %ymm0
	vmovupd	%ymm0, (%r9)			/* u - t                   */
	addq	$32, %r8
	addq	$32, %r9
	leaq	(%r10,%r13,2), %r10		/* j += 2                  */
	decq	%rax
	jnz	.Lbutterfly

	leaq	(%r15,%rbx,2), %r15		/* next block: 16*len bytes */
	cmpq	%r14, %r15
	jb	.Lblocks

	shlq	%rbx				/* len  *= 2               */
	shrq	%r13				/* stride /= 2             */
	cmpq	%r12, %rbx
	jbe	.Lstages			/* 8*len <= 8*n            */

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

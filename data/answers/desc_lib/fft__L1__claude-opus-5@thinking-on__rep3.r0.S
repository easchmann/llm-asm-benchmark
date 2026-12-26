/* call-id: 636128
 *
 * void fft(long n, const double *tw, const double *x, double *y)
 *
 *   n   -> %rdi      tw -> %rsi      x -> %rdx      y -> %rcx
 *
 * Radix-2 Cooley-Tukey, decimation in time:
 *   1) y[rev(j)] = x[j]            (bit-reversal permutation copy)
 *   2) for len = 2,4,...,n:  in-place butterflies on y
 *        h = len/2, stride = n/len
 *        a = y[i+r], b = y[i+r+h], w = tw[r*stride]
 *        y[i+r] = a + w*b ,  y[i+r+h] = a - w*b
 *
 *   The "w(m) = -tw[m-n/2]" half of the kernel is exactly the minus sign
 *   of the butterfly, so only tw[0 .. n/2-1] is ever read.
 *   The len==2 stage uses w = 1 implicitly.
 *
 * SSE2 / AVX / AVX2 only (no FMA, no AVX-512).  No calls, no data section.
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

	movq	%rdi, %r11
	shlq	$4, %r11		/* r11 = n*16 = total bytes of y  */

	cmpq	$1, %rdi
	jne	.Lgen

/* ---------------- n == 1 : y[0] = x[0] ---------------- */
	movupd	(%rdx), %xmm0
	movupd	%xmm0, (%rcx)
	jmp	.Lret

/* ---------------- bit-reversal permutation copy ---------------- */
.Lgen:
	xorq	%rax, %rax		/* j, in bytes (16 per complex)   */
	xorq	%r8, %r8		/* rev(j), in bytes               */
	movq	%rdi, %r9
	shlq	$3, %r9			/* top mask = (n/2)*16 = n*8      */
.Lrev:
	movupd	(%rdx,%rax), %xmm0	/* x[j]  (re,im)                  */
	movupd	%xmm0, (%rcx,%r8)	/* y[rev(j)]                      */

	movq	%r9, %r10		/* reversed-order increment       */
.Lrevi:
	testq	%r10, %r8
	jz	.Lrevd
	xorq	%r10, %r8
	shrq	$1, %r10
	jmp	.Lrevi
.Lrevd:
	orq	%r10, %r8

	addq	$16, %rax
	cmpq	%r11, %rax
	jb	.Lrev

/* ---------------- stage len = 2 (twiddle == 1) ---------------- */
	cmpq	$2, %rdi
	je	.Lst1_single

	/* n >= 4 : two butterflies (4 complex = 64 bytes) per iteration */
	xorq	%rax, %rax
.Lst1:
	vmovupd	(%rcx,%rax), %ymm0		/* [a0 , b0]           */
	vmovupd	32(%rcx,%rax), %ymm1		/* [a1 , b1]           */
	vperm2f128 $0x20, %ymm1, %ymm0, %ymm2	/* [a0 , a1]           */
	vperm2f128 $0x31, %ymm1, %ymm0, %ymm3	/* [b0 , b1]           */
	vaddpd	%ymm3, %ymm2, %ymm4		/* [a0+b0 , a1+b1]     */
	vsubpd	%ymm3, %ymm2, %ymm5		/* [a0-b0 , a1-b1]     */
	vperm2f128 $0x20, %ymm5, %ymm4, %ymm0	/* [a0+b0 , a0-b0]     */
	vperm2f128 $0x31, %ymm5, %ymm4, %ymm1	/* [a1+b1 , a1-b1]     */
	vmovupd	%ymm0, (%rcx,%rax)
	vmovupd	%ymm1, 32(%rcx,%rax)
	addq	$64, %rax
	cmpq	%r11, %rax
	jb	.Lst1

	/* ---- remaining stages: len = 4 .. n ---- */
	movq	$64, %rbx		/* rbx = len*16                   */
	movq	%rdi, %r13
	shlq	$2, %r13		/* r13 = (n/len)*16 = n*4         */

.Lstage:
	cmpq	%r11, %rbx
	ja	.Lret
	movq	%rbx, %r14
	shrq	$1, %r14		/* r14 = h*16 (half block, bytes) */
	xorq	%rax, %rax		/* block offset i, bytes          */
.Lgroup:
	leaq	(%rcx,%rax), %rbp	/* &y[i]                          */
	leaq	(%rbp,%r14), %r15	/* &y[i+h]                        */
	movq	%rsi, %r9		/* twiddle cursor                 */
	xorq	%r10, %r10		/* r, bytes                       */
.Linner:
	vmovupd	(%rbp,%r10), %ymm0		/* A = [a(r) , a(r+1)]         */
	vmovupd	(%r15,%r10), %ymm1		/* B = [b(r) , b(r+1)]         */

	vmovupd	(%r9), %xmm2			/* w(r)                        */
	vinsertf128 $1, (%r9,%r13), %ymm2, %ymm2 /* [w(r) , w(r+1)]        */
	vmovddup %ymm2, %ymm3			/* [wr,wr , wr',wr']           */
	vshufpd	$0x0f, %ymm2, %ymm2, %ymm4	/* [wi,wi , wi',wi']           */

	vmulpd	%ymm3, %ymm1, %ymm5		/* [br*wr , bi*wr]             */
	vshufpd	$0x05, %ymm1, %ymm1, %ymm6	/* [bi , br]                   */
	vmulpd	%ymm4, %ymm6, %ymm6		/* [bi*wi , br*wi]             */
	vaddsubpd %ymm6, %ymm5, %ymm7		/* t = w*b                     */

	vaddpd	%ymm7, %ymm0, %ymm8		/* a + t                       */
	vsubpd	%ymm7, %ymm0, %ymm9		/* a - t                       */
	vmovupd	%ymm8, (%rbp,%r10)
	vmovupd	%ymm9, (%r15,%r10)

	addq	$32, %r10
	leaq	(%r9,%r13,2), %r9
	cmpq	%r14, %r10
	jb	.Linner

	addq	%rbx, %rax
	cmpq	%r11, %rax
	jb	.Lgroup

	shlq	$1, %rbx		/* len *= 2                       */
	shrq	$1, %r13		/* stride /= 2                    */
	jmp	.Lstage

/* ---------------- n == 2 : one butterfly, done ---------------- */
.Lst1_single:
	movupd	(%rcx), %xmm0
	movupd	16(%rcx), %xmm1
	movapd	%xmm0, %xmm2
	addpd	%xmm1, %xmm0
	subpd	%xmm1, %xmm2
	movupd	%xmm0, (%rcx)
	movupd	%xmm2, 16(%rcx)

.Lret:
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

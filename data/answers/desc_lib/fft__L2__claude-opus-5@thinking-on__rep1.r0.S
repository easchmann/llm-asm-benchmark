/* call-id: 988364 */
/* void fft(long n, const double *tw, const double *x, double *y)
 *
 * Radix-2 Cooley-Tukey (decimation in time).
 *   - pass 1: bit-reversal permutation of x into y, fused with the
 *             first butterfly stage (h = 1, trivial twiddle)
 *   - pass 2: stages h = 2, 4, ..., n/2 done in place in y.
 *             twiddle for index j of a stage with half-size h is
 *             tw[j * (n/(2h))].
 *
 * Arguments: rdi = n, rsi = tw, rdx = x, rcx = y
 */

	.text
	.globl	fft
	.type	fft, @function
fft:
	/* ---------------- n == 1 : plain copy ---------------- */
	cmpq	$1, %rdi
	jne	.Lne1
	vmovupd	(%rdx), %xmm0
	vmovupd	%xmm0, (%rcx)
	ret

.Lne1:
	/* ---------------- n == 2 : single butterfly ---------------- */
	cmpq	$2, %rdi
	jne	.Lgen
	vmovupd	(%rdx), %xmm0		/* x0 */
	vmovupd	16(%rdx), %xmm1		/* x1 */
	vaddpd	%xmm1, %xmm0, %xmm2
	vsubpd	%xmm1, %xmm0, %xmm3
	vmovupd	%xmm2, (%rcx)
	vmovupd	%xmm3, 16(%rcx)
	ret

	/* ---------------- general case, n >= 4 ---------------- */
.Lgen:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

/*
 * Pass 1 : y[2m]   = x[r] + x[r + n/2]
 *          y[2m+1] = x[r] - x[r + n/2]
 * for m = 0 .. n/2-1, where r = bitreverse_{log2(n)-1}(m).
 * r is maintained incrementally as a byte offset (16 bytes per complex).
 */
	movq	%rdi, %r8		/* r8  = n*8  = byte offset of x's 2nd half */
	shlq	$3, %r8
	movq	%rdi, %r10		/* r10 = n*4  = initial "k" of reversed counter */
	shlq	$2, %r10
	xorl	%r9d, %r9d		/* r9  = r (byte offset), starts at 0 */
	movq	%rcx, %r11		/* r11 = y write pointer */
	movq	%rdi, %rbx		/* rbx = loop counter = n/2 */
	shrq	$1, %rbx

.Lp1:
	leaq	(%rdx,%r9), %rax
	vmovupd	(%rax), %xmm0		/* a = x[r]        */
	vmovupd	(%rax,%r8), %xmm1	/* b = x[r + n/2]  */
	vaddpd	%xmm1, %xmm0, %xmm2
	vsubpd	%xmm1, %xmm0, %xmm3
	vmovupd	%xmm2, (%r11)
	vmovupd	%xmm3, 16(%r11)
	addq	$32, %r11
	/* reversed-counter increment: k = n*4;
	   while (k <= r) { r -= k; k >>= 1; }  r += k;   */
	movq	%r10, %rax
.Lp1r:
	cmpq	%rax, %r9
	jb	.Lp1d
	subq	%rax, %r9
	shrq	$1, %rax
	jmp	.Lp1r
.Lp1d:
	addq	%rax, %r9
	decq	%rbx
	jnz	.Lp1

/*
 * Pass 2 : stages.
 *   r12 = nb    = n*16                (total byte size of y)
 *   r13 = hb    = h*16                (byte size of a half block)
 *   r14 = stepb = (n/(2h))*16         (twiddle byte stride per j)
 *   r15 = blockb= 2*hb
 *   rbp = ib    = current block offset
 */
	movq	%rdi, %r12
	shlq	$4, %r12		/* nb = n*16 */
	movq	$32, %r13		/* hb = 32  (h = 2) */
	movq	%rdi, %r14
	shlq	$2, %r14		/* stepb = n*4  (= (n/4)*16) */

.Lstage:
	cmpq	%r12, %r13		/* while (hb < nb) */
	jae	.Ldone
	leaq	(%r13,%r13), %r15	/* blockb = 2*hb */
	xorl	%ebp, %ebp		/* ib = 0 */

.Lblock:
	leaq	(%rcx,%rbp), %rax	/* A ptr = y + ib        */
	leaq	(%rax,%r13), %rbx	/* B ptr = y + ib + hb   */
	movq	%rsi, %r8		/* tp = tw               */
	movq	%r13, %r9		/* bytes left in j loop  */
	cmpq	$64, %r13
	jb	.Linner2

	/* --- 4 complex numbers (2 x ymm) per iteration --- */
.Linner4:
	vmovupd	(%rax), %ymm0		/* a0,a1 */
	vmovupd	32(%rax), %ymm8		/* a2,a3 */
	vmovupd	(%rbx), %ymm1		/* b0,b1 */
	vmovupd	32(%rbx), %ymm9		/* b2,b3 */

	leaq	(%r8,%r14,2), %r10
	vmovupd	(%r8), %xmm2
	vinsertf128 $1, (%r8,%r14), %ymm2, %ymm2	/* w0,w1 */
	vmovupd	(%r10), %xmm10
	vinsertf128 $1, (%r10,%r14), %ymm10, %ymm10	/* w2,w3 */

	vmovddup %ymm2, %ymm3		/* [wr,wr,wr,wr] */
	vmovddup %ymm10, %ymm11
	vshufpd	$15, %ymm2, %ymm2, %ymm4	/* [wi,wi,wi,wi] */
	vshufpd	$15, %ymm10, %ymm10, %ymm12
	vshufpd	$5, %ymm1, %ymm1, %ymm5		/* [bi,br,bi,br] */
	vshufpd	$5, %ymm9, %ymm9, %ymm13

	vmulpd	%ymm1, %ymm3, %ymm3		/* wr*br , wr*bi */
	vmulpd	%ymm9, %ymm11, %ymm11
	vmulpd	%ymm5, %ymm4, %ymm4		/* wi*bi , wi*br */
	vmulpd	%ymm13, %ymm12, %ymm12
	vaddsubpd %ymm4, %ymm3, %ymm3		/* t = w*b */
	vaddsubpd %ymm12, %ymm11, %ymm11

	vaddpd	%ymm3, %ymm0, %ymm6
	vsubpd	%ymm3, %ymm0, %ymm7
	vaddpd	%ymm11, %ymm8, %ymm14
	vsubpd	%ymm11, %ymm8, %ymm15
	vmovupd	%ymm6, (%rax)
	vmovupd	%ymm7, (%rbx)
	vmovupd	%ymm14, 32(%rax)
	vmovupd	%ymm15, 32(%rbx)

	addq	$64, %rax
	addq	$64, %rbx
	leaq	(%r10,%r14,2), %r8	/* tp += 4*stepb */
	subq	$64, %r9
	jnz	.Linner4
	jmp	.Lblockend

	/* --- 2 complex numbers (1 x ymm) per iteration --- */
.Linner2:
	vmovupd	(%rax), %ymm0		/* a0,a1 */
	vmovupd	(%rbx), %ymm1		/* b0,b1 */
	vmovupd	(%r8), %xmm2
	vinsertf128 $1, (%r8,%r14), %ymm2, %ymm2	/* w0,w1 */

	vmovddup %ymm2, %ymm3
	vshufpd	$15, %ymm2, %ymm2, %ymm4
	vshufpd	$5, %ymm1, %ymm1, %ymm5
	vmulpd	%ymm1, %ymm3, %ymm3
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddsubpd %ymm4, %ymm3, %ymm3	/* t = w*b */

	vaddpd	%ymm3, %ymm0, %ymm6
	vsubpd	%ymm3, %ymm0, %ymm7
	vmovupd	%ymm6, (%rax)
	vmovupd	%ymm7, (%rbx)

	addq	$32, %rax
	addq	$32, %rbx
	leaq	(%r8,%r14,2), %r8	/* tp += 2*stepb */
	subq	$32, %r9
	jnz	.Linner2

.Lblockend:
	addq	%r15, %rbp
	cmpq	%r12, %rbp
	jb	.Lblock

	addq	%r13, %r13		/* hb *= 2    */
	shrq	$1, %r14		/* stepb /= 2 */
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

/* fft: radix-2 decimation-in-time FFT, AVX/AVX2, no FMA, no AVX-512
 *
 *   void fft(long n, const double *tw, const double *x, double *y)
 *     rdi = n, rsi = tw, rdx = x, rcx = y
 *
 * y[k] = sum_j x[j] * w(j*k mod n),  w(m) = tw[m] (m < n/2), -tw[m-n/2] else.
 *
 * Algorithm:
 *   y[i] <- x[bitrev(i)]
 *   for len = 2,4,...,n:
 *     half = len/2, step = n/len
 *     for each block i (step blocks):
 *       for k = 0..half-1:
 *         u = y[i+k]; v = y[i+k+half]*tw[k*step]
 *         y[i+k] = u+v; y[i+k+half] = u-v
 *   All twiddle indices k*step <= n/2 - step < n/2.
 */

	.text
	.globl	fft
	.type	fft, @function
fft:
	cmpq	$1, %rdi
	jne	.Lgo
	/* n == 1: y[0] = x[0] */
	vmovupd	(%rdx), %xmm0
	vmovupd	%xmm0, (%rcx)
	ret

.Lgo:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

/* ---------------- bit-reversal copy: y[i] = x[bitrev(i)] ---------------- */
/* r9 holds 2*j (so scale 8 addresses 16-byte complex items)               */
	movq	%rdi, %r8		/* counter = n          */
	xorq	%r9, %r9		/* j2 = 2*j = 0         */
	movq	%rcx, %rax		/* dst pointer          */
.Lbr:
	vmovupd	(%rdx,%r9,8), %xmm0	/* x[j]                 */
	vmovupd	%xmm0, (%rax)		/* y[i]                 */
	addq	$16, %rax
	decq	%r8
	jz	.Lbrdone
	/* reverse-order increment of j2 with mask2 = 2*mask, start n */
	movq	%rdi, %r10
.Lbr1:
	testq	%r10, %r9
	jz	.Lbr2
	xorq	%r10, %r9
	shrq	%r10
	jmp	.Lbr1
.Lbr2:
	orq	%r10, %r9
	jmp	.Lbr
.Lbrdone:

	cmpq	$2, %rdi
	je	.Ln2

/* ---------------- stage len = 2 (half = 1, twiddle = tw[0]) -------------
 * Two butterflies per iteration. A 256-bit load at y+64*q holds
 * (u_a, v_a) and the next one (u_b, v_b); lane shuffles form
 * U = (u_a,u_b), V = (v_a,v_b).
 */
	vbroadcastf128	(%rsi), %ymm3		/* (wr,wi,wr,wi)   */
	vmovddup	%ymm3, %ymm4		/* (wr,wr,wr,wr)   */
	vpermilpd	$0xF, %ymm3, %ymm5	/* (wi,wi,wi,wi)   */
	movq	%rcx, %rax
	movq	%rdi, %r8
	shrq	$2, %r8				/* n/4 iterations  */
.Ls2:
	vmovupd	(%rax), %ymm0
	vmovupd	32(%rax), %ymm1
	vperm2f128	$0x20, %ymm1, %ymm0, %ymm6	/* U */
	vperm2f128	$0x31, %ymm1, %ymm0, %ymm7	/* V */
	vmulpd	%ymm4, %ymm7, %ymm2		/* V*wr            */
	vpermilpd	$0x5, %ymm7, %ymm7	/* swap re/im      */
	vmulpd	%ymm5, %ymm7, %ymm7		/* Vswap*wi        */
	vaddsubpd	%ymm7, %ymm2, %ymm2	/* V*w             */
	vaddpd	%ymm2, %ymm6, %ymm0		/* S = U+V*w       */
	vsubpd	%ymm2, %ymm6, %ymm1		/* D = U-V*w       */
	vperm2f128	$0x20, %ymm1, %ymm0, %ymm8	/* (S_a,D_a) */
	vperm2f128	$0x31, %ymm1, %ymm0, %ymm9	/* (S_b,D_b) */
	vmovupd	%ymm8, (%rax)
	vmovupd	%ymm9, 32(%rax)
	addq	$64, %rax
	decq	%r8
	jnz	.Ls2

/* ---------------- stages len = 4 .. n -----------------------------------
 * r8  = half            r10 = step = n/len
 * r15 = half*16         rbx = step*16
 * rbp = block count     rax = pu, r12 = pv, r13 = ptw, r14 = inner count
 */
	movq	%rdi, %r10
	shrq	$2, %r10			/* step = n/4      */
	movq	$2, %r8				/* half = 2        */
.Lstage:
	movq	%r8, %r15
	shlq	$4, %r15			/* half*16 bytes   */
	movq	%r10, %rbx
	shlq	$4, %rbx			/* step*16 bytes   */
	movq	%r10, %rbp			/* blocks = n/len  */
	movq	%rcx, %rax			/* pu = y          */
.Lblock:
	movq	%rsi, %r13			/* ptw = tw        */
	leaq	(%rax,%r15), %r12		/* pv = pu+half    */
	movq	%r8, %r14
	shrq	%r14				/* half/2 iters    */
.Linner:
	/* W = (tw[k*step], tw[(k+1)*step]) */
	vmovupd	(%r13), %xmm3
	vinsertf128	$1, (%r13,%rbx,1), %ymm3, %ymm3
	vmovupd	(%r12), %ymm1			/* V (2 complex)   */
	vmovupd	(%rax), %ymm0			/* U (2 complex)   */
	vmovddup	%ymm3, %ymm4		/* wr broadcast    */
	vpermilpd	$0xF, %ymm3, %ymm5	/* wi broadcast    */
	vmulpd	%ymm4, %ymm1, %ymm2		/* V*wr            */
	vpermilpd	$0x5, %ymm1, %ymm1	/* swap re/im      */
	vmulpd	%ymm5, %ymm1, %ymm1		/* Vswap*wi        */
	vaddsubpd	%ymm1, %ymm2, %ymm2	/* V*w             */
	vaddpd	%ymm2, %ymm0, %ymm6
	vsubpd	%ymm2, %ymm0, %ymm7
	vmovupd	%ymm6, (%rax)
	vmovupd	%ymm7, (%r12)
	addq	$32, %rax
	addq	$32, %r12
	leaq	(%r13,%rbx,2), %r13
	decq	%r14
	jnz	.Linner
	movq	%r12, %rax			/* next block base */
	decq	%rbp
	jnz	.Lblock
	addq	%r8, %r8			/* half *= 2       */
	shrq	%r10				/* step /= 2       */
	jnz	.Lstage

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

/* ---------------- n == 2: single butterfly ------------------------------ */
.Ln2:
	vmovupd	(%rsi), %xmm3			/* w = tw[0]       */
	vmovddup	%xmm3, %xmm4		/* (wr,wr)         */
	vpermilpd	$0x3, %xmm3, %xmm5	/* (wi,wi)         */
	vmovupd	(%rcx), %xmm0			/* u               */
	vmovupd	16(%rcx), %xmm1			/* v               */
	vmulpd	%xmm4, %xmm1, %xmm2
	vpermilpd	$0x1, %xmm1, %xmm1
	vmulpd	%xmm5, %xmm1, %xmm1
	vaddsubpd	%xmm1, %xmm2, %xmm2	/* v*w             */
	vaddpd	%xmm2, %xmm0, %xmm6
	vsubpd	%xmm2, %xmm0, %xmm7
	vmovupd	%xmm6, (%rcx)
	vmovupd	%xmm7, 16(%rcx)
	jmp	.Ldone

	.size	fft, .-fft
	.section	.note.GNU-stack,"",@progbits

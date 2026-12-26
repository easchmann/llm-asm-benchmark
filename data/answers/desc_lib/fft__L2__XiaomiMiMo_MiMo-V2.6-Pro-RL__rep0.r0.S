/*
 * void fft(long n, const double *tw, const double *x, double *y);
 *
 * Interleaved complex doubles: element j is at indices 2j, 2j+1.
 * tw[m] = omega^m, omega = exp(-2*pi*i/n), 0 <= m < n/2.
 *
 * Algorithm: iterative radix-2 DIT (Cooley-Tukey).
 *   1) bit-reversal copy  x[j] -> y[rev(j)]
 *   2) butterflies for len = 2,4,...,n
 *          w = tw[j*n/len] = omega^(j*n/len)
 *          u = y[i+j];  v = y[i+j+len/2]*w;
 *          y[i+j] = u+v;  y[i+j+len/2] = u-v;
 *
 * The factor stage (len = 2, every twiddle is exactly 1) is done with plain
 * SSE2 adds/subs.  The remaining stages are vectorised:
 *   - fast path: AVX (2 complex values per ymm, used when AVX + OS YMM
 *     state are present, checked with CPUID/XGETBV)
 *   - fallback:  SSE2 only (one complex value per xmm)
 * No other function is called.  Runtime arguments only; O(n log n).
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

	/* rdi = n, rsi = tw, rdx = x, rcx = y  -- save the arguments first,
	   because CPUID clobbers eax, ebx, ecx, edx.                        */
	movq	%rdi, %r12		/* r12 = n          */
	movq	%rdx, %r11		/* r11 = x          */
	movq	%rcx, %r14		/* r14 = y          */
					/* rsi = tw (kept)  */

	/* ---- AVX detection: CPUID.1:ECX bit 27 (OSXSAVE) + bit 28 (AVX),
	       XGETBV: XCR0 bits 1 (XMM) and 2 (YMM) must be set.  r13d = 1/0 ---- */
	xorl	%r13d, %r13d
	movl	$1, %eax
	cpuid
	movl	%ecx, %eax
	andl	$0x18000000, %eax
	cmpl	$0x18000000, %eax
	jne	.L_noavx
	xorl	%ecx, %ecx
	xgetbv
	andl	$6, %eax
	cmpl	$6, %eax
	jne	.L_noavx
	movl	$1, %r13d
.L_noavx:

	/* n == 1: y[0] = x[0] */
	cmpq	$1, %r12
	je	.L_n1

	/* ---- bit-reversal copy:  y[rev(j)] = x[j]  (rev computed incrementally) */
	xorq	%r8, %r8		/* rev = 0 */
	xorq	%r9, %r9		/* j   = 0 */
	.p2align 4
.L_br_loop:
	movq	%r9, %rax
	shlq	$4, %rax		/* j*16   */
	movq	%r8, %rcx
	shlq	$4, %rcx		/* rev*16 */
	movupd	(%r11,%rax), %xmm0
	movupd	%xmm0, (%r14,%rcx)
	incq	%r9
	movq	%r12, %rax
	shrq	$1, %rax		/* bit = n >> 1 */
	.p2align 4
.L_rev_loop:
	testq	%rax, %r8
	jz	.L_rev_done
	xorq	%rax, %r8
	shrq	$1, %rax
	jmp	.L_rev_loop
.L_rev_done:
	orq	%rax, %r8
	cmpq	%r12, %r9
	jb	.L_br_loop

	/* ---- first stage (len = 2, half = 1): twiddle == 1, y0 = u+v, y1 = u-v --
	       n/2 blocks, each block is one contiguous pair of complexes          */
	movq	%r12, %rcx
	shrq	$1, %rcx		/* rcx = n/2 blocks */
	movq	%r14, %rax		/* u pointer (even complex) */
	leaq	16(%r14), %rdx		/* v pointer (odd  complex) */
	.p2align 4
.L_len2_loop:
	movupd	(%rax), %xmm0		/* u */
	movupd	(%rdx), %xmm1		/* v */
	movapd	%xmm0, %xmm2
	addpd	%xmm1, %xmm0		/* u + v */
	subpd	%xmm1, %xmm2		/* u - v */
	movupd	%xmm0, (%rax)
	movupd	%xmm2, (%rdx)
	addq	$32, %rax
	addq	$32, %rdx
	decq	%rcx
	jnz	.L_len2_loop

	/* choose the vectorised stage loop */
	testl	%r13d, %r13d
	jz	.L_sse_stages

/* =====================================================================
 *  AVX fast path:  2 complex values per ymm
 *  per stage:  for (len)  for (block)  for (j = 0,2,..)  { 2 butterflies }
 *  Register plan:
 *    r12 = n, rsi = tw, r14 = y, r15 = len, rbx = half = len/2,
 *    rbp = step = n/len  (= number of blocks  = twiddle index stride),
 *    r8  = step*16 (byte stride of consecutive twiddles),
 *    rdi/r9 = current block base for u / v, r10 = blocks left,
 *    rax/rcx/rdx = u / v / tw cursors, r11 = ymm iterations left
 * =================================================================== */
.L_avx_stages:
	vmovupd	.L_oddsgn(%rip), %ymm9	/* sign bits of the odd doubles */
	movq	%r12, %rbp
	shrq	$2, %rbp		/* step = n / 4 (len = 4) */
	movq	$4, %r15		/* len  = 4 */
	movq	$2, %rbx		/* half = 2 */
	.p2align 4
.L_avx_len_loop:
	testq	%rbp, %rbp		/* step == 0  <=>  len > n  => finished */
	jz	.L_avx_done
	movq	%rbp, %r8
	shlq	$4, %r8			/* r8 = step * 16 */
	movq	%r14, %rdi		/* u base = y */
	movq	%rbx, %rax
	shlq	$4, %rax
	leaq	(%r14,%rax), %r9		/* v base = y + half*16 */
	movq	%rbp, %r10		/* blocks left */
	.p2align 4
.L_avx_block_loop:
	movq	%rdi, %rax		/* u cursor  */
	movq	%r9, %rcx		/* v cursor  */
	movq	%rsi, %rdx		/* tw cursor */
	movq	%rbx, %r11
	shrq	$1, %r11		/* ymm rounds = half / 2  (half >= 2) */
	.p2align 4
.L_avx_inner_loop:
	vmovupd	(%rax), %ymm0		/* u = 2 complexes  */
	vmovupd	(%rcx), %ymm1		/* v = 2 complexes  */
	vmovupd	(%rdx), %xmm2		/* w for j          */
	vmovupd	(%rdx,%r8), %xmm3	/* w for j+1        */
	vinsertf128 $1, %xmm3, %ymm2, %ymm2	/* w = [wr0,wi0,wr1,wi1] */

	/* t = v * w  (complex, 2 elements):
	     p  = v  * w = [vr*wr, vi*wi, ...]
	     q  = sw(v) * w = [vi*wr, vr*wi, ...]
	     t  = [p0-p1, q0+q1, ...]                                        */
	vmulpd	%ymm2, %ymm1, %ymm3	/* p            */
	vpermilpd $5, %ymm1, %ymm4	/* sw(v)        */
	vmulpd	%ymm2, %ymm4, %ymm4	/* q            */
	vxorpd	%ymm9, %ymm3, %ymm3	/* negate odd lanes of p */
	vhaddpd	%ymm4, %ymm3, %ymm7	/* t = v * w    */

	/* butterfly */
	vaddpd	%ymm7, %ymm0, %ymm8	/* u + t */
	vsubpd	%ymm7, %ymm0, %ymm0	/* u - t */
	vmovupd	%ymm8, (%rax)
	vmovupd	%ymm0, (%rcx)

	addq	$32, %rax		/* two complexes further  */
	addq	$32, %rcx
	leaq	(%rdx,%r8,2), %rdx	/* tw += 2*step           */
	decq	%r11
	jnz	.L_avx_inner_loop

	movq	%r15, %rax
	shlq	$4, %rax		/* len*16 */
	addq	%rax, %rdi		/* next block in the same stage */
	addq	%rax, %r9
	decq	%r10
	jnz	.L_avx_block_loop

	addq	%r15, %r15		/* len *= 2 */
	shrq	%rbp			/* step /= 2 */
	jmp	.L_avx_len_loop

.L_avx_done:
	vzeroupper
	jmp	.L_done

/* =====================================================================
 *  SSE2 fallback path:  one complex value per xmm
 *  Signals produced here use only SSE2 (baseline x86-64) instructions.
 * =================================================================== */
.L_sse_stages:
	movupd	.L_lowsgn(%rip), %xmm7	/* [-0.0, +0.0] : flips the sign of lane 0 */
	movq	%r12, %rbp
	shrq	$2, %rbp		/* step = n / 4 */
	movq	$4, %r15
	movq	$2, %rbx
	.p2align 4
.L_sse_len_loop:
	testq	%rbp, %rbp
	jz	.L_done
	movq	%rbp, %r8
	shlq	$4, %r8			/* r8 = step * 16 */
	movq	%r14, %rdi
	movq	%rbx, %rax
	shlq	$4, %rax
	leaq	(%r14,%rax), %r9
	movq	%rbp, %r10
	.p2align 4
.L_sse_block_loop:
	movq	%rdi, %rax
	movq	%r9, %rcx
	movq	%rsi, %rdx
	movq	%rbx, %r11		/* rounds = half */
	.p2align 4
.L_sse_inner_loop:
	movupd	(%rax), %xmm0		/* u */
	movupd	(%rcx), %xmm1		/* v */
	movupd	(%rdx), %xmm2		/* w = [wr, wi] */

	/* t = v * w ,  with
	     p = v*w     = [vr*wr, vi*wi]
	     q = sw(v)*w = [vi*wr, vr*wi]
	     t = [p0 - p1, q0 + q1]                                          */
	movapd	%xmm1, %xmm3
	mulpd	%xmm2, %xmm3		/* p      */
	shufpd	$1, %xmm1, %xmm1	/* sw(v)  */
	mulpd	%xmm2, %xmm1		/* q      */
	movapd	%xmm3, %xmm5
	shufpd	$2, %xmm1, %xmm5	/* [p0, q1] */
	movapd	%xmm3, %xmm6
	shufpd	$1, %xmm1, %xmm6	/* [p1, q0] */
	xorpd	%xmm7, %xmm6		/* [-p1, q0] */
	addpd	%xmm5, %xmm6		/* t      */

	/* butterfly */
	movapd	%xmm0, %xmm5
	addpd	%xmm6, %xmm5		/* u + t */
	subpd	%xmm6, %xmm0		/* u - t */
	movupd	%xmm5, (%rax)
	movupd	%xmm0, (%rcx)

	addq	$16, %rax
	addq	$16, %rcx
	addq	%r8, %rdx		/* tw += step */
	decq	%r11
	jnz	.L_sse_inner_loop

	movq	%r15, %rax
	shlq	$4, %rax
	addq	%rax, %rdi
	addq	%rax, %r9
	decq	%r10
	jnz	.L_sse_block_loop

	addq	%r15, %r15
	shrq	%rbp
	jmp	.L_sse_len_loop

/* ---- n == 1 : copy one complex number -------------------------------- */
.L_n1:
	movupd	(%r11), %xmm0
	movupd	%xmm0, (%r14)

.L_done:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

/* ---- constants: sign-bit masks for the complex multiplications ------- */
	.section	.rodata
	.align	16
.L_lowsgn:
	.quad	0x8000000000000000
	.quad	0x0000000000000000
	.align	32
.L_oddsgn:
	.quad	0x0000000000000000
	.quad	0x8000000000000000
	.quad	0x0000000000000000
	.quad	0x8000000000000000

	.section	.note.GNU-stack,"",@progbits

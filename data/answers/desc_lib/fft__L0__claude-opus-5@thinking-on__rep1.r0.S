/* x86-64 (System V) iterative radix-2 FFT with bit-reversal permutation.
 *
 *   void fft(long n, const double *tw, const double *x, double *y)
 *     rdi = n, rsi = tw, rdx = x, rcx = y
 *
 * Uses SSE2/AVX only (no FMA, no AVX-512).
 */

	.text
	.globl	fft
	.type	fft, @function
fft:
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

/* ---------------------------------------------------------------- */
/* bit-reversal copy: y[rev(i)] = x[i]                              */
/* ---------------------------------------------------------------- */
	movq	%rdi, %r11
	shlq	$4, %r11		/* r11 = 16*n  (total bytes)        */
	movq	%rdi, %r10
	shlq	$3, %r10		/* r10 = 8*n   = 16*(n>>1) = "bit"  */
	xorl	%eax, %eax		/* rax = 16*i                       */
	xorl	%r9d, %r9d		/* r9  = 16*rev(i)                  */
.Lbr_loop:
	vmovupd	(%rdx,%rax), %xmm0
	vmovupd	%xmm0, (%rcx,%r9)
	addq	$16, %rax
	cmpq	%r11, %rax
	jae	.Lbr_done
	movq	%r10, %r8		/* bit = 16*(n>>1)                  */
.Lbr_inc:
	testq	%r8, %r9
	jz	.Lbr_set
	xorq	%r8, %r9
	shrq	$1, %r8
	jmp	.Lbr_inc
.Lbr_set:
	xorq	%r8, %r9
	jmp	.Lbr_loop
.Lbr_done:
	cmpq	$1, %rdi
	jbe	.Ldone			/* n == 1: nothing more to do       */

/* ---------------------------------------------------------------- */
/* stage len = 2 (half = 1), twiddle is tw[0], tw[1]                */
/* ---------------------------------------------------------------- */
	vmovupd	(%rsi), %xmm1			/* [wr, wi]              */
	vmovddup %xmm1, %xmm2			/* [wr, wr]              */
	vshufpd	$3, %xmm1, %xmm1, %xmm3		/* [wi, wi]              */
	movq	%rcx, %rax
	leaq	(%rcx,%r11), %r8		/* end of y              */
.Ls2_loop:
	vmovupd	(%rax), %xmm0			/* a                     */
	vmovupd	16(%rax), %xmm1			/* b                     */
	vmulpd	%xmm2, %xmm1, %xmm4		/* [wr*br, wr*bi]        */
	vshufpd	$1, %xmm1, %xmm1, %xmm5		/* [bi, br]              */
	vmulpd	%xmm3, %xmm5, %xmm5		/* [wi*bi, wi*br]        */
	vaddsubpd %xmm5, %xmm4, %xmm4		/* t = [tr, ti]          */
	vsubpd	%xmm4, %xmm0, %xmm6
	vaddpd	%xmm4, %xmm0, %xmm7
	vmovupd	%xmm7, (%rax)
	vmovupd	%xmm6, 16(%rax)
	addq	$32, %rax
	cmpq	%r8, %rax
	jb	.Ls2_loop

	cmpq	$4, %rdi
	jb	.Ldone			/* n == 2: done                     */

/* ---------------------------------------------------------------- */
/* stages len = 4, 8, ..., n                                        */
/*   r8  = 16*len      r9  = 16*half                                */
/*   r10 = 16*step     r11 = 16*n                                   */
/*   r12 = a block ptr r13 = end of y   r15 = b block ptr           */
/*   rax = 16*j        r14 = j*16*step  rdx = tw scratch            */
/* ---------------------------------------------------------------- */
	movl	$64, %r8d			/* 16*4                  */
	movq	%r11, %r10
	shrq	$2, %r10			/* 16*(n/4)              */
.Llen_loop:
	movq	%r8, %r9
	shrq	$1, %r9				/* halfb                 */
	movq	%rcx, %r12
	leaq	(%rcx,%r11), %r13
	cmpq	$32, %r9
	je	.Lhalf2_s

/* ---- half >= 4 : four butterflies per iteration ---------------- */
.Lsbig_loop:
	leaq	(%r12,%r9), %r15
	xorl	%eax, %eax
	xorl	%r14d, %r14d
.Lj4_loop:
	leaq	(%rsi,%r14), %rdx
	vmovupd	(%rdx), %xmm8
	vinsertf128 $1, (%rdx,%r10), %ymm8, %ymm8	/* w[j], w[j+1]  */
	leaq	(%rdx,%r10,2), %rdx
	vmovupd	(%rdx), %xmm9
	vinsertf128 $1, (%rdx,%r10), %ymm9, %ymm9	/* w[j+2],w[j+3] */
	vmovddup %ymm8, %ymm10				/* wr wr wr wr   */
	vshufpd	$15, %ymm8, %ymm8, %ymm11		/* wi wi wi wi   */
	vmovddup %ymm9, %ymm12
	vshufpd	$15, %ymm9, %ymm9, %ymm13
	vmovupd	(%r15,%rax), %ymm0			/* b0, b1        */
	vmovupd	32(%r15,%rax), %ymm1			/* b2, b3        */
	vmulpd	%ymm10, %ymm0, %ymm2
	vshufpd	$5, %ymm0, %ymm0, %ymm4
	vmulpd	%ymm11, %ymm4, %ymm4
	vaddsubpd %ymm4, %ymm2, %ymm2			/* t0, t1        */
	vmulpd	%ymm12, %ymm1, %ymm3
	vshufpd	$5, %ymm1, %ymm1, %ymm5
	vmulpd	%ymm13, %ymm5, %ymm5
	vaddsubpd %ymm5, %ymm3, %ymm3			/* t2, t3        */
	vmovupd	(%r12,%rax), %ymm6			/* a0, a1        */
	vmovupd	32(%r12,%rax), %ymm7			/* a2, a3        */
	vsubpd	%ymm2, %ymm6, %ymm14
	vaddpd	%ymm2, %ymm6, %ymm6
	vsubpd	%ymm3, %ymm7, %ymm15
	vaddpd	%ymm3, %ymm7, %ymm7
	vmovupd	%ymm6, (%r12,%rax)
	vmovupd	%ymm7, 32(%r12,%rax)
	vmovupd	%ymm14, (%r15,%rax)
	vmovupd	%ymm15, 32(%r15,%rax)
	addq	$64, %rax
	leaq	(%r14,%r10,4), %r14
	cmpq	%r9, %rax
	jb	.Lj4_loop
	addq	%r8, %r12
	cmpq	%r13, %r12
	jb	.Lsbig_loop
	jmp	.Llen_next

/* ---- half == 2 (len == 4) : two butterflies per block ---------- */
.Lhalf2_s:
	vmovupd	(%rsi), %xmm8
	vinsertf128 $1, (%rsi,%r10), %ymm8, %ymm8
	vmovddup %ymm8, %ymm10
	vshufpd	$15, %ymm8, %ymm8, %ymm11
.Lh2_loop:
	vmovupd	32(%r12), %ymm0				/* b0, b1        */
	vmulpd	%ymm10, %ymm0, %ymm2
	vshufpd	$5, %ymm0, %ymm0, %ymm4
	vmulpd	%ymm11, %ymm4, %ymm4
	vaddsubpd %ymm4, %ymm2, %ymm2
	vmovupd	(%r12), %ymm6				/* a0, a1        */
	vsubpd	%ymm2, %ymm6, %ymm1
	vaddpd	%ymm2, %ymm6, %ymm6
	vmovupd	%ymm6, (%r12)
	vmovupd	%ymm1, 32(%r12)
	addq	%r8, %r12
	cmpq	%r13, %r12
	jb	.Lh2_loop

.Llen_next:
	shlq	$1, %r8
	shrq	$1, %r10
	cmpq	%r11, %r8
	jbe	.Llen_loop

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	ret
	.size	fft, .-fft

	.section	.note.GNU-stack,"",@progbits

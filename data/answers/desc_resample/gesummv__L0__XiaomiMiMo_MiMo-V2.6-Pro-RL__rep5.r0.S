/*
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y);
 *
 *   for (i = 0; i < n; i++) {
 *       tmp[i] = 0;  y[i] = 0;
 *       for (j = 0; j < n; j++) {
 *           tmp[i] += A[i*n+j] * x[j];
 *           y[i]   += B[i*n+j] * x[j];
 *       }
 *       y[i] = alpha * tmp[i] + beta * y[i];
 *   }
 *
 * System V AMD64 ABI register map:
 *   rdi = n        xmm0 = alpha   xmm1 = beta
 *   rsi = A        rdx  = B       rcx  = tmp      r8 = x      r9 = y
 *
 * Implementation:
 *   - Each output row is a pair of dot products (A row . x) and (B row . x),
 *     evaluated with 256-bit (4 doubles) AVX arithmetic, unrolled by 2 so that
 *     8 elements of a row are consumed per iteration, using two independent
 *     accumulators per matrix to break the FP dependency chain.
 *   - The tail of a row (n % 8 elements, 0..7) is handled with scalar VEX
 *     code into separate accumulators, which are folded in at the end.
 *   - All memory accesses are unaligned-safe (vmovupd/vmovsd), so no
 *     assumption about alignment of the arrays is made.
 *   - Only SSE2/AVX/AVX2 ISA is used (no AVX-512). No calls are made and no
 *     stack space is used.
 *
 * Register allocation inside the row loop:
 *   rax = end of tmp (one past last row counter)   r10 = n & ~7 (vector limit)
 *   r11 = j                                        rsi/rdx/rcx/r9 advance per row
 *   ymm2, ymm3 : partial sums of sum_j A[i][j]*x[j]
 *   ymm4, ymm5 : partial sums of sum_j B[i][j]*x[j]
 *   xmm12, xmm13 : tail (scalar) partial sums for A and B
 */

	.text
	.p2align 4
	.globl  gesummv
	.type   gesummv, @function
gesummv:
	testq   %rdi, %rdi                      /* n >= 1 is guaranteed, but stay safe */
	jle     .Lfinish

	leaq    (%rcx,%rdi,8), %rax             /* rax = end of tmp (byte) */
	movq    %rdi, %r10
	andq    $-8, %r10                       /* r10 = n & ~7 : 8-wide loop bound */

	/* ---------------- row loop ---------------- */
	.p2align 4
.Lrow:
	vxorpd  %ymm2,  %ymm2,  %ymm2           /* A accumulators (4 lanes each) */
	vxorpd  %ymm3,  %ymm3,  %ymm3
	vxorpd  %ymm4,  %ymm4,  %ymm4           /* B accumulators */
	vxorpd  %ymm5,  %ymm5,  %ymm5
	vxorpd  %ymm12, %ymm12, %ymm12          /* scalar tail accumulators */
	vxorpd  %ymm13, %ymm13, %ymm13

	xorl    %r11d, %r11d                    /* j = 0 */
	cmpq    %r10, %r11                      /* anything to do in the vector loop? */
	jge     .Ltail

	/* -------- inner loop: 8 elements per iteration -------- */
	.p2align 4
.Lvec:
	vmovupd (%r8,%r11,8),    %ymm6          /* x[j..j+3]      */
	vmovupd 32(%r8,%r11,8),  %ymm7          /* x[j+4..j+7]    */

	vmovupd (%rsi,%r11,8),   %ymm8          /* A[i][j..j+3]   */
	vmovupd 32(%rsi,%r11,8), %ymm9          /* A[i][j+4..j+7] */
	vmulpd  %ymm6, %ymm8, %ymm8             /* A * x */
	vmulpd  %ymm7, %ymm9, %ymm9
	vaddpd  %ymm8, %ymm2, %ymm2
	vaddpd  %ymm9, %ymm3, %ymm3

	vmovupd (%rdx,%r11,8),   %ymm10         /* B[i][j..j+3]   */
	vmovupd 32(%rdx,%r11,8), %ymm11         /* B[i][j+4..j+7] */
	vmulpd  %ymm6, %ymm10, %ymm10           /* B * x */
	vmulpd  %ymm7, %ymm11, %ymm11
	vaddpd  %ymm10, %ymm4, %ymm4
	vaddpd  %ymm11, %ymm5, %ymm5

	addq    $8, %r11
	cmpq    %r10, %r11
	jl      .Lvec

	/* -------- tail: n % 8 elements (0..7), scalar -------- */
	.p2align 4
.Ltail:
	cmpq    %rdi, %r11
	jge     .Lreduce

	.p2align 4
.Ltail_loop:
	vmovsd  (%r8,%r11,8),  %xmm6            /* x[j]          */
	vmovsd  (%rsi,%r11,8), %xmm8            /* A[i][j]       */
	vmulsd  %xmm6, %xmm8, %xmm8
	vaddsd  %xmm8, %xmm12, %xmm12

	vmovsd  (%rdx,%r11,8), %xmm8            /* B[i][j]       */
	vmulsd  %xmm6, %xmm8, %xmm8
	vaddsd  %xmm8, %xmm13, %xmm13

	incq    %r11
	cmpq    %rdi, %r11
	jl      .Ltail_loop

	/* -------- horizontal reduction and final update -------- */
.Lreduce:
	vaddpd  %ymm3, %ymm2, %ymm2             /* A: merge the two lane groups */
	vaddpd  %ymm5, %ymm4, %ymm4             /* B: merge the two lane groups */

	vextractf128 $1, %ymm2, %xmm8
	vaddpd  %xmm8, %xmm2, %xmm2             /* [s0+s2, s1+s3] */
	vpermilpd $1, %xmm2, %xmm8              /* [s1+s3, s0+s2] */
	vaddsd  %xmm8, %xmm2, %xmm2             /* full sum of A*x */

	vextractf128 $1, %ymm4, %xmm9
	vaddpd  %xmm9, %xmm4, %xmm4
	vpermilpd $1, %xmm4, %xmm9
	vaddsd  %xmm9, %xmm4, %xmm4             /* full sum of B*x */

	vaddsd  %xmm12, %xmm2, %xmm2            /* fold in tail (A) */
	vaddsd  %xmm13, %xmm4, %xmm4            /* fold in tail (B) */

	vmovsd  %xmm2, (%rcx)                   /* tmp[i] = sumA             */
	vmulsd  %xmm2, %xmm0, %xmm2             /* alpha * sumA              */
	vmulsd  %xmm4, %xmm1, %xmm4             /* beta  * sumB              */
	vaddsd  %xmm4, %xmm2, %xmm2             /* alpha*tmp[i] + beta*y[i]  */
	vmovsd  %xmm2, (%r9)                    /* y[i]                      */

	/* -------- advance to next row -------- */
	addq    $8, %rcx                        /* tmp++ */
	addq    $8, %r9                         /* y++   */
	leaq    (%rsi,%rdi,8), %rsi             /* A row i+1 : A += n*8       */
	leaq    (%rdx,%rdi,8), %rdx             /* B row i+1 : B += n*8       */
	cmpq    %rax, %rcx
	jne     .Lrow

.Lfinish:
	vzeroupper
	ret

	.size   gesummv, .-gesummv

	.section .note.GNU-stack,"",@progbits

/*
 * cholesky(long n, double *A)
 * In-place Cholesky factorization of an n x n row-major matrix.
 * Returns 0 on success, or j+1 of the first column j where the pivot d <= 0.
 *
 * GNU assembler, AT&T syntax, System V AMD64 ABI.
 * Uses AVX (256-bit) for the inner dot products with scalar tails;
 * no AVX-512, no external calls.
 *
 * Register usage:
 *   %rdi = n (preserved), %rsi = A (preserved)
 *   %r8  = j (column index), %r9 = i (row index)
 *   %r10 = &A[j][0], %rdx = &A[j][j] then &A[i][0]
 *   %rax = k, %rcx = vectorized k limit
 *   %r11 = &A[i][j]
 *   %xmm0..%xmm5 = temporaries, %xmm3 = scalar accumulator
 *   %xmm7 = A[j][j] = sqrt(d) (divisor)
 */

	.text
	.globl cholesky
	.type  cholesky, @function
	.p2align 4
cholesky:
	xorl	%r8d, %r8d			/* j = 0 */

.Louter:
	cmpq	%rdi, %r8
	jge	.Ldone				/* j == n -> return 0 */

	/* r10 = &A[j][0], rdx = &A[j][j] */
	movq	%r8, %rax
	imulq	%rdi, %rax
	leaq	(%rsi,%rax,8), %r10
	leaq	(%r10,%r8,8), %rdx

	/* ---- d = A[j][j] - sum_{k=0}^{j-1} A[j][k]^2 ---- */
	vxorpd	%ymm0, %ymm0, %ymm0
	movq	%r8, %rcx
	andq	$-4, %rcx			/* largest multiple of 4 <= j */
	xorl	%eax, %eax
	cmpq	%rcx, %rax
	jae	.Ldtail
.Ldvec:
	vmovupd	(%r10,%rax,8), %ymm1		/* A[j][k .. k+3] */
	vmulpd	%ymm1, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %rax
	cmpq	%rcx, %rax
	jb	.Ldvec

.Ldtail:
	/* horizontal reduce %ymm0 -> %xmm3 (lane 0) */
	vextractf128 $1, %ymm0, %xmm3
	vaddpd	%xmm0, %xmm3, %xmm3
	vunpckhpd %xmm3, %xmm3, %xmm2
	vaddsd	%xmm2, %xmm3, %xmm3
.Ldtail_loop:					/* scalar remainder: k = %rax .. j-1 */
	cmpq	%r8, %rax
	jae	.Ldtail_done
	vmovsd	(%r10,%rax,8), %xmm1
	vmulsd	%xmm1, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm3, %xmm3
	incq	%rax
	jmp	.Ldtail_loop
.Ldtail_done:
	vmovsd	(%rdx), %xmm0			/* A[j][j] */
	vsubsd	%xmm3, %xmm0, %xmm1		/* d = A[j][j] - sum */

	vxorpd	%xmm3, %xmm3, %xmm3
	vcomisd	%xmm3, %xmm1
	jbe	.Lfail				/* !(d > 0), also catches NaN -> j+1 */

	vsqrtsd	%xmm1, %xmm1, %xmm7
	vmovsd	%xmm7, (%rdx)			/* A[j][j] = sqrt(d) */

	/* ---- for i = j+1 .. n-1: A[i][j] = (A[i][j] - sum_k A[i][k]*A[j][k]) / A[j][j] ---- */
	leaq	(%r10,%rdi,8), %rdx		/* %rdx = &A[j+1][0] */
	movq	%r8, %r9
	incq	%r9				/* i = j+1 */
.Lcol:
	cmpq	%rdi, %r9
	jge	.Lcol_done

	vxorpd	%ymm2, %ymm2, %ymm2
	movq	%r8, %rcx
	andq	$-4, %rcx
	xorl	%eax, %eax
	cmpq	%rcx, %rax
	jae	.Lstail
.Lsvec:
	vmovupd	(%rdx,%rax,8), %ymm3		/* A[i][k .. k+3] */
	vmovupd	(%r10,%rax,8), %ymm4		/* A[j][k .. k+3] */
	vmulpd	%ymm4, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	addq	$4, %rax
	cmpq	%rcx, %rax
	jb	.Lsvec

.Lstail:
	/* horizontal reduce %ymm2 -> %xmm3 (lane 0) */
	vextractf128 $1, %ymm2, %xmm3
	vaddpd	%xmm2, %xmm3, %xmm3
	vunpckhpd %xmm3, %xmm3, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3
.Lstail_loop:					/* scalar remainder: k = %rax .. j-1 */
	cmpq	%r8, %rax
	jae	.Lstail_done
	vmovsd	(%rdx,%rax,8), %xmm5
	vmulsd	(%r10,%rax,8), %xmm5, %xmm5
	vaddsd	%xmm5, %xmm3, %xmm3
	incq	%rax
	jmp	.Lstail_loop
.Lstail_done:
	leaq	(%rdx,%r8,8), %r11		/* %r11 = &A[i][j] */
	vmovsd	(%r11), %xmm5
	vsubsd	%xmm3, %xmm5, %xmm5
	vdivsd	%xmm7, %xmm5, %xmm5
	vmovsd	%xmm5, (%r11)			/* A[i][j] = (...)/A[j][j] */

	leaq	(%rdx,%rdi,8), %rdx		/* %rdx = &A[i+1][0] */
	incq	%r9
	jmp	.Lcol

.Lcol_done:
	incq	%r8				/* j++ */
	jmp	.Louter

.Lfail:
	leaq	1(%r8), %rax			/* return j + 1 */
	vzeroupper
	ret

.Ldone:
	xorl	%eax, %eax			/* return 0 */
	vzeroupper
	ret

.Lend:
	.size cholesky, .Lend - cholesky

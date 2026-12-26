/*
 * void atax(long m, long n, const double *A, const double *x,
 *           double *y, double *tmp)
 *
 * y = A^T (A x):
 *   Step 1: tmp[i] = sum_j A[i*n+j]*x[j]
 *   Step 2: zero y; y[j] += A[i*n+j]*tmp[i] for each row i.
 *
 * All vector stores/loads are bounded so no access goes outside
 * the respective array (scalar/4-wide tails handle n % 8 leftovers).
 *
 * GNU assembler, AT&T syntax, SysV AMD64 ABI.
 * Uses AVX (256-bit). No AVX-512. No function calls.
 *
 * SysV args: rdi=m rsi=n rdx=A rcx=x r8=y r9=tmp
 * Saved copies: rbx=m rbp=n r12=A r13=x r14=y r15=tmp
 */
	.text
	.p2align 4
	.globl	atax
	.type	atax, @function
atax:
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	mov	%rdi, %rbx			/* m  */
	mov	%rsi, %rbp			/* n  */
	mov	%rdx, %r12			/* A  */
	mov	%rcx, %r13			/* x  */
	mov	%r8,  %r14			/* y  */
	mov	%r9,  %r15			/* tmp */

/* ---------------- Step 1: tmp[i] = A[i,:] . x ---------------- */
	xor	%eax, %eax			/* i = 0 */
.Li1:
	mov	%rax, %r10
	imul	%rbp, %r10
	lea	(%r12,%r10,8), %r10		/* r10 = A + 8*i*n */

	mov	%rbp, %rdx
	and	$-8, %rdx			/* rdx = n & ~7 */
	xor	%ecx, %ecx
	vxorpd	%ymm0, %ymm0, %ymm0		/* accumulator A */
	vxorpd	%ymm6, %ymm6, %ymm6		/* accumulator B */
	cmp	%rdx, %rcx
	jae	.Lmid1
.Lv1:
	vmovupd	(%r10,%rcx,8), %ymm1
	vmovupd	(%r13,%rcx,8), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	32(%r10,%rcx,8), %ymm1
	vmovupd	32(%r13,%rcx,8), %ymm3
	vmulpd	%ymm3, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm6, %ymm6
	add	$8, %rcx
	cmp	%rdx, %rcx
	jb	.Lv1
.Lmid1:
	/* one leftover 4-element block if (n mod 8) >= 4 */
	mov	%rbp, %r8
	and	$-4, %r8
	cmp	%r8, %rdx
	jae	.Lsc1
	vmovupd	(%r10,%rcx,8), %ymm1
	vmovupd	(%r13,%rcx,8), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	mov	%r8, %rcx
.Lsc1:
	/* scalar tail (0..3 elements) */
	vxorpd	%xmm3, %xmm3, %xmm3
	cmp	%rbp, %rcx
	jae	.Lh1
.Ls1:
	vmovsd	(%r10,%rcx,8), %xmm1
	vmovsd	(%r13,%rcx,8), %xmm2
	vmulsd	%xmm2, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm3, %xmm3
	inc	%rcx
	cmp	%rbp, %rcx
	jb	.Ls1
.Lh1:
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vextractf128 $1, %ymm6, %xmm2
	vaddpd	%xmm2, %xmm6, %xmm6
	vaddpd	%xmm6, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vaddsd	%xmm3, %xmm0, %xmm0
	vmovsd	%xmm0, (%r15,%rax,8)		/* tmp[i] */
	inc	%rax
	cmp	%rbx, %rax
	jb	.Li1

/* ---------------- zero y (exactly n doubles) ---------------- */
	vxorps	%ymm6, %ymm6, %ymm6
	xor	%ecx, %ecx			/* k = 0 */
.Lz:
	cmp	%rbp, %rcx
	jae	.Lzdone
	lea	4(%rcx), %rdx
	cmp	%rbp, %rdx
	ja	.Lzt
	vmovups	%ymm6, (%r14,%rcx,8)		/* y[k..k+3] = 0 */
	add	$4, %rcx
	jmp	.Lz
.Lzt:
	vmovsd	%xmm6, (%r14,%rcx,8)		/* 8-byte store only */
	inc	%rcx
	cmp	%rbp, %rcx
	jb	.Lzt
.Lzdone:

/* ---------------- Step 2: y[j] += A[i*n+j]*tmp[i] ------------- */
	xor	%eax, %eax			/* i = 0 */
.Li2:
	mov	%rax, %r10
	imul	%rbp, %r10
	lea	(%r12,%r10,8), %r10

	vmovsd	(%r15,%rax,8), %xmm4		/* tmp[i] -> all lanes */
	vmovddup %xmm4, %xmm4
	vinsertf128 $1, %xmm4, %ymm4, %ymm4

	mov	%rbp, %rdx
	and	$-8, %rdx
	xor	%ecx, %ecx
	cmp	%rdx, %rcx
	jae	.Lmid2
.Lv2:
	vmovupd	(%r14,%rcx,8), %ymm0
	vmovupd	(%r10,%rcx,8), %ymm1
	vmulpd	%ymm4, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovups	%ymm0, (%r14,%rcx,8)
	vmovupd	32(%r14,%rcx,8), %ymm2
	vmovupd	32(%r10,%rcx,8), %ymm3
	vmulpd	%ymm4, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	vmovups	%ymm2, 32(%r14,%rcx,8)
	add	$8, %rcx
	cmp	%rdx, %rcx
	jb	.Lv2
.Lmid2:
	/* one leftover 4-element block, only if it fits */
	mov	%rbp, %r8
	and	$-4, %r8
	cmp	%r8, %rdx
	jae	.Lsc2
	vmovupd	(%r14,%rcx,8), %ymm0
	vmovupd	(%r10,%rcx,8), %ymm1
	vmulpd	%ymm4, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovups	%ymm0, (%r14,%rcx,8)
	mov	%r8, %rcx
.Lsc2:
	/* scalar tail (strictly within y) */
	cmp	%rbp, %rcx
	jae	.Ln2
.Ls2:
	vmovsd	(%r14,%rcx,8), %xmm0
	vmovsd	(%r10,%rcx,8), %xmm1
	vmulsd	%xmm4, %xmm1, %xmm1		/* A[i][j]*tmp[i] */
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%r14,%rcx,8)
	inc	%rcx
	cmp	%rbp, %rcx
	jb	.Ls2
.Ln2:
	inc	%rax
	cmp	%rbx, %rax
	jb	.Li2

	vzeroupper
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret

	.size	atax, .-atax

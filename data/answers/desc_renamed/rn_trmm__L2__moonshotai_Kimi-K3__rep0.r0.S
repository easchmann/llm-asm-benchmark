/*
 * void tri_left_apply(double *X, long cols, const double *L,
 *                     double factor, long dim)
 *
 * Computes X = factor * L^T * X in place.
 *
 * Matrices are column-major: X has dim rows / cols columns,
 * L is dim x dim, unit lower triangular (diagonal is 1, only the
 * strictly lower part L(r,c), r > c, is used).
 *
 * For each column x of X (contiguous, length dim):
 *   x[i] <- factor * ( x[i] + sum_{k=i+1}^{dim-1} L[k + i*dim] * x[k] )
 * Rows are processed in increasing i, so reads of x[k] (k > i) always
 * see original values; L column i is contiguous in k, so the dot product
 * is vectorized with AVX (4 doubles/vector).
 *
 * Arguments (System V AMD64):
 *   rdi = X, rsi = cols, rdx = L, xmm0 = factor, rcx = dim
 */

	.text
	.p2align	4
	.globl	tri_left_apply
	.type	tri_left_apply, @function
tri_left_apply:
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	lea	(,%rcx,8), %r15		/* r15 = dim * 8 (column distance in bytes) */
	xor	%r8d, %r8d		/* r8 = j (first column of current block) */

/* ------------------------------------------------------------------ */
/* Main path: process 4 columns at a time (L values shared).          */
/* ------------------------------------------------------------------ */
.Lblk4_test:
	mov	%rsi, %rax
	sub	%r8, %rax
	cmp	$4, %rax
	jl	.Lblk1_test

	mov	%r8, %r9
	imul	%rcx, %r9		/* r9 = j * dim (elements) */
	lea	(%rdi,%r9,8), %r9	/* r9 = &X[0, j] */
	lea	8(%rdx), %rbx		/* rbx = &L[1,0] (i = 0) */
	xor	%r10d, %r10d		/* r10 = i */

	.p2align	4
.Lblk4_row:
	mov	%rcx, %rax
	sub	%r10, %rax
	dec	%rax			/* rax = n = dim-1-i (>= 0) */

	lea	8(%r9,%r10,8), %r11	/* r11 = &x0[i+1] */
	lea	(%r11,%r15), %r12	/* r12 = &x1[i+1] */
	lea	(%r12,%r15), %r13	/* r13 = &x2[i+1] */
	lea	(%r13,%r15), %r14	/* r14 = &x3[i+1] */

	vxorpd	%ymm8,  %ymm8,  %ymm8	/* accumulators: 2 per column */
	vxorpd	%ymm9,  %ymm9,  %ymm9
	vxorpd	%ymm10, %ymm10, %ymm10
	vxorpd	%ymm11, %ymm11, %ymm11
	vxorpd	%ymm12, %ymm12, %ymm12
	vxorpd	%ymm13, %ymm13, %ymm13
	vxorpd	%ymm14, %ymm14, %ymm14
	vxorpd	%ymm15, %ymm15, %ymm15

	cmp	$8, %rax
	jb	.Lblk4_tail4
	.p2align	4
.Lblk4_loop8:
	vmovupd	(%rbx),   %ymm6		/* L[k..k+3, i] */
	vmovupd	32(%rbx), %ymm7		/* L[k+4..k+7, i] */

	vmovupd	(%r11),   %ymm1
	vmovupd	32(%r11), %ymm2
	vmulpd	%ymm1, %ymm6, %ymm1
	vmulpd	%ymm2, %ymm7, %ymm2
	vaddpd	%ymm1, %ymm8,  %ymm8
	vaddpd	%ymm2, %ymm9,  %ymm9

	vmovupd	(%r12),   %ymm3
	vmovupd	32(%r12), %ymm4
	vmulpd	%ymm3, %ymm6, %ymm3
	vmulpd	%ymm4, %ymm7, %ymm4
	vaddpd	%ymm3, %ymm10, %ymm10
	vaddpd	%ymm4, %ymm11, %ymm11

	vmovupd	(%r13),   %ymm1
	vmovupd	32(%r13), %ymm2
	vmulpd	%ymm1, %ymm6, %ymm1
	vmulpd	%ymm2, %ymm7, %ymm2
	vaddpd	%ymm1, %ymm12, %ymm12
	vaddpd	%ymm2, %ymm13, %ymm13

	vmovupd	(%r14),   %ymm3
	vmovupd	32(%r14), %ymm4
	vmulpd	%ymm3, %ymm6, %ymm3
	vmulpd	%ymm4, %ymm7, %ymm4
	vaddpd	%ymm3, %ymm14, %ymm14
	vaddpd	%ymm4, %ymm15, %ymm15

	add	$64, %rbx
	add	$64, %r11
	add	$64, %r12
	add	$64, %r13
	add	$64, %r14
	sub	$8, %rax
	cmp	$8, %rax
	jae	.Lblk4_loop8

.Lblk4_tail4:
	cmp	$4, %rax
	jb	.Lblk4_hsum
	vmovupd	(%rbx), %ymm6

	vmovupd	(%r11), %ymm1
	vmulpd	%ymm1, %ymm6, %ymm1
	vaddpd	%ymm1, %ymm8,  %ymm8

	vmovupd	(%r12), %ymm3
	vmulpd	%ymm3, %ymm6, %ymm3
	vaddpd	%ymm3, %ymm10, %ymm10

	vmovupd	(%r13), %ymm1
	vmulpd	%ymm1, %ymm6, %ymm1
	vaddpd	%ymm1, %ymm12, %ymm12

	vmovupd	(%r14), %ymm3
	vmulpd	%ymm3, %ymm6, %ymm3
	vaddpd	%ymm3, %ymm14, %ymm14

	add	$32, %rbx
	add	$32, %r11
	add	$32, %r12
	add	$32, %r13
	add	$32, %r14
	sub	$4, %rax

.Lblk4_hsum:
	vaddpd	%ymm9,  %ymm8,  %ymm8
	vextractf128	$1, %ymm8,  %xmm1
	vaddpd	%xmm1,  %xmm8,  %xmm8
	vhaddpd	%xmm8,  %xmm8,  %xmm8	/* xmm8[0] = sum col 0 */

	vaddpd	%ymm11, %ymm10, %ymm10
	vextractf128	$1, %ymm10, %xmm1
	vaddpd	%xmm1,  %xmm10, %xmm10
	vhaddpd	%xmm10, %xmm10, %xmm10	/* xmm10[0] = sum col 1 */

	vaddpd	%ymm13, %ymm12, %ymm12
	vextractf128	$1, %ymm12, %xmm1
	vaddpd	%xmm1,  %xmm12, %xmm12
	vhaddpd	%xmm12, %xmm12, %xmm12	/* xmm12[0] = sum col 2 */

	vaddpd	%ymm15, %ymm14, %ymm14
	vextractf128	$1, %ymm14, %xmm1
	vaddpd	%xmm1,  %xmm14, %xmm14
	vhaddpd	%xmm14, %xmm14, %xmm14	/* xmm14[0] = sum col 3 */

	/* scalar tail: 0..3 remaining k values */
	test	%rax, %rax
	jz	.Lblk4_update
.Lblk4_scalar:
	vmovsd	(%rbx), %xmm1		/* L[k,i] */

	vmovsd	(%r11), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm8,  %xmm8

	vmovsd	(%r12), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm10, %xmm10

	vmovsd	(%r13), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm12, %xmm12

	vmovsd	(%r14), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm14, %xmm14

	add	$8, %rbx
	add	$8, %r11
	add	$8, %r12
	add	$8, %r13
	add	$8, %r14
	dec	%rax
	jnz	.Lblk4_scalar

.Lblk4_update:
	lea	(%r9,%r10,8), %rax	/* &x0[i] */

	vmovsd	(%rax), %xmm4
	vaddsd	%xmm8, %xmm4, %xmm4
	vmulsd	%xmm0, %xmm4, %xmm4
	vmovsd	%xmm4, (%rax)

	add	%r15, %rax
	vmovsd	(%rax), %xmm4
	vaddsd	%xmm10, %xmm4, %xmm4
	vmulsd	%xmm0, %xmm4, %xmm4
	vmovsd	%xmm4, (%rax)

	add	%r15, %rax
	vmovsd	(%rax), %xmm4
	vaddsd	%xmm12, %xmm4, %xmm4
	vmulsd	%xmm0, %xmm4, %xmm4
	vmovsd	%xmm4, (%rax)

	add	%r15, %rax
	vmovsd	(%rax), %xmm4
	vaddsd	%xmm14, %xmm4, %xmm4
	vmulsd	%xmm0, %xmm4, %xmm4
	vmovsd	%xmm4, (%rax)

	/* advance L pointer to &L[i+2, i+1]: rbx has advanced by n*8,
	   total needed is (dim+1)*8 = (n+i+2)*8 */
	lea	16(%rbx,%r10,8), %rbx

	inc	%r10
	cmp	%rcx, %r10
	jb	.Lblk4_row

	add	$4, %r8
	jmp	.Lblk4_test

/* ------------------------------------------------------------------ */
/* Remainder: single column at a time.                                */
/* ------------------------------------------------------------------ */
.Lblk1_test:
	cmp	%rsi, %r8
	jae	.Ldone

	mov	%r8, %r9
	imul	%rcx, %r9		/* r9 = j * dim (elements) */
	lea	(%rdi,%r9,8), %r9	/* r9 = &X[0, j] */
	lea	8(%rdx), %rbx		/* rbx = &L[1,0] (i = 0) */
	xor	%r10d, %r10d		/* r10 = i */

	.p2align	4
.Lblk1_row:
	mov	%rcx, %rax
	sub	%r10, %rax
	dec	%rax			/* rax = n = dim-1-i */

	lea	8(%r9,%r10,8), %r11	/* r11 = &x[i+1] */

	vxorpd	%ymm8, %ymm8, %ymm8
	vxorpd	%ymm9, %ymm9, %ymm9

	cmp	$8, %rax
	jb	.Lblk1_tail4
	.p2align	4
.Lblk1_loop8:
	vmovupd	(%rbx),   %ymm6
	vmovupd	32(%rbx), %ymm7
	vmovupd	(%r11),   %ymm1
	vmovupd	32(%r11), %ymm2
	vmulpd	%ymm1, %ymm6, %ymm1
	vmulpd	%ymm2, %ymm7, %ymm2
	vaddpd	%ymm1, %ymm8, %ymm8
	vaddpd	%ymm2, %ymm9, %ymm9
	add	$64, %rbx
	add	$64, %r11
	sub	$8, %rax
	cmp	$8, %rax
	jae	.Lblk1_loop8

.Lblk1_tail4:
	cmp	$4, %rax
	jb	.Lblk1_hsum
	vmovupd	(%rbx), %ymm6
	vmovupd	(%r11), %ymm1
	vmulpd	%ymm1, %ymm6, %ymm1
	vaddpd	%ymm1, %ymm8, %ymm8
	add	$32, %rbx
	add	$32, %r11
	sub	$4, %rax

.Lblk1_hsum:
	vaddpd	%ymm9, %ymm8, %ymm8
	vextractf128	$1, %ymm8, %xmm1
	vaddpd	%xmm1, %xmm8, %xmm8
	vhaddpd	%xmm8, %xmm8, %xmm8	/* xmm8[0] = sum */

	test	%rax, %rax
	jz	.Lblk1_update
.Lblk1_scalar:
	vmovsd	(%rbx), %xmm1
	vmulsd	(%r11), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm8, %xmm8
	add	$8, %rbx
	add	$8, %r11
	dec	%rax
	jnz	.Lblk1_scalar

.Lblk1_update:
	vmovsd	(%r9,%r10,8), %xmm4
	vaddsd	%xmm8, %xmm4, %xmm4
	vmulsd	%xmm0, %xmm4, %xmm4
	vmovsd	%xmm4, (%r9,%r10,8)

	lea	16(%rbx,%r10,8), %rbx	/* &L[i+2, i+1] */

	inc	%r10
	cmp	%rcx, %r10
	jb	.Lblk1_row

	inc	%r8
	jmp	.Lblk1_test

.Ldone:
	vzeroupper
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	ret

	.size	tri_left_apply, .-tri_left_apply

	.section	.note.GNU-stack,"",@progbits

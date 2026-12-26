/*
 * void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A);
 *
 *   x1[i] += sum_j A[i][j] * y_1[j]      (rows of A, row-major layout)
 *   x2[i] += sum_j A[j][i] * y_2[j]      (columns of A)
 *
 * System V AMD64:  rdi=n rsi=x1 rdx=x2 rcx=y_1 r8=y_2 r9=A
 * x86-64 GNU assembler, AT&T syntax. SSE2/AVX/AVX2 only (no FMA, no AVX-512).
 */

	.text
	.globl	mvt
	.type	mvt, @function
mvt:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%r9,  %rbx		/* %rbx = A                */
	movq	%rdi, %r12		/* %r12 = n                */
	movq	%rdx, %r13		/* %r13 = x2               */
	movq	%r8,  %r14		/* %r14 = y_2              */
	movq	%rdi, %r15
	salq	$3,   %r15		/* %r15 = 8*n (row stride) */

	movq	%r12, %r8
	andq	$-16, %r8		/* %r8  = n & ~15   (j16)  */
	movq	%r12, %r10
	andq	$-4,  %r10		/* %r10 = n & ~3    (j4)   */

	xorl	%edi, %edi		/* i = 0                  */
	movq	%rbx, %r9		/* %r9 = pointer to row i  */
					/* %rsi = &x1[i], %rcx = y_1 */

/* ------------------------------------------------------------------ *
 *  loop 1:  x1[i] += dot(row i of A, y_1)
 * ------------------------------------------------------------------ */
	.p2align 4
.Lrow_loop:
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3
	vxorpd	%ymm4, %ymm4, %ymm4
	vxorpd	%ymm5, %ymm5, %ymm5

	xorl	%eax, %eax		/* j = 0 */
	testq	%r8, %r8
	jz	.Lrow_v4

	.p2align 4
.Lrow_v16:				/* 16 elements per iteration */
	vmovupd	(%r9,%rax,8), %ymm8
	vmovupd	(%rcx,%rax,8), %ymm9
	vmulpd	%ymm9, %ymm8, %ymm8
	vaddpd	%ymm8, %ymm0, %ymm0

	vmovupd	32(%r9,%rax,8), %ymm8
	vmovupd	32(%rcx,%rax,8), %ymm9
	vmulpd	%ymm9, %ymm8, %ymm8
	vaddpd	%ymm8, %ymm1, %ymm1

	vmovupd	64(%r9,%rax,8), %ymm8
	vmovupd	64(%rcx,%rax,8), %ymm9
	vmulpd	%ymm9, %ymm8, %ymm8
	vaddpd	%ymm8, %ymm2, %ymm2

	vmovupd	96(%r9,%rax,8), %ymm8
	vmovupd	96(%rcx,%rax,8), %ymm9
	vmulpd	%ymm9, %ymm8, %ymm8
	vaddpd	%ymm8, %ymm3, %ymm3

	addq	$16, %rax
	cmpq	%r8, %rax
	jb	.Lrow_v16

.Lrow_v4:				/* trailing groups of 4 */
	cmpq	%r10, %rax
	jae	.Lrow_scal
	.p2align 4
.Lrow_v4_loop:
	vmovupd	(%r9,%rax,8), %ymm8
	vmovupd	(%rcx,%rax,8), %ymm9
	vmulpd	%ymm9, %ymm8, %ymm8
	vaddpd	%ymm8, %ymm4, %ymm4
	addq	$4, %rax
	cmpq	%r10, %rax
	jb	.Lrow_v4_loop

.Lrow_scal:				/* last 0..3 elements */
	cmpq	%r12, %rax
	jae	.Lrow_fold
	.p2align 4
.Lrow_scal_loop:
	vmovsd	(%r9,%rax,8), %xmm8
	vmovsd	(%rcx,%rax,8), %xmm9
	vmulsd	%xmm9, %xmm8, %xmm8
	vaddsd	%xmm8, %xmm5, %xmm5
	addq	$1, %rax
	cmpq	%r12, %rax
	jb	.Lrow_scal_loop

.Lrow_fold:				/* reduce to one double */
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm4, %ymm0, %ymm0
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vpermilpd	$1, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vaddsd	%xmm5, %xmm0, %xmm0
	vaddsd	(%rsi), %xmm0, %xmm0	/* x1[i] + sum */
	vmovsd	%xmm0, (%rsi)

	addq	$8, %rsi		/* next x1 element */
	addq	%r15, %r9		/* next row of A   */
	addq	$1, %rdi
	cmpq	%r12, %rdi
	jb	.Lrow_loop

/* ------------------------------------------------------------------ *
 *  loop 2:  x2[i] += dot(column i of A, y_2)
 *  processed in blocks of columns; the inner loop streams row slices
 *  of A so every vector load is contiguous and strictly in bounds.
 * ------------------------------------------------------------------ */
	xorl	%edi, %edi		/* i0 = first column of the block */

/* ---- 16-column blocks ------------------------------------------- */
	.p2align 4
.Lb16_check:
	movq	%r12, %rax
	subq	%rdi, %rax		/* remaining = n - i0 */
	cmpq	$16, %rax
	jl	.Lb8_check

	leaq	(%rbx,%rdi,8), %rdx	/* &A[0][i0] */
	movq	%r14, %rsi		/* y_2 */
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3
	xorl	%eax, %eax		/* j = 0 */
	.p2align 4
.Lb16_rows:
	vbroadcastsd	(%rsi), %ymm8
	vmovupd	(%rdx), %ymm9
	vmovupd	32(%rdx), %ymm10
	vmovupd	64(%rdx), %ymm11
	vmovupd	96(%rdx), %ymm12
	vmulpd	%ymm8, %ymm9, %ymm9
	vaddpd	%ymm9, %ymm0, %ymm0
	vmulpd	%ymm8, %ymm10, %ymm10
	vaddpd	%ymm10, %ymm1, %ymm1
	vmulpd	%ymm8, %ymm11, %ymm11
	vaddpd	%ymm11, %ymm2, %ymm2
	vmulpd	%ymm8, %ymm12, %ymm12
	vaddpd	%ymm12, %ymm3, %ymm3
	addq	$8, %rsi
	addq	%r15, %rdx
	addq	$1, %rax
	cmpq	%r12, %rax
	jb	.Lb16_rows

	leaq	(%r13,%rdi,8), %rsi	/* &x2[i0] */
	vmovupd	(%rsi), %ymm9
	vmovupd	32(%rsi), %ymm10
	vmovupd	64(%rsi), %ymm11
	vmovupd	96(%rsi), %ymm12
	vaddpd	%ymm0, %ymm9, %ymm9
	vaddpd	%ymm1, %ymm10, %ymm10
	vaddpd	%ymm2, %ymm11, %ymm11
	vaddpd	%ymm3, %ymm12, %ymm12
	vmovupd	%ymm9, (%rsi)
	vmovupd	%ymm10, 32(%rsi)
	vmovupd	%ymm11, 64(%rsi)
	vmovupd	%ymm12, 96(%rsi)
	addq	$16, %rdi
	jmp	.Lb16_check

/* ---- 8-column blocks -------------------------------------------- */
	.p2align 4
.Lb8_check:
	movq	%r12, %rax
	subq	%rdi, %rax
	cmpq	$8, %rax
	jl	.Lb4_check

	leaq	(%rbx,%rdi,8), %rdx
	movq	%r14, %rsi
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	xorl	%eax, %eax
	.p2align 4
.Lb8_rows:
	vbroadcastsd	(%rsi), %ymm8
	vmovupd	(%rdx), %ymm9
	vmovupd	32(%rdx), %ymm10
	vmulpd	%ymm8, %ymm9, %ymm9
	vaddpd	%ymm9, %ymm0, %ymm0
	vmulpd	%ymm8, %ymm10, %ymm10
	vaddpd	%ymm10, %ymm1, %ymm1
	addq	$8, %rsi
	addq	%r15, %rdx
	addq	$1, %rax
	cmpq	%r12, %rax
	jb	.Lb8_rows

	leaq	(%r13,%rdi,8), %rsi
	vmovupd	(%rsi), %ymm9
	vmovupd	32(%rsi), %ymm10
	vaddpd	%ymm0, %ymm9, %ymm9
	vaddpd	%ymm1, %ymm10, %ymm10
	vmovupd	%ymm9, (%rsi)
	vmovupd	%ymm10, 32(%rsi)
	addq	$8, %rdi
	jmp	.Lb8_check

/* ---- 4-column blocks -------------------------------------------- */
	.p2align 4
.Lb4_check:
	movq	%r12, %rax
	subq	%rdi, %rax
	cmpq	$4, %rax
	jl	.Lcol_tail_check

	leaq	(%rbx,%rdi,8), %rdx
	movq	%r14, %rsi
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%eax, %eax
	.p2align 4
.Lb4_rows:
	vbroadcastsd	(%rsi), %ymm8
	vmovupd	(%rdx), %ymm9
	vmulpd	%ymm8, %ymm9, %ymm9
	vaddpd	%ymm9, %ymm0, %ymm0
	addq	$8, %rsi
	addq	%r15, %rdx
	addq	$1, %rax
	cmpq	%r12, %rax
	jb	.Lb4_rows

	leaq	(%r13,%rdi,8), %rsi
	vmovupd	(%rsi), %ymm9
	vaddpd	%ymm0, %ymm9, %ymm9
	vmovupd	%ymm9, (%rsi)
	addq	$4, %rdi
	jmp	.Lb4_check

/* ---- remaining 0..3 columns, fully scalar ------------------------ */
	.p2align 4
.Lcol_tail_check:
	cmpq	%r12, %rdi
	jae	.Ldone

	leaq	(%rbx,%rdi,8), %rdx	/* &A[0][i] */
	movq	%r14, %rsi		/* y_2 */
	vxorpd	%xmm0, %xmm0, %xmm0
	xorl	%eax, %eax		/* j = 0 */
	.p2align 4
.Lcol_tail_rows:
	vmovsd	(%rdx), %xmm8
	vmovsd	(%rsi), %xmm9
	vmulsd	%xmm9, %xmm8, %xmm8
	vaddsd	%xmm8, %xmm0, %xmm0
	addq	%r15, %rdx		/* down the column: +8*n */
	addq	$8, %rsi
	addq	$1, %rax
	cmpq	%r12, %rax
	jb	.Lcol_tail_rows

	vaddsd	(%r13,%rdi,8), %xmm0, %xmm0	/* x2[i] + sum */
	vmovsd	%xmm0, (%r13,%rdi,8)
	addq	$1, %rdi
	jmp	.Lcol_tail_check

/* ------------------------------------------------------------------ */
.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	mvt, .-mvt

	.section	.note.GNU-stack,"",@progbits

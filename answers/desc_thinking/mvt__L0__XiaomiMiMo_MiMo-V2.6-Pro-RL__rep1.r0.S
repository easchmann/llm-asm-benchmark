/* mvt.s -  x86-64, System V ABI, GNU assembler (AT&T syntax)
 *
 *   void mvt(long n, double *x1, double *x2,
 *            const double *y_1, const double *y_2, const double *A);
 *
 *   pass 1 :  x1[i] += sum_j A[i*n + j] * y_1[j]     (row major dot product)
 *   pass 2 :  x2[i] += sum_j A[j*n + i] * y_2[j]     (column of A)
 *
 * Uses AVX/AVX2 only (no AVX-512).
 */

	.file	"mvt.s"
	.text
	.p2align 4,,15
	.globl	mvt
	.type	mvt, @function
mvt:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$8, %rsp			/* keep %rsp 16-byte aligned */

	/* arguments: n=%rdi  x1=%rsi  x2=%rdx  y_1=%rcx  y_2=%r8  A=%r9 */
	movq	%rdi, %r15			/* r15 = n   */
	movq	%rsi, %rbx			/* rbx = x1  */
	movq	%rdx, %rbp			/* rbp = x2  */
	movq	%rcx, %r13			/* r13 = y_1 */
	movq	%r8,  %r14			/* r14 = y_2 */
	movq	%r9,  %r12			/* r12 = A   */

	movq	%r15, %r9
	shlq	$3, %r9				/* r9 = 8*n  (row/step stride in bytes) */

	/* -----------------------------------------------------------------
	 * pass 1:  x1[i] += sum_j A[i*n+j] * y_1[j]
	 * ----------------------------------------------------------------- */
	xorq	%rax, %rax			/* i = 0 */
	movq	%r12, %r10			/* r10 = &A[i*n] (running) */
.Lrow:
	vxorpd	%ymm0, %ymm0, %ymm0		/* 4 accumulators    */
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3
	vxorpd	%xmm4, %xmm4, %xmm4		/* scalar remainder  */

	movq	%r13, %rsi			/* rsi = y_1 (running) */
	movq	%r10, %rdx			/* rdx = A row (running) */

	movq	%r15, %rdi
	shrq	$4, %rdi			/* # of groups of 16 elements */
	jz	.Lrow_chunks
.Lrow_j16:
	vmovupd	0(%rdx), %ymm5
	vmovupd	32(%rdx), %ymm6
	vmovupd	64(%rdx), %ymm7
	vmovupd	96(%rdx), %ymm8
	vfmadd231pd 0(%rsi), %ymm5, %ymm0
	vfmadd231pd 32(%rsi), %ymm6, %ymm1
	vfmadd231pd 64(%rsi), %ymm7, %ymm2
	vfmadd231pd 96(%rsi), %ymm8, %ymm3
	addq	$128, %rdx
	addq	$128, %rsi
	decq	%rdi
	jnz	.Lrow_j16

.Lrow_chunks:					/* 0..3 leftover 4-element pieces */
	movq	%r15, %rdi
	shrq	$2, %rdi
	andq	$3, %rdi
	jz	.Lrow_tail
.Lrow_j4:
	vmovupd	(%rdx), %ymm5
	vfmadd231pd (%rsi), %ymm5, %ymm0
	addq	$32, %rdx
	addq	$32, %rsi
	decq	%rdi
	jnz	.Lrow_j4

.Lrow_tail:					/* 0..3 scalar elements */
	movq	%r15, %rdi
	andq	$3, %rdi
	jz	.Lrow_sum
.Lrow_j1:
	vmovsd	(%rdx), %xmm5
	vfmadd231sd (%rsi), %xmm5, %xmm4
	addq	$8, %rdx
	addq	$8, %rsi
	decq	%rdi
	jnz	.Lrow_j1

.Lrow_sum:					/* horizontal reduction */
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vpermilpd $1, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vaddsd	%xmm4, %xmm0, %xmm0
	vaddsd	(%rbx,%rax,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%rbx,%rax,8)

	addq	%r9, %r10			/* next row of A */
	incq	%rax
	cmpq	%r15, %rax
	jl	.Lrow

	/* -----------------------------------------------------------------
	 * pass 2:  x2[i] += sum_j A[j*n+i] * y_2[j]
	 * Walk A along rows (contiguous) while handling 8 / 4 / 1 columns.
	 * ----------------------------------------------------------------- */
	xorq	%r11, %r11			/* i0 = first column of the block */

.Lgrp8:
	movq	%r15, %rdi
	subq	%r11, %rdi			/* remaining columns */
	cmpq	$8, %rdi
	jl	.Lgrp4

	vxorpd	%ymm0, %ymm0, %ymm0		/* cols i0..i0+3 */
	vxorpd	%ymm1, %ymm1, %ymm1		/* cols i0+4..i0+7 */
	leaq	(%r12,%r11,8), %rdx		/* &A[i0]   */
	leaq	32(%rdx), %r10			/* &A[i0+4] */
	movq	%r14, %r8			/* y_2 */
	movq	%r15, %rcx			/* j counter */
.Lj8:
	vmovupd	(%rdx), %ymm2
	vmovupd	(%r10), %ymm3
	vbroadcastsd (%r8), %ymm4
	vfmadd231pd %ymm4, %ymm2, %ymm0
	vfmadd231pd %ymm4, %ymm3, %ymm1
	addq	%r9, %rdx
	addq	%r9, %r10
	addq	$8, %r8
	decq	%rcx
	jnz	.Lj8

	vaddpd	(%rbp,%r11,8), %ymm0, %ymm0
	vmovupd	%ymm0, (%rbp,%r11,8)
	vaddpd	32(%rbp,%r11,8), %ymm1, %ymm1
	vmovupd	%ymm1, 32(%rbp,%r11,8)
	addq	$8, %r11
	jmp	.Lgrp8

.Lgrp4:
	movq	%r15, %rdi
	subq	%r11, %rdi
	cmpq	$4, %rdi
	jl	.Lcols

	vxorpd	%ymm0, %ymm0, %ymm0
	leaq	(%r12,%r11,8), %rdx
	movq	%r14, %r8
	movq	%r15, %rcx
.Lj4:
	vmovupd	(%rdx), %ymm2
	vbroadcastsd (%r8), %ymm4
	vfmadd231pd %ymm4, %ymm2, %ymm0
	addq	%r9, %rdx
	addq	$8, %r8
	decq	%rcx
	jnz	.Lj4

	vaddpd	(%rbp,%r11,8), %ymm0, %ymm0
	vmovupd	%ymm0, (%rbp,%r11,8)
	addq	$4, %r11
	jmp	.Lgrp4

.Lcols:						/* remaining 1..3 columns */
	cmpq	%r15, %r11
	jge	.Ldone
.Lcol:
	vxorpd	%xmm0, %xmm0, %xmm0
	leaq	(%r12,%r11,8), %rdx		/* &A[i] */
	movq	%r14, %r8
	movq	%r15, %rcx
.Lj1:
	vmovsd	(%rdx), %xmm1
	vfmadd231sd (%r8), %xmm1, %xmm0
	addq	%r9, %rdx
	addq	$8, %r8
	decq	%rcx
	jnz	.Lj1
	vaddsd	(%rbp,%r11,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%rbp,%r11,8)
	incq	%r11
	cmpq	%r15, %r11
	jl	.Lcol

.Ldone:
	vzeroupper
	addq	$8, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	mvt, .-mvt
	.section	.note.GNU-stack,"",@progbits

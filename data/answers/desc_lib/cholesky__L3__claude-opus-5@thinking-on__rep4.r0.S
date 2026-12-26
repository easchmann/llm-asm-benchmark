/* call-id: 287719 */
/* long cholesky(long n, double *A)
 *   rdi = n, rsi = A (row-major n x n)
 *   Left-looking Cholesky: for each column j,
 *       d        = A[j][j] - sum_{k<j} A[j][k]^2        (must be > 0)
 *       L[j][j]  = sqrt(d)
 *       L[i][j]  = (A[i][j] - sum_{k<j} A[i][k]*A[j][k]) / L[j][j]   (i > j)
 *   Returns 0 on success, j+1 for the first failing leading minor.
 */

	.section .rodata
	.align	8
.Lone:
	.double	1.0

	.text
	.globl	cholesky
	.type	cholesky, @function

/* ---------------------------------------------------------------
 * DOT: xmm0 = sum_{k=0}^{rcx-1} ((double*)rax)[k] * ((double*)rdx)[k]
 * clobbers: r8, r9, ymm0, ymm1, ymm2, ymm6
 * preserves: rax, rdx, rcx, rbx, r11..r15, xmm3, xmm4, xmm5
 * --------------------------------------------------------------- */
.macro DOT
	vxorpd	%xmm0, %xmm0, %xmm0		/* zeroes full ymm0 */
	vxorpd	%xmm6, %xmm6, %xmm6
	xorq	%r9, %r9
	movq	%rcx, %r8
	andq	$-8, %r8
	jz	2f
1:	vmovupd	(%rax,%r9,8), %ymm1
	vmulpd	(%rdx,%r9,8), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	32(%rax,%r9,8), %ymm2
	vmulpd	32(%rdx,%r9,8), %ymm2, %ymm2
	vaddpd	%ymm2, %ymm6, %ymm6
	addq	$8, %r9
	cmpq	%r8, %r9
	jb	1b
2:	movq	%rcx, %r8
	andq	$-4, %r8
	cmpq	%r8, %r9
	jae	3f
	vmovupd	(%rax,%r9,8), %ymm1
	vmulpd	(%rdx,%r9,8), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %r9
3:	vaddpd	%ymm6, %ymm0, %ymm0
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	cmpq	%rcx, %r9
	jae	5f
4:	vmovsd	(%rax,%r9,8), %xmm1
	vmulsd	(%rdx,%r9,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%r9
	cmpq	%rcx, %r9
	jb	4b
5:
.endm

cholesky:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r15			/* n */
	movq	%rdi, %r11
	shlq	$3, %r11			/* row stride in bytes */
	xorq	%rbx, %rbx			/* j = 0 */
	movq	%rsi, %r12			/* rowj = A + j*stride */

	testq	%r15, %r15
	jle	.Ldone_ok

.Ljloop:
	/* ---- diagonal element -------------------------------- */
	movq	%r12, %rax
	movq	%r12, %rdx
	movq	%rbx, %rcx
	DOT					/* xmm0 = sum_{k<j} A[j][k]^2 */

	vmovsd	(%r12,%rbx,8), %xmm4
	vsubsd	%xmm0, %xmm4, %xmm4		/* d = A[j][j] - sum */
	vxorpd	%xmm5, %xmm5, %xmm5
	vcomisd	%xmm5, %xmm4			/* d > 0 ? (NaN -> fail) */
	jbe	.Lfail

	vsqrtsd	%xmm4, %xmm4, %xmm4
	vmovsd	%xmm4, (%r12,%rbx,8)		/* L[j][j] */
	vmovsd	.Lone(%rip), %xmm3
	vdivsd	%xmm4, %xmm3, %xmm3		/* inv = 1 / L[j][j] */

	/* ---- subdiagonal elements of column j ---------------- */
	leaq	1(%rbx), %r13			/* i = j+1 */
	leaq	(%r12,%r11), %r14		/* rowi */
	cmpq	%r15, %r13
	jae	.Lidone
.Liloop:
	movq	%r14, %rax
	movq	%r12, %rdx
	movq	%rbx, %rcx
	DOT					/* sum_{k<j} A[i][k]*A[j][k] */

	vmovsd	(%r14,%rbx,8), %xmm4
	vsubsd	%xmm0, %xmm4, %xmm4
	vmulsd	%xmm3, %xmm4, %xmm4
	vmovsd	%xmm4, (%r14,%rbx,8)		/* L[i][j] */

	addq	%r11, %r14
	incq	%r13
	cmpq	%r15, %r13
	jb	.Liloop
.Lidone:
	addq	%r11, %r12
	incq	%rbx
	cmpq	%r15, %rbx
	jb	.Ljloop

.Ldone_ok:
	xorl	%eax, %eax
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

.Lfail:
	leaq	1(%rbx), %rax			/* j + 1 */
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	cholesky, .-cholesky
	.section .note.GNU-stack,"",@progbits

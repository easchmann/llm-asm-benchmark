	.text
	.globl	trmm
	.type	trmm, @function

/*
 * void trmm(long m, long n, double alpha,
 *           const double *A, double *B)
 *
 * Arguments:
 *   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
 *
 * The computation is vectorized across columns of B.  For every output
 * row, accumulation proceeds in increasing k order, followed by the
 * multiplication by alpha.
 */
trmm:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14

	movq	%rdi, %r12		/* r12 = m */
	movq	%rsi, %r13		/* r13 = n */
	movq	%rdx, %r14
	movq	%rcx, %rbp		/* rbp = address of current B row */

	movq	%rsi, %rdi
	shlq	$3, %rdi		/* rdi = n * 8, B row stride */
	movq	%r12, %rsi
	shlq	$3, %rsi		/* rsi = m * 8, A row stride */

	/* For i = 0, the first A element needed is A[1*m + 0]. */
	addq	%rsi, %r14

	vmovapd	%xmm0, %xmm14		/* scalar alpha */
	vbroadcastsd %xmm0, %ymm15	/* vector alpha */

	xorl	%ebx, %ebx		/* i = 0 */

.Louter:
	/* r8 = m - i - 1, the number of terms in the inner sum. */
	movq	%r12, %r8
	subq	%rbx, %r8
	decq	%r8

	xorl	%ecx, %ecx		/* byte offset of current column */
	movq	%r13, %r9		/* columns remaining in this row */

	cmpq	$4, %r9
	jb	.Lcheck_two

	/* Process four columns at a time. */
.Lfour_columns:
	vmovupd	(%rbp,%rcx), %ymm0

	movq	%r14, %r10		/* &A[(i+1)*m + i] */
	leaq	(%rbp,%rdi), %r11	/* &B[(i+1)*n] */
	movq	%r8, %rdx

	testq	%rdx, %rdx
	je	.Lfour_finish

.Lfour_k:
	vbroadcastsd (%r10), %ymm1
	vmovupd	(%r11,%rcx), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	addq	%rsi, %r10
	addq	%rdi, %r11
	decq	%rdx
	jne	.Lfour_k

.Lfour_finish:
	vmulpd	%ymm15, %ymm0, %ymm0
	vmovupd	%ymm0, (%rbp,%rcx)

	addq	$32, %rcx
	subq	$4, %r9
	cmpq	$4, %r9
	jae	.Lfour_columns

.Lcheck_two:
	cmpq	$2, %r9
	jb	.Lcheck_one

	/* Process a remaining pair of columns. */
	vmovupd	(%rbp,%rcx), %xmm0

	movq	%r14, %r10
	leaq	(%rbp,%rdi), %r11
	movq	%r8, %rdx

	testq	%rdx, %rdx
	je	.Ltwo_finish

.Ltwo_k:
	vmovddup (%r10), %xmm1
	vmovupd	(%r11,%rcx), %xmm2
	vmulpd	%xmm1, %xmm2, %xmm2
	vaddpd	%xmm2, %xmm0, %xmm0

	addq	%rsi, %r10
	addq	%rdi, %r11
	decq	%rdx
	jne	.Ltwo_k

.Ltwo_finish:
	vmulpd	%xmm15, %xmm0, %xmm0
	vmovupd	%xmm0, (%rbp,%rcx)

	addq	$16, %rcx
	subq	$2, %r9

.Lcheck_one:
	testq	%r9, %r9
	je	.Lnext_row

	/* Process the final column, if present. */
	vmovsd	(%rbp,%rcx), %xmm0

	movq	%r14, %r10
	leaq	(%rbp,%rdi), %r11
	movq	%r8, %rdx

	testq	%rdx, %rdx
	je	.Lone_finish

.Lone_k:
	vmovsd	(%r10), %xmm1
	vmovsd	(%r11,%rcx), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0

	addq	%rsi, %r10
	addq	%rdi, %r11
	decq	%rdx
	jne	.Lone_k

.Lone_finish:
	vmulsd	%xmm14, %xmm0, %xmm0
	vmovsd	%xmm0, (%rbp,%rcx)

.Lnext_row:
	incq	%rbx
	addq	%rdi, %rbp		/* next row of B */

	/*
	 * A's first needed element advances from
	 * (i+1)*m+i to (i+2)*m+(i+1), a difference of m+1 elements.
	 */
	leaq	8(%r14,%rsi), %r14

	cmpq	%r12, %rbx
	jl	.Louter

	vzeroupper
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	trmm, .-trmm
	.section	.note.GNU-stack,"",@progbits

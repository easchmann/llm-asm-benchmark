/* trmm(long m, long n, double alpha, const double *A, double *B)
 *
 *   B <- alpha * A^T * B
 *
 * A : m x m, row-major, unit lower triangular.
 *     (i,j) is at A[i*m + j]; the diagonal is implicitly 1 and only the
 *     strict lower part (k > i for element (k,i)) is read.  Everything
 *     else in A is ignored.
 * B : m x n, row-major, read and overwritten in place.
 *
 * Row i of the result is
 *        alpha * ( B[i][:] + sum_{k=i+1..m-1} A[k][i] * B[k][:] )
 * so rows are processed for increasing i: every row k > i that is needed
 * is still untouched when row i is produced.
 */

	.text
	.p2align 4
	.globl	trmm
	.type	trmm, @function
trmm:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	vzeroupper

	/* scalar setup ------------------------------------------------------------ */
	leaq	(,%rsi,8), %r13		/* r13 = 8*n       : byte length of a B row   */
	leaq	(,%rdi,8), %r15		/* r15 = 8*m       : byte stride of an A row   */
	leaq	8(%r15), %r14		/* r14 = 8*(m+1)   : A[i][i] -> A[i+1][i+1]    */

	movq	%rsi, %r12		/* r12 = 8*(n & -4): end of the AVX part       */
	andq	$-4, %r12
	salq	$3, %r12

	movq	%rdi, %rbx		/* rbx = number of rows still to do            */
	movq	%rdx, %rdi		/* rdi = &A[i][i]                              */
	movq	%rcx, %r8		/* r8  = &B[i][0]                              */

	vbroadcastsd %xmm0, %ymm0	/* ymm0 = [alpha alpha alpha alpha]            */

/* ---- for i = 0 .. m-1 ------------------------------------------------------------ */
.Louter:
	testq	%rbx, %rbx
	je	.Ldone

	leaq	-1(%rbx), %r11		/* r11 = number of k rows (k = i+1 .. m-1)     */
	leaq	(%rdi,%r15), %rax	/* rax = &A[i+1][i]                            */
	leaq	(%r8,%r13), %r10	/* r10 = &B[i+1][0]                            */

/* ---- for k = i+1 .. m-1 : B[i][:] += A[k][i] * B[k][:] ---------------------------- */
.Lkloop:
	testq	%r11, %r11
	je	.Lkdone

	vbroadcastsd (%rax), %ymm2	/* ymm2 = A[k][i] broadcast                    */

	xorq	%rcx, %rcx		/* rcx = byte offset inside the rows           */

/* 4 doubles at a time */
.Lvadd:
	cmpq	%r12, %rcx
	jae	.Lsadd
	vmovupd	(%r8,%rcx), %ymm3
	vmovupd	(%r10,%rcx), %ymm4
	vmulpd	%ymm2, %ymm4, %ymm4
	vaddpd	%ymm3, %ymm4, %ymm3
	vmovupd	%ymm3, (%r8,%rcx)
	addq	$32, %rcx
	jmp	.Lvadd

/* scalar tail */
.Lsadd:
	cmpq	%r13, %rcx
	jae	.Lknxt
	vmovsd	(%r8,%rcx), %xmm3
	vmovsd	(%r10,%rcx), %xmm4
	vmulsd	%xmm2, %xmm4, %xmm4
	vaddsd	%xmm3, %xmm4, %xmm3
	vmovsd	%xmm3, (%r8,%rcx)
	addq	$8, %rcx
	jmp	.Lsadd

.Lknxt:
	addq	%r15, %rax		/* next row of A, same column i                */
	addq	%r13, %r10		/* next row of B                               */
	decq	%r11
	jmp	.Lkloop

/* ---- B[i][:] *= alpha -------------------------------------------------------- */
.Lkdone:
	xorq	%rcx, %rcx

.Lvmul:
	cmpq	%r12, %rcx
	jae	.Lsmul
	vmovupd	(%r8,%rcx), %ymm3
	vmulpd	%ymm0, %ymm3, %ymm3
	vmovupd	%ymm3, (%r8,%rcx)
	addq	$32, %rcx
	jmp	.Lvmul

.Lsmul:
	cmpq	%r13, %rcx
	jae	.Linxt
	vmovsd	(%r8,%rcx), %xmm3
	vmulsd	%xmm0, %xmm3, %xmm3
	vmovsd	%xmm3, (%r8,%rcx)
	addq	$8, %rcx
	jmp	.Lsmul

.Linxt:
	addq	%r14, %rdi		/* &A[i+1][i+1]                                */
	addq	%r13, %r8		/* &B[i+1][0]                                  */
	decq	%rbx
	jmp	.Louter

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	trmm, .-trmm
	.section	.note.GNU-stack,"",@progbits

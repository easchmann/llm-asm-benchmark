	.file	"mvt.S"
	.text
	.globl	mvt
	.type	mvt, @function

/*
 * void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A);
 *
 * SysV AMD64: rdi=n, rsi=x1, rdx=x2, rcx=y_1, r8=y_2, r9=A
 *
 * A is row-major with each row padded to a 32-byte boundary:
 *   rowbytes = ((n*8 + 31) & ~31)
 *   A[i,j]   = A[i*rowbytes/8 + j]
 *
 *   x1[i] += sum_j A[i,j] * y_1[j]        (= A * y_1)
 *   x2[j] += sum_i A[i,j] * y_2[i]        (= A^T * y_2)
 *
 * The two updates share the same traversal of A.
 */
mvt:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %rbp		/* n       */
	movq	%rsi, %r12		/* x1      */
	movq	%rdx, %r13		/* x2      */
	movq	%rcx, %r14		/* y_1     */
	movq	%r8 , %r15		/* y_2     */

	/* rowbytes = ((n*8) + 31) & ~31 */
	leaq	0(,%rdi,8), %rax
	addq	$31, %rax
	andq	$-32, %rax
	movq	%rax, %r8		/* r8 = rowbytes */

	movq	%r9, %rbx		/* rbx = A row pointer */

.Lrow:
	/* ---------- x1[i] += y_1 . row_i ---------- */
	vpxor	%ymm0, %ymm0, %ymm0	/* 4-lane accumulator   */
	vpxor	%ymm11, %ymm11, %ymm11	/* scalar-tail accumulator */

	movq	%rbp, %rax
	shrq	$2, %rax		/* n / 4               */
	xorq	%rdx, %rdx		/* j index             */
	testq	%rax, %rax
	jz	.Ldot_tail
	movq	%rax, %rcx

.Ldot_vec:
	vmovupd	(%rbx,%rdx,8), %ymm1
	vmovupd	(%r14,%rdx,8), %ymm2
	vfmadd231pd	%ymm1, %ymm2, %ymm0
	addq	$4, %rdx
	subq	$1, %rcx
	jnz	.Ldot_vec

.Ldot_tail:
	movq	%rbp, %rcx
	andq	$3, %rcx		/* n % 4               */
	jz	.Ldot_sum

.Ldot_scalar:
	vmovsd	(%rbx,%rdx,8), %xmm1
	vmovsd	(%r14,%rdx,8), %xmm2
	vfmadd231sd	%xmm1, %xmm2, %xmm11
	addq	$1, %rdx
	subq	$1, %rcx
	jnz	.Ldot_scalar

.Ldot_sum:
	vextractf128	$1, %ymm0, %xmm4
	vaddpd	%xmm4, %xmm0, %xmm4
	vhaddpd	%xmm4, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm11, %xmm4
	vaddsd	(%r12), %xmm4, %xmm4
	vmovsd	%xmm4, (%r12)

	/* ---------- x2 += y_2[i] * row_i ---------- */
	vmovsd	(%r15), %xmm5
	vbroadcastsd	%xmm5, %ymm6

	movq	%rbp, %rax
	shrq	$2, %rax
	xorq	%rdx, %rdx
	testq	%rax, %rax
	jz	.Lmul_tail
	movq	%rax, %rcx

.Lmul_vec:
	vmovupd	(%r13,%rdx,8), %ymm7
	vmovupd	(%rbx,%rdx,8), %ymm8
	vfmadd231pd	%ymm8, %ymm6, %ymm7
	vmovupd	%ymm7, (%r13,%rdx,8)
	addq	$4, %rdx
	subq	$1, %rcx
	jnz	.Lmul_vec

.Lmul_tail:
	movq	%rbp, %rcx
	andq	$3, %rcx
	jz	.Lrow_next

.Lmul_scalar:
	vmovsd	(%r13,%rdx,8), %xmm7
	vmovsd	(%rbx,%rdx,8), %xmm8
	vfmadd231sd	%xmm8, %xmm5, %xmm7
	vmovsd	%xmm7, (%r13,%rdx,8)
	addq	$1, %rdx
	subq	$1, %rcx
	jnz	.Lmul_scalar

.Lrow_next:
	addq	$8, %r12		/* x1  ++          */
	addq	$8, %r15		/* y_2 ++          */
	addq	%r8, %rbx		/* next A row      */
	subq	$1, %rbp
	jnz	.Lrow

	vzeroupper

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	mvt, .-mvt

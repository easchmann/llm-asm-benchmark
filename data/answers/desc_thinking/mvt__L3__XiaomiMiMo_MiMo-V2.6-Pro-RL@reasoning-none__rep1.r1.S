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
 * A is dense row-major: A[i,j] == A[i*n + j].
 *
 *   x1[i] += sum_j A[i,j] * y_1[j]        (= A   * y_1)
 *   x2[j] += sum_i A[i,j] * y_2[i]        (= A^T * y_2)
 */
mvt:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r15		/* n          */
	movq	%rsi, %r12		/* x1 walk    */
	movq	%rdx, %r13		/* x2         */
	movq	%rcx, %r14		/* y_1        */
	movq	%r8 , %r10		/* y_2 walk   */
	movq	%r9 , %rbx		/* A row walk */

	leaq	(,%r15,8), %r8		/* rowbytes = n*8 */

.Lrow:
	/* ---------- x1[i] += dot(row_i, y_1) ---------- */
	vpxor	%xmm0, %xmm0, %xmm0
	vpxor	%xmm3, %xmm3, %xmm3

	movq	%r15, %rax
	shrq	$2, %rax
	xorq	%rdx, %rdx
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
	movq	%r15, %rcx
	andq	$3, %rcx
	jz	.Ldot_sum

.Ldot_scalar:
	vmovsd	(%rbx,%rdx,8), %xmm1
	vmovsd	(%r14,%rdx,8), %xmm2
	vfmadd231sd	%xmm1, %xmm2, %xmm3
	addq	$1, %rdx
	subq	$1, %rcx
	jnz	.Ldot_scalar

.Ldot_sum:
	vextractf128	$1, %ymm0, %xmm4
	vaddpd	%xmm4, %xmm0, %xmm4
	vhaddpd	%xmm4, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm4
	vaddsd	(%r12), %xmm4, %xmm4
	vmovsd	%xmm4, (%r12)

	/* ---------- x2 += y_2[i] * row_i ---------- */
	vmovsd	(%r10), %xmm5
	vbroadcastsd	%xmm5, %ymm6

	movq	%r15, %rax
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
	movq	%r15, %rcx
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
	addq	$8, %r12		/* x1 ++     */
	addq	$8, %r10		/* y_2 ++    */
	addq	%r8, %rbx		/* next row  */
	subq	$1, %r15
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

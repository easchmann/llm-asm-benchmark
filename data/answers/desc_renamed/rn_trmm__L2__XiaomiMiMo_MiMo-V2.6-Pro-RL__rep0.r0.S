/*
 * tri_left_apply(double *X, long cols, const double *L, double factor, long dim)
 *
 *   Computes  X = factor * L^T * X
 *
 *   L is dim x dim, column major, unit lower triangular (only entries with
 *   row > col are used).  X is dim x cols, column major, overwritten in place.
 *
 *   With y = X[:,k] and x = X(:,k) (one column):
 *
 *        y_i = factor * ( x_i + sum_{j>i} L[j][i] * x_j )
 *
 *   Rows are processed with increasing i, so that when row i is written the
 *   rows j >= i are still untouched and hold the original data.
 *
 *   Inner work: groups of 4 rows are accumulated simultaneously (the x_j are
 *   loaded once and used by all 4 rows), 8 elements of j per vector step with
 *   8 FMA chains (AVX2 / FMA3, 4 doubles per YMM).
 *
 *   Register map (SysV):
 *     rdi = X (current column)   rsi = columns left   rdx = L
 *     rcx = dim                  rbx = s = 8*dim      r9 = 2s   r10 = 3s
 *     r11 = &X[i][k]             r8   = &L[i][i]      r15 = rows left
 *     r12 / r13 = running pointers, rax = element counter, xmm15 = factor
 */

	.text
	.globl	tri_left_apply
	.type	tri_left_apply, @function
	.p2align	4
tri_left_apply:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r15

	/* rdi = X, rsi = cols, rdx = L, xmm0 = factor, rcx = dim */
	vmovapd	%xmm0, %xmm15		/* xmm15 = factor */

	testq	%rsi, %rsi
	jle	.Lret
	testq	%rcx, %rcx
	jle	.Lret

	movq	%rcx, %rbx
	salq	$3, %rbx		/* rbx  = s = 8*dim  */
	leaq	(%rbx,%rbx), %r9	/* r9   = 2s */
	leaq	(%rbx,%r9), %r10	/* r10  = 3s */

	.p2align	4
.Lcol:
	movq	%rdi, %r11		/* r11  = &X[0][k]  */
	movq	%rdx, %r8		/* r8   = &L[i][i]  (i = 0 here) */
	movq	%rcx, %r15		/* r15  = rows left */

	cmpq	$4, %r15
	jl	.Lr1_head

	/* ---------------- block of 4 rows ---------------- */
	.p2align	4
.Lr4:
	vxorpd	%ymm7, %ymm7, %ymm7	/* a0 */
	vxorpd	%ymm8, %ymm8, %ymm8	/* a1 */
	vxorpd	%ymm9, %ymm9, %ymm9	/* a2 */
	vxorpd	%ymm10, %ymm10, %ymm10	/* a3 */

	/*
	 * c_p = sum_{q>p} L[i0+q][i0+p] * x[i0+q]   (rows inside the block,
	 * still holding their original values)
	 */
	vmovsd	8(%r11), %xmm1		/* x1  */
	vmovsd	16(%r11), %xmm2		/* x2  */
	vmovsd	24(%r11), %xmm3		/* x3  */
	vmovsd	8(%r8), %xmm4		/* L[i0+1][i0] */
	vmulsd	%xmm1, %xmm4, %xmm11
	vmovsd	16(%r8), %xmm5		/* L[i0+2][i0] */
	vfmadd231sd %xmm2, %xmm5, %xmm11
	vmovsd	24(%r8), %xmm6		/* L[i0+3][i0] */
	vfmadd231sd %xmm3, %xmm6, %xmm11	/* xmm11 = c0 */
	vmovsd	16(%r8,%rbx), %xmm5	/* L[i0+2][i0+1] */
	vmulsd	%xmm2, %xmm5, %xmm12
	vmovsd	24(%r8,%rbx), %xmm6	/* L[i0+3][i0+1] */
	vfmadd231sd %xmm3, %xmm6, %xmm12	/* xmm12 = c1 */
	vmovsd	24(%r8,%r9), %xmm6	/* L[i0+3][i0+2] */
	vmulsd	%xmm3, %xmm6, %xmm13	/* xmm13 = c2 */
	vxorpd	%xmm14, %xmm14, %xmm14	/* xmm14 = c3 = 0 */

	leaq	32(%r11), %r12		/* r12 = &x[i0+4]      */
	leaq	32(%r8), %r13		/* r13 = &L[i0+4][i0]  */
	movq	%r15, %rax
	subq	$4, %rax		/* rax = n = rows below the block */

	cmpq	$8, %rax
	jl	.Lr4_stail

	.p2align	4
.Lr4_vec:
	vmovupd	(%r12), %ymm1		/* x[j..j+3]   */
	vmovupd	32(%r12), %ymm2		/* x[j+4..j+7] */
	vfmadd231pd (%r13), %ymm1, %ymm7
	vfmadd231pd 32(%r13), %ymm2, %ymm7
	vfmadd231pd (%r13,%rbx), %ymm1, %ymm8
	vfmadd231pd 32(%r13,%rbx), %ymm2, %ymm8
	vfmadd231pd (%r13,%r9), %ymm1, %ymm9
	vfmadd231pd 32(%r13,%r9), %ymm2, %ymm9
	vfmadd231pd (%r13,%r10), %ymm1, %ymm10
	vfmadd231pd 32(%r13,%r10), %ymm2, %ymm10
	addq	$64, %r12
	addq	$64, %r13
	subq	$8, %rax
	cmpq	$8, %rax
	jge	.Lr4_vec

.Lr4_stail:
	testq	%rax, %rax
	jz	.Lr4_join
.Lr4_sloop:
	vmovsd	(%r12), %xmm1
	vfmadd231sd (%r13), %xmm1, %xmm7
	vfmadd231sd (%r13,%rbx), %xmm1, %xmm8
	vfmadd231sd (%r13,%r9), %xmm1, %xmm9
	vfmadd231sd (%r13,%r10), %xmm1, %xmm10
	addq	$8, %r12
	addq	$8, %r13
	decq	%rax
	jnz	.Lr4_sloop

	/* y_p = factor * ( hsum(a_p) + x_p + c_p ) */
.Lr4_join:
	vextractf128 $1, %ymm7, %xmm4
	vaddpd	%xmm7, %xmm4, %xmm4
	vhaddpd	%xmm4, %xmm4, %xmm4
	vaddsd	(%r11), %xmm4, %xmm4
	vaddsd	%xmm11, %xmm4, %xmm4
	vmulsd	%xmm15, %xmm4, %xmm4
	vmovsd	%xmm4, (%r11)

	vextractf128 $1, %ymm8, %xmm4
	vaddpd	%xmm8, %xmm4, %xmm4
	vhaddpd	%xmm4, %xmm4, %xmm4
	vaddsd	8(%r11), %xmm4, %xmm4
	vaddsd	%xmm12, %xmm4, %xmm4
	vmulsd	%xmm15, %xmm4, %xmm4
	vmovsd	%xmm4, 8(%r11)

	vextractf128 $1, %ymm9, %xmm4
	vaddpd	%xmm9, %xmm4, %xmm4
	vhaddpd	%xmm4, %xmm4, %xmm4
	vaddsd	16(%r11), %xmm4, %xmm4
	vaddsd	%xmm13, %xmm4, %xmm4
	vmulsd	%xmm15, %xmm4, %xmm4
	vmovsd	%xmm4, 16(%r11)

	vextractf128 $1, %ymm10, %xmm4
	vaddpd	%xmm10, %xmm4, %xmm4
	vhaddpd	%xmm4, %xmm4, %xmm4
	vaddsd	24(%r11), %xmm4, %xmm4
	vaddsd	%xmm14, %xmm4, %xmm4
	vmulsd	%xmm15, %xmm4, %xmm4
	vmovsd	%xmm4, 24(%r11)

	/* next block: rows += 4 */
	addq	$32, %r11
	leaq	32(%r8,%rbx,4), %r8	/* &L[i0+4][i0+4] */
	subq	$4, %r15
	cmpq	$4, %r15
	jge	.Lr4

	/* ---------------- remaining rows (0..3) ---------------- */
.Lr1_head:
	testq	%r15, %r15
	jz	.Lcol_next

	.p2align	4
.Lr1:
	vxorpd	%ymm7, %ymm7, %ymm7
	vxorpd	%ymm8, %ymm8, %ymm8
	vxorpd	%ymm9, %ymm9, %ymm9
	vxorpd	%ymm10, %ymm10, %ymm10

	leaq	8(%r11), %r12		/* &x[i+1]       */
	leaq	8(%r8), %r13		/* &L[i+1][i]    */
	movq	%r15, %rax
	subq	$1, %rax		/* n = rows below i */

	cmpq	$16, %rax
	jl	.Lr1_short

	.p2align	4
.Lr1_vec:
	vmovupd	(%r12), %ymm1
	vmovupd	32(%r12), %ymm2
	vmovupd	64(%r12), %ymm3
	vmovupd	96(%r12), %ymm4
	vfmadd231pd (%r13), %ymm1, %ymm7
	vfmadd231pd 32(%r13), %ymm2, %ymm8
	vfmadd231pd 64(%r13), %ymm3, %ymm9
	vfmadd231pd 96(%r13), %ymm4, %ymm10
	addq	$128, %r12
	addq	$128, %r13
	subq	$16, %rax
	cmpq	$16, %rax
	jge	.Lr1_vec

.Lr1_short:
	cmpq	$4, %rax
	jl	.Lr1_sc
.Lr1_rem:
	vmovupd	(%r12), %ymm1
	vfmadd231pd (%r13), %ymm1, %ymm7
	addq	$32, %r12
	addq	$32, %r13
	subq	$4, %rax
	cmpq	$4, %rax
	jge	.Lr1_rem

.Lr1_sc:
	testq	%rax, %rax
	jz	.Lr1_join
.Lr1_sloop:
	vmovsd	(%r12), %xmm1
	vfmadd231sd (%r13), %xmm1, %xmm7
	addq	$8, %r12
	addq	$8, %r13
	decq	%rax
	jnz	.Lr1_sloop

.Lr1_join:
	vaddpd	%ymm8, %ymm7, %ymm7
	vaddpd	%ymm9, %ymm7, %ymm7
	vaddpd	%ymm10, %ymm7, %ymm7
	vextractf128 $1, %ymm7, %xmm4
	vaddpd	%xmm7, %xmm4, %xmm4
	vhaddpd	%xmm4, %xmm4, %xmm4
	vaddsd	(%r11), %xmm4, %xmm4
	vmulsd	%xmm15, %xmm4, %xmm4
	vmovsd	%xmm4, (%r11)

	addq	$8, %r11
	leaq	8(%r8,%rbx), %r8	/* &L[i+1][i+1] */
	decq	%r15
	jnz	.Lr1

	/* ---------------- next column of X ---------------- */
.Lcol_next:
	leaq	(%rdi,%rcx,8), %rdi
	decq	%rsi
	jnz	.Lcol

.Lret:
	popq	%r15
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	tri_left_apply, .-tri_left_apply

	.section	.note.GNU-stack,"",@progbits

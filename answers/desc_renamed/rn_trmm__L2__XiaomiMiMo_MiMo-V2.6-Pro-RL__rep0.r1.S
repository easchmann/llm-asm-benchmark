/*
 * tri_left_apply(double *X, long cols, const double *L, double factor, long dim)
 *
 *   Computes   X = factor * L^T * X
 *
 *   X : dim x cols, column-major, overwritten in place.
 *   L : dim x dim,  column-major, unit lower triangular.  Only the entries
 *       L[j][i] with j > i are used (the diagonal is 1, the strictly upper
 *       part of L is ignored), hence for one column x -> y:
 *
 *          y[i] = factor * ( x[i] + sum_{j>i} L[j][i] * x[j] ).
 *
 *   Rows are produced from top to bottom: when row i is written, rows j > i
 *   still hold their original values, so the update can be done in place.
 *
 *   Rows are processed in blocks of four (so each x[j] vector is loaded once
 *   for four rows); a single-row loop finishes the column.
 *
 *   Register conventions (System V):
 *     rdi = &X[i][k] (current column)   rsi = columns left
 *     rdx = L (base)                    rcx = dim
 *     rbx = s = 8*dim                   r9  = 2s      r10 = 3s
 *     r8  = &L[i][i]                    r11 = &X[i][k]
 *     r15 = rows left                   xmm15 = factor
 *
 *   NOTE: a VEX-encoded 128-bit instruction clears the upper 128 bits of its
 *   destination YMM register.  Scalar tail products are therefore accumulated
 *   in dedicated scalar registers (xmm3..xmm6 in the 4-row block, xmm5 in the
 *   single-row loop) which are never used for vector work, and they are added
 *   to the vector sum after the horizontal reduction.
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
	salq	$3, %rbx		/* rbx  = s  = 8*dim  */
	leaq	(%rbx,%rbx), %r9	/* r9   = 2s */
	leaq	(%rbx,%r9), %r10	/* r10  = 3s */

	.p2align	4
.Lcol:
	movq	%rdi, %r11		/* r11 = &X[i][k] */
	movq	%rdx, %r8		/* r8  = &L[i][i] */
	movq	%rcx, %r15		/* r15 = rows left */

	cmpq	$4, %r15
	jl	.Lr1_head

	/* ---------------------- block of 4 rows ---------------------- */
	.p2align	4
.Lr4:
	vxorpd	%ymm7, %ymm7, %ymm7	/* a0 : vector sum, row i0     */
	vxorpd	%ymm8, %ymm8, %ymm8	/* a1 : row i0+1               */
	vxorpd	%ymm9, %ymm9, %ymm9	/* a2 : row i0+2               */
	vxorpd	%ymm10, %ymm10, %ymm10	/* a3 : row i0+3               */
	vxorpd	%xmm3, %xmm3, %xmm3	/* t0 : scalar tail, row i0    */
	vxorpd	%xmm4, %xmm4, %xmm4	/* t1 : row i0+1               */
	vxorpd	%xmm5, %xmm5, %xmm5	/* t2 : row i0+2               */
	vxorpd	%xmm6, %xmm6, %xmm6	/* t3 : row i0+3               */

	/*
	 * c_p = sum_{q>p} L[i0+q][i0+p] * x[i0+q],  q inside the block.
	 * Those rows of X still hold their original values.
	 */
	vmovsd	24(%r11), %xmm0		/* x3 = x[i0+3] */
	vmovsd	16(%r11), %xmm1		/* x2 = x[i0+2] */
	vmovsd	8(%r11), %xmm2		/* x1 = x[i0+1] */

	vmulsd	24(%r8), %xmm0, %xmm11
	vfmadd231sd 16(%r8), %xmm1, %xmm11
	vfmadd231sd 8(%r8), %xmm2, %xmm11	/* xmm11 = c0 */

	vmulsd	24(%r8,%rbx), %xmm0, %xmm12
	vfmadd231sd 16(%r8,%rbx), %xmm1, %xmm12	/* xmm12 = c1 */

	vmulsd	24(%r8,%r9), %xmm0, %xmm13	/* xmm13 = c2 */
	vxorpd	%xmm14, %xmm14, %xmm14		/* xmm14 = c3 = 0 */

	leaq	32(%r11), %r12		/* r12 = &x[i0+4]     */
	leaq	32(%r8), %r13		/* r13 = &L[i0+4][i0] */
	movq	%r15, %rax
	subq	$4, %rax		/* rax = rows below the block */

	cmpq	$8, %rax
	jl	.Lr4_stail

	.p2align	4
.Lr4_vec:
	vmovupd	(%r12), %ymm1		/* x[j..j+3]    */
	vmovupd	32(%r12), %ymm2		/* x[j+4..j+7]  */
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

	/* scalar tail: accumulate into xmm3..xmm6 (never vector registers) */
.Lr4_stail:
	testq	%rax, %rax
	jz	.Lr4_join

	.p2align	4
.Lr4_sloop:
	vmovsd	(%r12), %xmm0
	vmovsd	(%r13), %xmm1
	vfmadd231sd %xmm0, %xmm1, %xmm3		/* t0 += L[j][i0]   * x[j] */
	vmovsd	(%r13,%rbx), %xmm1
	vfmadd231sd %xmm0, %xmm1, %xmm4		/* t1 += L[j][i0+1] * x[j] */
	vmovsd	(%r13,%r9), %xmm1
	vfmadd231sd %xmm0, %xmm1, %xmm5		/* t2 += L[j][i0+2] * x[j] */
	vmovsd	(%r13,%r10), %xmm1
	vfmadd231sd %xmm0, %xmm1, %xmm6		/* t3 += L[j][i0+3] * x[j] */
	addq	$8, %r12
	addq	$8, %r13
	decq	%rax
	jnz	.Lr4_sloop

	/* y_p = factor * ( hsum(a_p) + t_p + x_p + c_p ) */
.Lr4_join:
	vextractf128 $1, %ymm7, %xmm0
	vaddpd	%xmm7, %xmm0, %xmm0
	vhaddpd	%xmm0, %xmm0, %xmm0
	vaddsd	%xmm3, %xmm0, %xmm0
	vaddsd	(%r11), %xmm0, %xmm0
	vaddsd	%xmm11, %xmm0, %xmm0
	vmulsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, (%r11)

	vextractf128 $1, %ymm8, %xmm0
	vaddpd	%xmm8, %xmm0, %xmm0
	vhaddpd	%xmm0, %xmm0, %xmm0
	vaddsd	%xmm4, %xmm0, %xmm0
	vaddsd	8(%r11), %xmm0, %xmm0
	vaddsd	%xmm12, %xmm0, %xmm0
	vmulsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, 8(%r11)

	vextractf128 $1, %ymm9, %xmm0
	vaddpd	%xmm9, %xmm0, %xmm0
	vhaddpd	%xmm0, %xmm0, %xmm0
	vaddsd	%xmm5, %xmm0, %xmm0
	vaddsd	16(%r11), %xmm0, %xmm0
	vaddsd	%xmm13, %xmm0, %xmm0
	vmulsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, 16(%r11)

	vextractf128 $1, %ymm10, %xmm0
	vaddpd	%xmm10, %xmm0, %xmm0
	vhaddpd	%xmm0, %xmm0, %xmm0
	vaddsd	%xmm6, %xmm0, %xmm0
	vaddsd	24(%r11), %xmm0, %xmm0
	vaddsd	%xmm14, %xmm0, %xmm0
	vmulsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, 24(%r11)

	/* next block of rows */
	addq	$32, %r11
	leaq	32(%r8,%rbx,4), %r8	/* r8 = &L[i0+4][i0+4] */
	subq	$4, %r15
	cmpq	$4, %r15
	jge	.Lr4

	/* ------------------ remaining rows (0..3) ------------------ */
.Lr1_head:
	testq	%r15, %r15
	jz	.Lcol_next

	.p2align	4
.Lr1:
	vxorpd	%ymm7, %ymm7, %ymm7
	vxorpd	%ymm8, %ymm8, %ymm8
	vxorpd	%ymm9, %ymm9, %ymm9
	vxorpd	%ymm10, %ymm10, %ymm10
	vxorpd	%xmm5, %xmm5, %xmm5	/* scalar tail accumulator */

	leaq	8(%r11), %r12		/* r12 = &x[i+1]    */
	leaq	8(%r8), %r13		/* r13 = &L[i+1][i] */
	movq	%r15, %rax
	subq	$1, %rax		/* rax = dim - i - 1 */

	cmpq	$16, %rax
	jl	.Lr1_mid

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

.Lr1_mid:
	cmpq	$4, %rax
	jl	.Lr1_sc

	.p2align	4
.Lr1_4:
	vmovupd	(%r12), %ymm1
	vfmadd231pd (%r13), %ymm1, %ymm7
	addq	$32, %r12
	addq	$32, %r13
	subq	$4, %rax
	cmpq	$4, %rax
	jge	.Lr1_4

	/* scalar tail into xmm5 only (ymm7 must stay intact) */
.Lr1_sc:
	testq	%rax, %rax
	jz	.Lr1_join

	.p2align	4
.Lr1_sloop:
	vmovsd	(%r12), %xmm1
	vmovsd	(%r13), %xmm2
	vfmadd231sd %xmm1, %xmm2, %xmm5
	addq	$8, %r12
	addq	$8, %r13
	decq	%rax
	jnz	.Lr1_sloop

.Lr1_join:
	vaddpd	%ymm8, %ymm7, %ymm7
	vaddpd	%ymm9, %ymm7, %ymm7
	vaddpd	%ymm10, %ymm7, %ymm7
	vextractf128 $1, %ymm7, %xmm0
	vaddpd	%xmm7, %xmm0, %xmm0
	vhaddpd	%xmm0, %xmm0, %xmm0
	vaddsd	%xmm5, %xmm0, %xmm0
	vaddsd	(%r11), %xmm0, %xmm0
	vmulsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, (%r11)

	addq	$8, %r11
	leaq	8(%r8,%rbx), %r8	/* r8 = &L[i+1][i+1] */
	decq	%r15
	jnz	.Lr1

	/* ---------------- next column of X ---------------- */
.Lcol_next:
	leaq	(%rdi,%rcx,8), %rdi
	decq	%rsi
	jnz	.Lcol

.Lret:
	vzeroupper
	popq	%r15
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	tri_left_apply, .-tri_left_apply

	.section	.note.GNU-stack,"",@progbits

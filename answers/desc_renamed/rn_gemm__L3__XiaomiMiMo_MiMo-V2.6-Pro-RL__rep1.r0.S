/*
 * blend_product.S
 *
 *   void blend_product(double *P, const double *U, double s,
 *                      const double *V, long rows, double t,
 *                      long cols, long inner);
 *
 * All matrices are stored column-major:
 *      U : rows x inner    U[i,k] is at index k*rows + i
 *      V : inner x cols    V[k,j] is at index j*inner + k
 *      P : rows x cols     P[i,j] is at index j*rows + i
 *
 * Computes:   P := t * P + s * (U * V)      (P is read and written)
 *
 * Algorithm (axpy / rank-1 GEMM):
 *   phase 1:  multiply every element of P by t (vectorised).
 *   phase 2:  for each column j
 *               for k = 0 .. inner-1  with  alpha = s * V[k,j]
 *                  P[0:rows, j] += alpha * U[0:rows, k]
 *
 * The row updates are done 4 doubles at a time with AVX (ymm), with
 * scalar tails that handle the remaining 0..3 elements.
 *
 * GNU as, AT&T syntax, System V AMD64 ABI, no calls to other code.
 * Uses SSE2 / AVX / AVX2 style instructions (no AVX-512).
 */

	.file	"blend_product.S"
	.text

	.globl	blend_product
	.type	blend_product, @function

blend_product:
	pushq	%rbx
	pushq	%r12
	pushq	%r14

	/*
	 * On entry:
	 *   rdi = P , rsi = U , xmm0 = s , rdx = V ,
	 *   rcx = rows , xmm1 = t , r8 = cols , r9 = inner
	 *
	 * Registers kept throughout:
	 *   r14 = column pointer into P          (advances by rows*8)
	 *   r12 = base of U (constant)
	 *   rdx = element pointer into V         (advances by 8, naturally
	 *         moves to the next V column after "inner" steps)
	 *   rbx = rows*8  (byte stride of a column)
	 *   rcx = rows , r9 = inner             (constants)
	 *   r8  = remaining columns (counter)
	 *   xmm7 = s
	 */
	movq	%rdi, %r14			/* P column pointer            */
	movq	%rsi, %r12			/* U base                      */
	leaq	0(,%rcx,8), %rbx		/* rbx = rows * 8              */
	movsd	%xmm0, %xmm7			/* xmm7 = s                    */

	/* ----------------------------------------------------------------
	 * Phase 1:  P := t * P
	 * ---------------------------------------------------------------- */
	movq	%rcx, %rax
	imulq	%r8, %rax			/* rax = rows*cols             */
	vbroadcastsd %xmm1, %ymm2		/* ymm2 = t t t t              */
	movq	%r14, %rdi			/* rdi = walking pointer in P  */

	cmpq	$4, %rax
	jb	.Lscale_scalar

.Lscale_vec:
	vmovupd	(%rdi), %ymm0
	vmulpd	%ymm2, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdi)
	addq	$32, %rdi
	subq	$4, %rax
	cmpq	$4, %rax
	jae	.Lscale_vec

.Lscale_scalar:
	testq	%rax, %rax
	jz	.Lscale_done
.Lscale_scalar_loop:
	vmulsd	(%rdi), %xmm1, %xmm0
	vmovsd	%xmm0, (%rdi)
	addq	$8, %rdi
	decq	%rax
	jnz	.Lscale_scalar_loop
.Lscale_done:

	/* ----------------------------------------------------------------
	 * Phase 2:  P[:,j] += sum_k (s*V[k,j]) * U[:,k]
	 * ---------------------------------------------------------------- */
	movq	%r8, %rax			/* rax = columns left          */

.Lcol_loop:
	movq	%r12, %rsi			/* rsi = start of U column     */
	movq	%r9, %r11			/* r11 = k counter             */

.Lk_loop:
	vmulsd	(%rdx), %xmm7, %xmm3		/* xmm3 = s * V[k,j]          */
	vbroadcastsd %xmm3, %ymm2		/* ymm2 = alpha alpha alpha alpha */

	movq	%r14, %rdi			/* rdi = pointer into P column */
	movq	%rcx, %r10			/* r10 = rows left             */

	cmpq	$8, %r10
	jb	.Lrow_vec4

.Lrow_vec8:
	vmovupd	(%rsi), %ymm0
	vmovupd	32(%rsi), %ymm1
	vmulpd	%ymm2, %ymm0, %ymm0
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	(%rdi), %ymm0, %ymm0
	vaddpd	32(%rdi), %ymm1, %ymm1
	vmovupd	%ymm0, (%rdi)
	vmovupd	%ymm1, 32(%rdi)
	addq	$64, %rdi
	addq	$64, %rsi
	subq	$8, %r10
	cmpq	$8, %r10
	jae	.Lrow_vec8

.Lrow_vec4:
	cmpq	$4, %r10
	jb	.Lrow_scalar
	vmovupd	(%rsi), %ymm0
	vmulpd	%ymm2, %ymm0, %ymm0
	vaddpd	(%rdi), %ymm0, %ymm0
	vmovupd	%ymm0, (%rdi)
	addq	$32, %rdi
	addq	$32, %rsi
	subq	$4, %r10

.Lrow_scalar:
	testq	%r10, %r10
	jz	.Lrow_done
.Lrow_scalar_loop:
	vmovsd	(%rsi), %xmm1
	vmulsd	%xmm2, %xmm1, %xmm1
	vaddsd	(%rdi), %xmm1, %xmm0
	vmovsd	%xmm0, (%rdi)
	addq	$8, %rdi
	addq	$8, %rsi
	decq	%r10
	jnz	.Lrow_scalar_loop

.Lrow_done:
	addq	$8, %rdx			/* next V element in column    */
	decq	%r11
	jnz	.Lk_loop

	addq	%rbx, %r14			/* next column of P            */
	decq	%rax
	jnz	.Lcol_loop

	/* ---------------------------------------------------------------- */
	vzeroupper
	popq	%r14
	popq	%r12
	popq	%rbx
	ret

	.size	blend_product, .-blend_product

	.section	.note.GNU-stack,"",@progbits

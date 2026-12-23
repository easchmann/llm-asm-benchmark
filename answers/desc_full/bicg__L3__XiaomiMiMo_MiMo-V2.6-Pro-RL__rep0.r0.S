/* void bicg(long m, long n, const double *A,
 *           double *s, double *q, const double *p, const double *r);
 *
 *   s[j] = sum_i A[i*m + j] * r[i],   j = 0 .. m-1   (s = A^T * r)
 *   q[i] = sum_j A[i*m + j] * p[j],   i = 0 .. n-1   (q = A   * p)
 *
 * A is an n x m row-major matrix.  Both products are obtained with a
 * single pass over the rows of A: each row contributes its dot product
 * with p to q[i] and its (scaled by r[i]) contribution to s.
 * Vectors are processed 4 doubles at a time with AVX (256-bit) vectors,
 * with an exact scalar fallback for the tail (1..3 leftover elements),
 * so no read/write ever goes outside an array.
 *
 * System V AMD64 ABI:
 *   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, stack = r
 */

	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14

	movq	%rdi, %rbx			/* rbx = m (fixed)            */
	movq	%r9,  %r12			/* r12 = p base (fixed)       */
	movq	%rcx, %r14			/* r14 = running s pointer    */
	movq	40(%rsp), %r13			/* r13 = running r pointer    */

	/* ---------------------------------------------------------- */
	/* s = 0  (m doubles)                                         */
	/* ---------------------------------------------------------- */
	vpxor	%ymm0, %ymm0, %ymm0
	movq	%rcx, %rdi			/* rdi = s walker             */
	movq	%rbx, %rax			/* rax = elements remaining   */

.Lzero_vec:
	cmpq	$4, %rax
	jb	.Lzero_scalar
	vmovupd	%ymm0, (%rdi)
	addq	$32, %rdi
	subq	$4, %rax
	jmp	.Lzero_vec

.Lzero_scalar:
	testq	%rax, %rax
	jz	.Lzero_done
.Lzero_scalar_loop:
	movq	$0, (%rdi)
	addq	$8, %rdi
	decq	%rax
	jnz	.Lzero_scalar_loop
.Lzero_done:

	/* ---------------------------------------------------------- */
	/* main loop over the n rows of A                             */
	/*   rsi = rows remaining                                     */
	/*   rdx = current row of A                                   */
	/*   r14 = current s segment          (stride m*8)            */
	/*   r13 = current r element          (stride 8)              */
	/*   r8  = current q element          (stride 8)              */
	/* ---------------------------------------------------------- */
.Lrow:
	vbroadcastsd (%r13), %ymm4		/* ymm4 = r[i] broadcast      */
	vpxor	%ymm1, %ymm1, %ymm1		/* ymm1 = 4 dot accumulators  */
	movq	%rdx, %rdi			/* rdi  = A walker            */
	movq	%r12, %r9			/* r9   = p walker            */
	movq	%r14, %r10			/* r10  = s walker            */
	movq	%rbx, %rcx			/* rcx  = elements remaining  */

.Lvec:
	cmpq	$4, %rcx
	jb	.Lscalar
	vmovupd	(%rdi), %ymm2			/* ymm2 = A[i][k..k+3]        */
	vmovupd	(%r9),  %ymm3			/* ymm3 = p[k..k+3]           */
	vmulpd	%ymm3, %ymm2, %ymm3		/* ymm3 = A*p                 */
	vaddpd	%ymm3, %ymm1, %ymm1		/* accumulate q[i]            */
	vmulpd	%ymm4, %ymm2, %ymm5		/* ymm5 = A*r[i]              */
	vaddpd	(%r10), %ymm5, %ymm5		/* ymm5 += s[k..k+3]          */
	vmovupd	%ymm5, (%r10)			/* store s                    */
	addq	$32, %rdi
	addq	$32, %r9
	addq	$32, %r10
	subq	$4, %rcx
	jmp	.Lvec

.Lscalar:
	testq	%rcx, %rcx
	jz	.Lhsum
.Lscalar_loop:
	vmovsd	(%rdi), %xmm2			/* xmm2 = A[i][k]             */
	vmovsd	(%r9),  %xmm3			/* xmm3 = p[k]                */
	vmulsd	%xmm3, %xmm2, %xmm3		/* xmm3 = A*p                 */
	vaddsd	%xmm3, %xmm1, %xmm1		/* accumulate q[i] (lane 0)   */
	vmulsd	%xmm4, %xmm2, %xmm5		/* xmm5 = A*r[i]              */
	vaddsd	(%r10), %xmm5, %xmm5		/* xmm5 += s[k]               */
	vmovsd	%xmm5, (%r10)			/* store s[k]                 */
	addq	$8, %rdi
	addq	$8, %r9
	addq	$8, %r10
	decq	%rcx
	jnz	.Lscalar_loop

	/* ---------------------------------------------------------- */
	/* horizontal sum of the 4 lane accumulators -> q[i]          */
	/* ---------------------------------------------------------- */
.Lhsum:
	vextractf128 $1, %ymm1, %xmm2		/* xmm2 = [L2, L3]            */
	vaddpd	%xmm2, %xmm1, %xmm1		/* xmm1 = [L0+L2, L1+L3]      */
	vpermilpd $1, %xmm1, %xmm2		/* xmm2 = [L1+L3, L0+L2]      */
	vaddsd	%xmm2, %xmm1, %xmm1		/* xmm1[0] = total sum        */
	vmovsd	%xmm1, (%r8)			/* q[i] = row dot product     */

	/* advance to the next row                                    */
	addq	$8, %r8
	leaq	(%rdx,%rbx,8), %rdx		/* A   += m*8                 */
	leaq	(%r14,%rbx,8), %r14		/* s   += m*8                 */
	addq	$8, %r13			/* r   += 8                   */
	decq	%rsi
	jnz	.Lrow

	vzeroupper
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	bicg, .-bicg

	.section .note.GNU-stack,"",@progbits

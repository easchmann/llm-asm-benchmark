/* void bicg(long m, long n, const double *A,
 *           double *s, double *q, const double *p, const double *r);
 *
 *   s[j] = sum_{i=0}^{n-1} A[i*m + j] * r[i],  j = 0 .. m-1   (s = A^T * r)
 *   q[i] = sum_{j=0}^{m-1} A[i*m + j] * p[j],  i = 0 .. n-1   (q = A   * p)
 *
 * A is n x m, row-major.  One pass over the rows of A: each row contributes
 * its dot product with p to q[i] and adds r[i] * row into the accumulator
 * vector s.  Elements are processed 4 at a time with AVX (256-bit) vectors;
 * a scalar tail (<= 3 elements) handles the remainder exactly, so no access
 * ever goes outside an array.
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

	movq	%rdi, %rbx			/* rbx = m (fixed)             */
	movq	%r9,  %r12			/* r12 = p base (fixed)        */
	movq	%rcx, %r14			/* r14 = s base (fixed)        */
	movq	40(%rsp), %r13			/* r13 = running r pointer     */

	/* ---------------------------------------------------------- */
	/* s = 0  (exactly m doubles)                                 */
	/* ---------------------------------------------------------- */
	vpxor	%ymm0, %ymm0, %ymm0
	movq	%r14, %rdi			/* rdi = s walker              */
	movq	%rbx, %rax			/* rax = elements remaining    */

.Lzero_vec:
	cmpq	$4, %rax
	jb	.Lzero_tail
	vmovupd	%ymm0, (%rdi)
	addq	$32, %rdi
	subq	$4, %rax
	jmp	.Lzero_vec

.Lzero_tail:
	testq	%rax, %rax
	jz	.Lzero_done
.Lzero_tail_loop:
	movq	$0, (%rdi)
	addq	$8, %rdi
	decq	%rax
	jnz	.Lzero_tail_loop
.Lzero_done:

	/* ---------------------------------------------------------- */
	/* main loop over the n rows of A                             */
	/*   rsi  = rows remaining                                    */
	/*   rdx  = base of current row of A                          */
	/*   r13  = current r element                                 */
	/*   r8   = current q element   (advanced by 8 each row)      */
	/*   r14  = s base, never changed                             */
	/* ---------------------------------------------------------- */
.Lrow:
	vbroadcastsd (%r13), %ymm4		/* ymm4 = r[i] broadcast       */
	vpxor	%ymm1, %ymm1, %ymm1		/* ymm1 = 4 dot accumulators   */
	vpxor	%xmm5, %xmm5, %xmm5		/* xmm5 = scalar-tail acc      */
	movq	%rdx, %rdi			/* rdi  = A walker             */
	movq	%r12, %r9			/* r9   = p walker             */
	movq	%r14, %r10			/* r10  = s walker             */
	movq	%rbx, %rcx			/* rcx  = elements remaining   */

.Lvec:
	cmpq	$4, %rcx
	jb	.Lscalar
	vmovupd	(%rdi), %ymm2			/* ymm2 = A[i][k..k+3]         */
	vmovupd	(%r9),  %ymm3			/* ymm3 = p[k..k+3]            */
	vmulpd	%ymm3, %ymm2, %ymm6		/* ymm6 = A*p                  */
	vaddpd	%ymm6, %ymm1, %ymm1		/* accumulate dot product      */
	vmulpd	%ymm4, %ymm2, %ymm6		/* ymm6 = A*r[i]               */
	vaddpd	(%r10), %ymm6, %ymm6		/* ymm6 += s[k..k+3]           */
	vmovupd	%ymm6, (%r10)			/* store s                     */
	addq	$32, %rdi
	addq	$32, %r9
	addq	$32, %r10
	subq	$4, %rcx
	jmp	.Lvec

.Lscalar:
	testq	%rcx, %rcx
	jz	.Lhsum
.Lscalar_loop:
	vmovsd	(%rdi), %xmm2			/* xmm2 = A[i][k]              */
	vmovsd	(%r9),  %xmm3			/* xmm3 = p[k]                 */
	vmulsd	%xmm3, %xmm2, %xmm6		/* xmm6 = A*p                  */
	vaddsd	%xmm6, %xmm5, %xmm5		/* keep tail acc in xmm5       */
	vmulsd	%xmm4, %xmm2, %xmm6		/* xmm6 = A*r[i]               */
	vaddsd	(%r10), %xmm6, %xmm6		/* xmm6 += s[k]                */
	vmovsd	%xmm6, (%r10)			/* store s[k]                  */
	addq	$8, %rdi
	addq	$8, %r9
	addq	$8, %r10
	decq	%rcx
	jnz	.Lscalar_loop

	/* ---------------------------------------------------------- */
	/* horizontal sum of the 4 lanes (+ tail) -> q[i]             */
	/* ---------------------------------------------------------- */
.Lhsum:
	vextractf128 $1, %ymm1, %xmm2		/* xmm2 = [L2, L3]             */
	vaddpd	%xmm2, %xmm1, %xmm1		/* xmm1  = [L0+L2, L1+L3]      */
	vpermilpd $1, %xmm1, %xmm2		/* xmm2  = [L1+L3, L0+L2]      */
	vaddsd	%xmm2, %xmm1, %xmm1		/* xmm1[0] = L0+L1+L2+L3       */
	vaddsd	%xmm5, %xmm1, %xmm1		/* plus scalar tail            */
	vmovsd	%xmm1, (%r8)			/* q[i] = row dot product      */

	/* advance to the next row                                    */
	addq	$8, %r8				/* q   += 1 element            */
	leaq	(%rdx,%rbx,8), %rdx		/* A   += m elements           */
	addq	$8, %r13			/* r   += 1 element            */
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

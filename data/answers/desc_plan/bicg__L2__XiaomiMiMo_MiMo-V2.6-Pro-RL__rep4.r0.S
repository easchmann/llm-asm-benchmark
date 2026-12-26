/*
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r);
 *
 *   s = A^T r      (s and p have m elements)
 *   q = A  p       (q and r have n elements)
 *
 * A is an n x m matrix in row-major order: A[i][j] == A[i*m + j].
 * s and q are outputs only and must be written from scratch.
 * m, n >= 1.  The arrays do not overlap.
 *
 * x86-64 System V ABI, GNU as, AT&T syntax.  Uses AVX (SSE2-compatible
 * scalar forms used in the remainder loop); no AVX-512, no calls.
 */

	.text
	.p2align 4
	.globl	bicg
	.type	bicg, @function
bicg:
	/* rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 8(%rsp) = r */
	movq	8(%rsp), %r11		/* read r before any push */

	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdx, %rbx		/* rbx = A row cursor          */
	movq	%rcx, %r14		/* r14 = s base (constant)     */
	movq	%r9,  %r15		/* r15 = p base (constant)     */
	movq	%r8,  %r12		/* r12 = q cursor              */
	movq	%r11, %r13		/* r13 = r cursor              */
	/* rdi = m (never modified), rsi = rows remaining (= n)        */

	/* ---- pass 0: s[0..m-1] = 0 -------------------------------- */
	vxorpd	%ymm15, %ymm15, %ymm15
	movq	%r14, %rcx
	movq	%rdi, %rax
	shrq	$2, %rax			/* m >> 2  full 32-byte blocks */
	jz	.Lzero_tail
.Lzero_block:
	vmovupd	%ymm15, (%rcx)
	addq	$32, %rcx
	decq	%rax
	jnz	.Lzero_block
.Lzero_tail:
	movq	%rdi, %rax
	andq	$3, %rax			/* m & 3 leftover doubles      */
	jz	.Lrows
.Lzero_tail_loop:
	vmovsd	%xmm15, (%rcx)
	addq	$8, %rcx
	decq	%rax
	jnz	.Lzero_tail_loop

	/* ---- main loop over rows i = 0 .. n-1 --------------------- */
.Lrows:
.Lrow:
	/* ymm14 = r[i] broadcast to 4 lanes (xmm14 lane 0 = r[i] too) */
	vbroadcastsd	(%r13), %ymm14

	/* fresh accumulators for this row */
	vxorpd	%ymm0,  %ymm0,  %ymm0		/* dot acc0 (lane 0..3)   */
	vxorpd	%ymm1,  %ymm1,  %ymm1		/* dot acc1 (lane 0..3)   */
	vxorpd	%ymm10, %ymm10, %ymm10		/* dot acc tail (scalar)  */

	/* fetch pattern of the row: m = 8*numPairs + 4*oddBlock + tail */
	movq	%rdi, %rax
	shrq	$2, %rax			/* numBlocks = m >> 2    */
	movq	%rax, %rdx
	andq	$1, %rdx			/* oddBlock  = numBlocks & 1 */
	shrq	$1, %rax			/* numPairs  = numBlocks >> 1 */
	movq	%rdi, %r8
	andq	$3, %r8				/* tailCount = m & 3     */

	movq	%rbx, %r10			/* A cursor (row start)  */
	movq	%r15, %r11			/* p cursor              */
	movq	%r14, %rcx			/* s cursor              */

	testq	%rax, %rax
	jz	.Lodd

	/* --- unrolled by 2: 8 elements per iteration --- */
	.p2align 4
.Lpair:
	/* block A (elements j .. j+3) */
	vmovupd	(%r10), %ymm2			/* A block          */
	vmovupd	(%r11), %ymm4			/* p block          */
	vmovupd	(%rcx), %ymm6			/* s block          */
	vmulpd	%ymm14, %ymm2, %ymm7		/* A*r[i]           */
	vaddpd	%ymm7, %ymm6, %ymm6
	vmovupd	%ymm6, (%rcx)			/* s += A*r[i]      */
	vmulpd	%ymm4, %ymm2, %ymm2		/* A*p              */
	vaddpd	%ymm2, %ymm0, %ymm0		/* acc0 += A*p      */

	/* block B (elements j+4 .. j+7) */
	vmovupd	32(%r10), %ymm3
	vmovupd	32(%r11), %ymm5
	vmovupd	32(%rcx), %ymm6
	vmulpd	%ymm14, %ymm3, %ymm7
	vaddpd	%ymm7, %ymm6, %ymm6
	vmovupd	%ymm6, 32(%rcx)
	vmulpd	%ymm5, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm1, %ymm1		/* acc1 += A*p      */

	addq	$64, %r10
	addq	$64, %r11
	addq	$64, %rcx
	decq	%rax
	jnz	.Lpair

	/* --- single leftover 4-element block (only when numBlocks odd) --- */
.Lodd:
	testq	%rdx, %rdx
	jz	.Ltail
	vmovupd	(%r10), %ymm2
	vmovupd	(%r11), %ymm4
	vmovupd	(%rcx), %ymm6
	vmulpd	%ymm14, %ymm2, %ymm7
	vaddpd	%ymm7, %ymm6, %ymm6
	vmovupd	%ymm6, (%rcx)
	vmulpd	%ymm4, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	addq	$32, %r10
	addq	$32, %r11
	addq	$32, %rcx

	/* --- scalar tail: m & 3 elements --- */
.Ltail:
	testq	%r8, %r8
	jz	.Lreduce
.Ltail_loop:
	vmovsd	(%r10), %xmm2			/* A[i][j]          */
	vmovsd	(%r11), %xmm4			/* p[j]             */
	vmovsd	(%rcx), %xmm6			/* s[j]             */
	vmulsd	%xmm14, %xmm2, %xmm7		/* A[i][j]*r[i]     */
	vaddsd	%xmm7, %xmm6, %xmm6
	vmovsd	%xmm6, (%rcx)			/* s[j] += ...      */
	vmulsd	%xmm4, %xmm2, %xmm2		/* A[i][j]*p[j]     */
	vaddsd	%xmm2, %xmm10, %xmm10		/* acc += ...       */
	addq	$8, %r10
	addq	$8, %r11
	addq	$8, %rcx
	decq	%r8
	jnz	.Ltail_loop

	/* --- reduce the dot product into q[i] --- */
.Lreduce:
	vaddpd		%ymm1, %ymm0, %ymm0		/* acc0+acc1        */
	vextractf128	$1, %ymm0, %xmm1		/* high 4 doubles   */
	vaddpd		%xmm1, %xmm0, %xmm0
	vpermilpd	$1, %xmm0, %xmm1
	vaddsd		%xmm1, %xmm0, %xmm0
	vaddsd		%xmm10, %xmm0, %xmm0		/* plus tail acc    */
	vmovsd		%xmm0, (%r12)			/* q[i] = ...       */

	/* --- next row --- */
	leaq	(%rbx, %rdi, 8), %rbx		/* A += 8*m (row stride) */
	addq	$8, %r12			/* q++                   */
	addq	$8, %r13			/* r++                   */
	decq	%rsi				/* rows remaining        */
	jnz	.Lrow

	/* ---- epilogue ---- */
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	bicg, .-bicg

	.section	.note.GNU-stack,"",@progbits

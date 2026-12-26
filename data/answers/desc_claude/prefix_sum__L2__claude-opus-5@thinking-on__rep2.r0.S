/* prefix_sum: out[i] = sum_{j<=i} a[j]
 *
 * void prefix_sum(long n, const long *a, long *out)
 *   rdi = n, rsi = a, rdx = out
 *
 * AVX2 implementation: 8 longs per iteration.
 * Per 4-lane vector the intra-vector prefix sum is done with a
 * 1-lane shift+add followed by a 2-lane shift+add.  The block totals
 * are broadcast and combined off the loop-carried dependency chain, so
 * the only serial operation per 8 elements is a single vpaddq.
 */

	.text
	.globl	prefix_sum
	.type	prefix_sum, @function
prefix_sum:
	xorq	%rax, %rax		/* index */
	xorq	%r8, %r8		/* scalar running sum */

	cmpq	$8, %rdi
	jl	.Lscalar		/* n < 8 -> pure scalar */

	vpxor	%xmm0, %xmm0, %xmm0	/* ymm0 = carry (broadcast), = 0 */
	vpxor	%xmm7, %xmm7, %xmm7	/* ymm7 = zero */

	movq	%rdi, %rcx
	andq	$-8, %rcx		/* number of elements done vectorized */

	.p2align 4
.Lvloop:
	vmovdqu	(%rsi,%rax,8), %ymm1		/* A = a[i..i+3]   */
	vmovdqu	32(%rsi,%rax,8), %ymm2		/* B = a[i+4..i+7] */

	/* ---- intra-vector prefix sum of A ---- */
	vpermq	$0x90, %ymm1, %ymm3		/* [a0,a0,a1,a2]   */
	vpblendd $0x03, %ymm7, %ymm3, %ymm3	/* [ 0,a0,a1,a2]   */
	vpaddq	%ymm3, %ymm1, %ymm1		/* shift-1 add     */
	vperm2i128 $0x08, %ymm1, %ymm1, %ymm3	/* [0,0,y0,y1]     */
	vpaddq	%ymm3, %ymm1, %ymm1		/* pA (local prefix) */

	/* ---- intra-vector prefix sum of B ---- */
	vpermq	$0x90, %ymm2, %ymm4
	vpblendd $0x03, %ymm7, %ymm4, %ymm4
	vpaddq	%ymm4, %ymm2, %ymm2
	vperm2i128 $0x08, %ymm2, %ymm2, %ymm4
	vpaddq	%ymm4, %ymm2, %ymm2		/* pB (local prefix) */

	/* ---- combine block totals off the critical path ---- */
	vpermq	$0xFF, %ymm1, %ymm5		/* broadcast total(A) */
	vpermq	$0xFF, %ymm2, %ymm6		/* broadcast total(B) */
	vpaddq	%ymm5, %ymm2, %ymm2		/* pB += total(A)     */
	vpaddq	%ymm5, %ymm6, %ymm6		/* total(A)+total(B)  */

	/* ---- apply running carry and store ---- */
	vpaddq	%ymm0, %ymm1, %ymm1
	vpaddq	%ymm0, %ymm2, %ymm2
	vmovdqu	%ymm1, (%rdx,%rax,8)
	vmovdqu	%ymm2, 32(%rdx,%rax,8)

	vpaddq	%ymm6, %ymm0, %ymm0		/* carry += block totals */

	addq	$8, %rax
	cmpq	%rcx, %rax
	jb	.Lvloop

	vmovq	%xmm0, %r8			/* running sum -> scalar */
	vzeroupper

	.p2align 4
.Lscalar:
	cmpq	%rdi, %rax
	jae	.Ldone
.Lsloop:
	addq	(%rsi,%rax,8), %r8
	movq	%r8, (%rdx,%rax,8)
	addq	$1, %rax
	cmpq	%rdi, %rax
	jb	.Lsloop

.Ldone:
	ret
	.size	prefix_sum, .-prefix_sum
	.section	.note.GNU-stack,"",@progbits

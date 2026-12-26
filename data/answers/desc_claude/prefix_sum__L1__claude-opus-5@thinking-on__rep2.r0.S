/* call-id: 053928 */
/* void prefix_sum(long n, const long *a, long *out)
 *   rdi = n, rsi = a, rdx = out
 *
 * AVX2 implementation: computes an in-vector inclusive prefix sum for each
 * 4-element group with two shift+add steps, then folds in the running total.
 * The loop carries only cheap vpaddq operations on the critical path; the
 * per-block totals are produced off the critical path with vpermq.
 */

	.text
	.globl	prefix_sum
	.type	prefix_sum, @function
	.p2align 4
prefix_sum:
	testq	%rdi, %rdi
	jle	.Ldone

	xorl	%r8d, %r8d		/* i = 0            */
	xorl	%eax, %eax		/* scalar running s */

	cmpq	$8, %rdi
	jb	.Lscalar_check

	vpxor	%xmm2, %xmm2, %xmm2	/* all-zero helper            */
	vpxor	%xmm3, %xmm3, %xmm3	/* broadcast running sum s    */

	movq	%rdi, %r9
	andq	$-8, %r9		/* number of elements done by the 8-wide loop */

	.p2align 4
.Lvec8:
	vmovdqu	(%rsi,%r8,8), %ymm0		/* a[i+0 .. i+3] */
	vmovdqu	32(%rsi,%r8,8), %ymm4		/* a[i+4 .. i+7] */

	/* in-vector inclusive prefix sum of ymm0 */
	vpermq	$0x90, %ymm0, %ymm1		/* [v0,v0,v1,v2] */
	vpblendd $0x03, %ymm2, %ymm1, %ymm1	/* [ 0,v0,v1,v2] */
	vpaddq	%ymm1, %ymm0, %ymm0
	vperm2i128 $0x08, %ymm0, %ymm0, %ymm1	/* [ 0, 0,w0,w1] */
	vpaddq	%ymm1, %ymm0, %ymm0

	/* in-vector inclusive prefix sum of ymm4 */
	vpermq	$0x90, %ymm4, %ymm5
	vpblendd $0x03, %ymm2, %ymm5, %ymm5
	vpaddq	%ymm5, %ymm4, %ymm4
	vperm2i128 $0x08, %ymm4, %ymm4, %ymm5
	vpaddq	%ymm5, %ymm4, %ymm4

	/* block totals, broadcast (off the critical path) */
	vpermq	$0xff, %ymm0, %ymm6
	vpermq	$0xff, %ymm4, %ymm7

	/* out[i+0 .. i+3] = prefix0 + s */
	vpaddq	%ymm3, %ymm0, %ymm0
	vmovdqu	%ymm0, (%rdx,%r8,8)

	/* s += total0 */
	vpaddq	%ymm6, %ymm3, %ymm3

	/* out[i+4 .. i+7] = prefix1 + s */
	vpaddq	%ymm3, %ymm4, %ymm4
	vmovdqu	%ymm4, 32(%rdx,%r8,8)

	/* s += total1 */
	vpaddq	%ymm7, %ymm3, %ymm3

	addq	$8, %r8
	cmpq	%r9, %r8
	jb	.Lvec8

	vmovq	%xmm3, %rax			/* running sum -> GPR */
	vzeroupper

.Lscalar_check:
	cmpq	%rdi, %r8
	jae	.Ldone

	.p2align 4
.Lscalar:
	addq	(%rsi,%r8,8), %rax
	movq	%rax, (%rdx,%r8,8)
	incq	%r8
	cmpq	%rdi, %r8
	jb	.Lscalar

.Ldone:
	ret
	.size	prefix_sum, .-prefix_sum

	.section	.note.GNU-stack,"",@progbits

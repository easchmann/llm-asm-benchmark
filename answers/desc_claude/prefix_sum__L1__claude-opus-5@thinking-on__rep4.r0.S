/* prefix_sum: void prefix_sum(long n, const long *a, long *out)
 *   rdi = n, rsi = a, rdx = out
 *
 * Strategy: AVX2 vectorized inclusive scan.
 *   - Compute the within-vector prefix sum of each 4-long block with two
 *     shift-and-add steps (vpermq + vpblendd to emulate a lane shift).
 *   - Keep the running total broadcast in ymm0; the only loop-carried
 *     dependency is a single vpaddq per 8 elements.
 *   - Scalar tail for the remaining (< 4) elements.
 */

	.text
	.globl	prefix_sum
	.type	prefix_sum, @function
prefix_sum:
	testq	%rdi, %rdi
	jle	.Ldone

	vpxor	%xmm0, %xmm0, %xmm0	/* ymm0 = running sum s, broadcast */
	vpxor	%xmm5, %xmm5, %xmm5	/* ymm5 = 0 (blend source)       */
	xorl	%eax, %eax		/* i = 0                          */

	movq	%rdi, %rcx
	andq	$-8, %rcx		/* rcx = n rounded down to mult of 8 */
	jz	.Ltail

	.p2align 4
.Lloop8:
	vmovdqu	(%rsi,%rax,8), %ymm1	/* a[i..i+3]   */
	vmovdqu	32(%rsi,%rax,8), %ymm2	/* a[i+4..i+7] */

	/* ---- within-block prefix sum of ymm1 ---- */
	vpermq	$0x90, %ymm1, %ymm3	/* [x0,x0,x1,x2] */
	vpblendd $0x03, %ymm5, %ymm3, %ymm3	/* [ 0,x0,x1,x2] */
	vpaddq	%ymm3, %ymm1, %ymm1
	vpermq	$0x40, %ymm1, %ymm3	/* [y0,y0,y0,y1] */
	vpblendd $0x0F, %ymm5, %ymm3, %ymm3	/* [ 0, 0,y0,y1] */
	vpaddq	%ymm3, %ymm1, %ymm1	/* ymm1 = p0 */

	/* ---- within-block prefix sum of ymm2 ---- */
	vpermq	$0x90, %ymm2, %ymm4
	vpblendd $0x03, %ymm5, %ymm4, %ymm4
	vpaddq	%ymm4, %ymm2, %ymm2
	vpermq	$0x40, %ymm2, %ymm4
	vpblendd $0x0F, %ymm5, %ymm4, %ymm4
	vpaddq	%ymm4, %ymm2, %ymm2	/* ymm2 = p1 */

	/* fold block0 total into block1 (off the critical path) */
	vpermq	$0xFF, %ymm1, %ymm3	/* broadcast p0[3] */
	vpaddq	%ymm3, %ymm2, %ymm2	/* p1 += total(block0) */
	vpermq	$0xFF, %ymm2, %ymm4	/* broadcast total of 8 elements */

	/* add running sum and store */
	vpaddq	%ymm0, %ymm1, %ymm1
	vpaddq	%ymm0, %ymm2, %ymm2
	vmovdqu	%ymm1, (%rdx,%rax,8)
	vmovdqu	%ymm2, 32(%rdx,%rax,8)

	vpaddq	%ymm4, %ymm0, %ymm0	/* s += total (1-cycle carried dep) */

	addq	$8, %rax
	cmpq	%rcx, %rax
	jb	.Lloop8

.Ltail:
	/* one more 4-element block if available */
	movq	%rdi, %rcx
	andq	$-4, %rcx
	cmpq	%rcx, %rax
	jae	.Lscalar

	vmovdqu	(%rsi,%rax,8), %ymm1
	vpermq	$0x90, %ymm1, %ymm3
	vpblendd $0x03, %ymm5, %ymm3, %ymm3
	vpaddq	%ymm3, %ymm1, %ymm1
	vpermq	$0x40, %ymm1, %ymm3
	vpblendd $0x0F, %ymm5, %ymm3, %ymm3
	vpaddq	%ymm3, %ymm1, %ymm1	/* p */
	vpaddq	%ymm0, %ymm1, %ymm1	/* s + p */
	vmovdqu	%ymm1, (%rdx,%rax,8)
	vpermq	$0xFF, %ymm1, %ymm0	/* new s = last stored value */
	addq	$4, %rax

.Lscalar:
	vmovq	%xmm0, %r8		/* scalar running sum */
.Lsloop:
	cmpq	%rdi, %rax
	jae	.Ldone
	addq	(%rsi,%rax,8), %r8
	movq	%r8, (%rdx,%rax,8)
	incq	%rax
	jmp	.Lsloop

.Ldone:
	vzeroupper
	ret

	.size	prefix_sum, .-prefix_sum
	.section	.note.GNU-stack,"",@progbits

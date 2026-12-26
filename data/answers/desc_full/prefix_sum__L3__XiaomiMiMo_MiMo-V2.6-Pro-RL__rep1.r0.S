/*
 * prefix_sum(n, a, out)
 *
 *   out[i] = a[0] + a[1] + ... + a[i]   for 0 <= i < n
 *
 * n >= 1, all values are 64-bit signed longs, a and out do not overlap.
 *
 * Strategy
 * --------
 * The first (n & 7) elements are done by the (short) scalar loop, which
 * also seeds the running total.  The remaining n / 8 blocks of 8 elements
 * are handled with 256-bit AVX2 vectors, so the vector loop always runs
 * over whole blocks and needs no masked/tail handling.
 *
 * For a 4-element vector v = [x0 x1 | x2 x3] (two 128-bit lanes) the
 * inclusive prefix sum is built as
 *
 *   p = v + vpslldq(v, 8)          -> [x0, x0+x1 | x2, x2+x3]
 *   t = vpermq(p, 0xF5)            -> [x0+x1, x0+x1 | x2+x3, x2+x3]
 *   d = vperm2i128(t, t, 0x08)     -> [0, 0 | x0+x1, x0+x1]
 *   s = p + d                      -> [x0, x0+x1, x0+..+x2, x0+..+x3]
 *
 * The running total is carried in ymm6 broadcast over all lanes;
 * vpermq(res, 0xFF) turns the last element of a block into the new carry.
 *
 * GNU assembler, AT&T syntax, x86-64 Linux, System V ABI.
 */

	.text
	.globl	prefix_sum
	.type	prefix_sum, @function
	.p2align	4
prefix_sum:
	testq	%rdi, %rdi
	jle	.Ldone

	/* ---- scalar part: first (n & 7) elements, seed of the total ---- */
	movq	%rdi, %rcx
	andq	$7, %rcx
	xorl	%eax, %eax		/* rax = running total */
	testq	%rcx, %rcx
	je	.Lhead_done
.Lhead_loop:
	addq	(%rsi), %rax
	movq	%rax, (%rdx)
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rcx
	jnz	.Lhead_loop
.Lhead_done:
	/* remaining elements: (n >> 3) blocks of 8 */
	shrq	$3, %rdi
	je	.Ldone

	vmovq	%rax, %xmm6
	vpbroadcastq	%xmm6, %ymm6	/* ymm6 = running total */

	.p2align	4
.Lblock8:
	vmovdqu	(%rsi), %ymm1		/* a[i+0 .. i+3] */
	vmovdqu	32(%rsi), %ymm2		/* a[i+4 .. i+7] */

	/* ---- inclusive prefix sum of the first 4 elements ---- */
	vpslldq	$8, %ymm1, %ymm3	/* [0,a0, 0,a2]            */
	vpaddq	%ymm3, %ymm1, %ymm4	/* [a0,a0+a1, a2,a2+a3]    */
	vpermq	$0xF5, %ymm4, %ymm5	/* lane totals             */
	vperm2i128 $0x08, %ymm5, %ymm5, %ymm5	/* [0,0, a0+a1, a0+a1] */
	vpaddq	%ymm4, %ymm5, %ymm1	/* s0 = scan of a[i+0..i+3] */

	/* ---- inclusive prefix sum of the second 4 elements ---- */
	vpslldq	$8, %ymm2, %ymm3
	vpaddq	%ymm3, %ymm2, %ymm4
	vpermq	$0xF5, %ymm4, %ymm5
	vperm2i128 $0x08, %ymm5, %ymm5, %ymm5
	vpaddq	%ymm4, %ymm5, %ymm2	/* s1 = scan of a[i+4..i+7] */

	/* ---- add the running total and carry it forward ---- */
	vpaddq	%ymm6, %ymm1, %ymm1
	vpermq	$0xFF, %ymm1, %ymm6	/* total after block 0 */
	vpaddq	%ymm6, %ymm2, %ymm2
	vpermq	$0xFF, %ymm2, %ymm6	/* total after block 1 */

	vmovdqu	%ymm1, (%rdx)
	vmovdqu	%ymm2, 32(%rdx)

	addq	$64, %rsi
	addq	$64, %rdx
	decq	%rdi
	jnz	.Lblock8

.Ldone:
	vzeroupper
	ret
	.size	prefix_sum, .-prefix_sum

	.section	.note.GNU-stack,"",@progbits

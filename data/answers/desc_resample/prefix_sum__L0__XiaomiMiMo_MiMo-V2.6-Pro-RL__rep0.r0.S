/*
 *   void prefix_sum(long n, const long *a, long *out);
 *
 * System V AMD64:  rdi = n, rsi = a, rdx = out
 *
 * Strategy
 * --------
 * The first (n & 7) elements are consumed by a scalar loop, so that the
 * number of remaining elements is always a multiple of 8.  The vector loop
 * then processes 8 elements per iteration (two 256-bit words).
 *
 * For a 4-element group x = [x0, x1, x2, x3] the in-group inclusive prefix is
 *
 *     y = x + (x << 1 qword)          (shift is 128-bit-lane local: vpslldq $8)
 *         = [x0, x0+x1, x2, x2+x3]
 *     p = y + [0, 0, y1, y1]          (y1 = y[1] = x0+x1)
 *         = [x0, x0+x1, x0+x1+x2, x0+x1+x2+x3]
 *
 * The running total is kept broadcast in %ymm0 and added to every group.
 * After a group is written out, %ymm0 is refreshed from the top element of the
 * group, i.e. s = old_s + sum(group), which is exactly the last pending value.
 *
 * No callee-saved registers are touched and no calls are made.
 */

	.text
	.p2align 4
	.globl	prefix_sum
	.type	prefix_sum, @function
prefix_sum:

	/* ---------- scalar head: handle n & 7 elements ---------- */

	xorl	%eax, %eax			/* i = 0                          */
	xorl	%r8d, %r8d			/* s = 0                          */
	movq	%rdi, %rcx
	andq	$7, %rcx			/* rcx = n & 7                    */
	je	.Lvec_init

	.p2align 4
.Lscalar:
	movq	(%rsi,%rax,8), %r9
	addq	%r9, %r8
	movq	%r8, (%rdx,%rax,8)
	addq	$1, %rax
	subq	$1, %rcx
	jnz	.Lscalar

	/* ---------- vector body: 8 elements per iteration ---------- */

.Lvec_init:
	vmovq		%r8, %xmm0
	vpbroadcastq	%xmm0, %ymm0		/* ymm0 = [s, s, s, s]            */
	movq		%rdi, %rcx
	shrq		$3, %rcx		/* iterations = n >> 3            */
	testq		%rcx, %rcx
	je		.Ldone

	.p2align 4
.Lchunk:

	/* group 0: a[i .. i+3] */

	vmovdqu		(%rsi,%rax,8), %ymm1
	vpslldq		$8, %ymm1, %ymm2	/* [0, x0, 0, x2]                 */
	vpaddq		%ymm2, %ymm1, %ymm1	/* [x0, x0+x1, x2, x2+x3]         */
	vpermq		$0x55, %ymm1, %ymm2	/* broadcast lane 1 = x0+x1       */
	vpaddq		%ymm2, %ymm1, %ymm3
	vpblendd	$0xF0, %ymm3, %ymm1, %ymm1
						/* lanes 2,3 from %ymm3 (addend)  */
	vpaddq		%ymm0, %ymm1, %ymm1	/* + running total                */
	vmovdqu		%ymm1, (%rdx,%rax,8)
	vpermq		$0xFF, %ymm1, %ymm0	/* s = out[i+3]                   */

	/* group 1: a[i+4 .. i+7] */

	vmovdqu		32(%rsi,%rax,8), %ymm1
	vpslldq		$8, %ymm1, %ymm2
	vpaddq		%ymm2, %ymm1, %ymm1
	vpermq		$0x55, %ymm1, %ymm2
	vpaddq		%ymm2, %ymm1, %ymm3
	vpblendd	$0xF0, %ymm3, %ymm1, %ymm1
	vpaddq		%ymm0, %ymm1, %ymm1
	vmovdqu		%ymm1, 32(%rdx,%rax,8)
	vpermq		$0xFF, %ymm1, %ymm0	/* s = out[i+7]                   */

	addq		$8, %rax
	subq		$1, %rcx
	jnz		.Lchunk

.Ldone:
	vzeroupper
	ret

	.size	prefix_sum, .-prefix_sum

	.section	.note.GNU-stack,"",@progbits

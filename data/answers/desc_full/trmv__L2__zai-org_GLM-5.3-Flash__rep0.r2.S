/*
 * void trmv(long n, const double *L, const double *x, double *y)
 *
 * y = L x, where L is n x n lower triangular (row-major, element (i,j)
 * at index i*n+j, only j <= i is meaningful).
 *
 * Strategy: row-wise dot products. For each row i we compute
 *     y[i] = sum_{j=0..i} L[i*n+j] * x[j]
 * The valid part of each row is the contiguous prefix of length i+1.
 * It is processed as:
 *   - a vectorized loop over full 16-double blocks (4 unrolled AVX+FMA
 *     ops of 4 doubles each). The loop bound is (i+1) & ~15, so the
 *     blocks never read beyond the valid prefix j <= i, and the block
 *     end is bounded by i+1 <= n (no out-of-array access).
 *   - a scalar FMA tail loop over the remaining <= 15 elements, again
 *     bounded by i+1, so entries above the diagonal are never touched.
 *
 * Register usage (System V: rdi=n, rsi=L, rdx=x, rcx=y):
 *   %rax - pointer to current row of L
 *   %r8  - i (row index)
 *   %r9  - full = (i+1) & ~15 (number of doubles for the vector loop)
 *   %r10 - count = i+1
 *   %r11 - k (element index within row)
 *   ymm0..ymm3 - vector accumulators
 *   xmm4 - scalar tail accumulator, xmm5/xmm6/xmm7 - temps
 */
	.text
	.globl trmv
	.p2align 4
trmv:
	mov	%rsi, %rax			/* %rax = current row pointer = L */
	xor	%r8d, %r8d			/* i = 0 */

.Lrow_loop:
	lea	1(%r8), %r10			/* count = i + 1 elements in this row */
	mov	%r10, %r9
	and	$-16, %r9			/* full = count & ~15 (multiple of 16) */

	vxorps	%ymm0, %ymm0, %ymm0
	vxorps	%ymm1, %ymm1, %ymm1
	vxorps	%ymm2, %ymm2, %ymm2
	vxorps	%ymm3, %ymm3, %ymm3
	vxorps	%xmm4, %xmm4, %xmm4		/* scalar tail accumulator = 0 */

	xor	%r11d, %r11d			/* k = 0 */
	cmp	%r9, %r11
	jae	.Ltail

.Lvec_loop:
	vmovupd	(%rax,%r11,8), %ymm5
	vfmadd231pd	(%rdx,%r11,8), %ymm5, %ymm0
	vmovupd	32(%rax,%r11,8), %ymm6
	vfmadd231pd	32(%rdx,%r11,8), %ymm6, %ymm1
	vmovupd	64(%rax,%r11,8), %ymm7
	vfmadd231pd	64(%rdx,%r11,8), %ymm7, %ymm2
	vmovupd	96(%rax,%r11,8), %ymm5
	vfmadd231pd	96(%rdx,%r11,8), %ymm5, %ymm3
	add	$16, %r11			/* k += 16 doubles */
	cmp	%r9, %r11
	jb	.Lvec_loop

.Ltail:
	/* scalar tail: k runs from full to count (< 16 iterations) */
	cmp	%r10, %r9
	jae	.Lhsum
.Ltail_loop:
	vmovsd	(%rdx,%r11,8), %xmm5		/* %xmm5 = x[k] */
	vfmadd231sd	(%rax,%r11,8), %xmm5, %xmm4	/* acc += x[k] * L[row + k] */
	inc	%r11
	cmp	%r10, %r11
	jb	.Ltail_loop

.Lhsum:
	/* horizontal sum of the 4 vector accumulators */
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm0, %ymm0
	vextractf128	$1, %ymm0, %xmm1	/* %xmm1 = high two lanes */
	vaddpd	%xmm1, %xmm0, %xmm0		/* {l0+h0, l1+h1} */
	vhaddpd	%xmm0, %xmm0, %xmm0		/* both lanes = grand total */
	vaddsd	%xmm4, %xmm0, %xmm0		/* add scalar tail */
	vmovsd	%xmm0, (%rcx,%r8,8)		/* y[i] = result */

	lea	(%rax,%rdi,8), %rax		/* advance row pointer by n doubles */
	inc	%r8
	cmp	%rdi, %r8
	jb	.Lrow_loop
	vzeroupper
	ret

	.section .note.GNU-stack,"",@progbits

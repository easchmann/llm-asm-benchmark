/*
 * void prefix_sum(long n, const long *a, long *out);
 *
 * System V AMD64:  n = %rdi, a = %rsi, out = %rdx
 *
 * Strategy: 4-wide two-level inclusive scan with AVX2.
 *   - load one 4x64-bit chunk
 *   - local inclusive scan inside the chunk (shift-by-1, shift-by-2 lanes)
 *   - broadcast-add the scalar running total s
 *   - store a vector, update s from lane 3
 *   - scalar tail for the remaining n % 4 elements
 *
 * Only AVX/AVX2 (and SSE4.1 vpextrq, in its VEX form) are used.
 */

	.text
	.globl	prefix_sum
	.type	prefix_sum, @function
prefix_sum:
	/* %rax = running sum s = 0 */
	xorl	%eax, %eax

	/* defensive: nothing to do if n <= 0 */
	testq	%rdi, %rdi
	jle	.Ldone

	movq	%rdi, %rcx		/* %rcx = n                */
	andl	$3, %edi		/* %rdi = n & 3  (tail)    */
	shrq	$2, %rcx		/* %rcx = n >> 2 (chunks)  */
	jz	.Ltail

	.p2align 4
.Lloop:					/* invariant: %rax = sum of previous elements,
					   %rsi = a + 32*i, %rdx = out + 32*i       */
	/* ymm0 = [x0, x1, x2, x3] */
	vmovdqu	(%rsi), %ymm0

	/* --- local inclusive scan, shift by one element (zero fill) --- */
	/* ymm1 = [0, 0, x0, x1] */
	vperm2i128	$0x08, %ymm0, %ymm0, %ymm1
	/* ymm1 = [0, x0, x1, x2]  (per 128-bit lane shift right 8 bytes) */
	vpalignr	$8, %ymm1, %ymm0, %ymm1
	/* ymm0 = [x0, x0+x1, x1+x2, x2+x3] */
	vpaddq	%ymm1, %ymm0, %ymm0

	/* --- local inclusive scan, shift by two elements (zero fill) --- */
	/* ymm1 = [0, 0, x0, x0+x1] */
	vperm2i128	$0x08, %ymm0, %ymm0, %ymm1
	/* ymm0 = [x0, x0+x1, x0+x1+x2, x0+x1+x2+x3] */
	vpaddq	%ymm1, %ymm0, %ymm0

	/* --- add the scalar running total to all lanes --- */
	vmovq	%rax, %xmm2
	vpbroadcastq	%xmm2, %ymm2
	vpaddq	%ymm2, %ymm0, %ymm0

	/* out[4i .. 4i+3] */
	vmovdqu	%ymm0, (%rdx)

	/* s = out[4i+3]  (lane 3) */
	vextracti128	$1, %ymm0, %xmm2
	vpextrq	$1, %xmm2, %rax

	addq	$32, %rsi
	addq	$32, %rdx
	decq	%rcx
	jnz	.Lloop

.Ltail:					/* %rdi = n & 3 elements left, exact bounds */
	testq	%rdi, %rdi
	jz	.Ldone

.Lscal:
	addq	(%rsi), %rax		/* s += a[i]   */
	movq	%rax, (%rdx)		/* out[i] = s  */
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rdi
	jnz	.Lscal

.Ldone:
	vzeroupper
	ret
	.size	prefix_sum, .-prefix_sum

	.section	.note.GNU-stack,"",@progbits

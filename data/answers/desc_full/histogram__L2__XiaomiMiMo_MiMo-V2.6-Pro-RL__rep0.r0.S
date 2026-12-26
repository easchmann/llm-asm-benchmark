/*  histogram(long n, const long *data, long nbins, long *hist)
 *
 *  x86-64 Linux, System V ABI, GNU assembler (AT&T syntax).
 *
 *      %rdi = n     number of elements in data
 *      %rsi = data  pointer to n longs, each in [0, nbins-1]
 *      %rdx = nbins number of bins
 *      %rcx = hist  output array of nbins counters
 *
 *  Only caller-saved registers are used, therefore no prologue/epilogue
 *  and no stack frame are needed.  No other function is called.
 */

	.text
	.globl	histogram
	.type	histogram, @function
	.p2align	4
histogram:

	/* ------------------------------------------------------------
	 * 1) hist[0 .. nbins-1] = 0
	 *    4 longs (32 bytes) per AVX2 store, scalar tail.
	 * ------------------------------------------------------------ */
	movq	%rcx, %r8		/* r8 = running dest pointer      */
	vpxor	%ymm0, %ymm0, %ymm0	/* ymm0 = zero                    */
	movq	%rdx, %r9
	shrq	$2, %r9			/* r9 = nbins / 4                 */
	jz	.Lzero_tail

	.p2align	4
.Lzero_vec:
	vmovdqu	%ymm0, (%r8)		/* 4 longs = 0                    */
	addq	$32, %r8
	decq	%r9
	jnz	.Lzero_vec

.Lzero_tail:
	movl	%edx, %r9d
	andl	$3, %r9d		/* r9 = nbins & 3 (leftover)      */
	jz	.Lzero_done

	.p2align	4
.Lzero_rem:
	movq	$0, (%r8)
	addq	$8, %r8
	decq	%r9
	jnz	.Lzero_rem

.Lzero_done:

	/* ------------------------------------------------------------
	 * 2) hist[data[i]] += 1  for i = 0 .. n-1
	 *    Unrolled x4: the loads / address computations overlap
	 *    the read-modify-writes on the counters.
	 * ------------------------------------------------------------ */
	movq	%rcx, %r9		/* r9 = hist base                 */
	movq	%rsi, %r8		/* r8 = data pointer              */
	movq	%rdi, %r10		/* r10 = n (kept for the tail)    */
	movq	%rdi, %r11
	shrq	$2, %r11		/* r11 = n / 4                    */
	jz	.Lcount_tail

	.p2align	4
.Lcount_loop:
	movq	(%r8), %rax
	incq	(%r9,%rax,8)
	movq	8(%r8), %rax
	incq	(%r9,%rax,8)
	movq	16(%r8), %rax
	incq	(%r9,%rax,8)
	movq	24(%r8), %rax
	incq	(%r9,%rax,8)
	addq	$32, %r8
	decq	%r11
	jnz	.Lcount_loop

.Lcount_tail:
	andl	$3, %r10d		/* leftover = n & 3               */
	jz	.Ldone

	.p2align	4
.Lcount_rem:
	movq	(%r8), %rax
	incq	(%r9,%rax,8)
	addq	$8, %r8
	decq	%r10
	jnz	.Lcount_rem

.Ldone:
	vzeroupper
	ret

	.size	histogram, .-histogram

	.section	.note.GNU-stack,"",@progbits

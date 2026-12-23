/*
 * histogram.S
 *
 * void histogram(long n, const long *data, long nbins, long *hist);
 *
 * System V AMD64 ABI:   rdi = n, rsi = data, rdx = nbins, rcx = hist
 *
 * Algorithm:
 *   1) zero hist[0 .. nbins-1]
 *   2) for each i in [0, n):  hist[data[i]]++
 *
 * The counting loop is unrolled by 4 to cut loop overhead; the tail loop
 * handles the remaining 0..3 elements.
 *
 * GNU assembler, AT&T syntax.
 */

	.text
	.globl	histogram
	.type	histogram, @function
histogram:
	/* ------------------------------------------------------------
	 * 1) Clear the histogram (contents are undefined on entry).
	 * ------------------------------------------------------------ */
	mov	%rdi, %r9		/* r9 = n                         */
	mov	%rcx, %r8		/* r8 = hist (kept for counting)  */
	mov	%rdx, %rcx		/* rcx = nbins (rep stosq count)  */
	xor	%eax, %eax		/* rax = 0 = value to store       */
	cld				/* forward direction (ABI: DF=0)  */
	mov	%r8, %rdi		/* rdi = destination = hist       */
	rep	stosq			/* zero nbins 64-bit words        */

	/* ------------------------------------------------------------
	 * 2) Count occurrences of each value.
	 * ------------------------------------------------------------ */
	test	%r9, %r9
	jz	.Ldone

	mov	%r9, %rdx		/* rdx = n (for the tail)         */
	mov	%rdx, %rcx
	shr	$2, %rcx		/* rcx = n / 4   (number of 4-elem chunks) */
	jz	.Ltail			/* n < 4: only tail needed        */

.Lchunk:				/* process 4 elements per iteration */
	mov	(%rsi), %rax
	mov	8(%rsi), %rdi
	incq	(%r8,%rax,8)		/* hist[data[i+0]]++              */
	incq	(%r8,%rdi,8)		/* hist[data[i+1]]++              */
	mov	16(%rsi), %rax
	mov	24(%rsi), %rdi
	incq	(%r8,%rax,8)		/* hist[data[i+2]]++              */
	incq	(%r8,%rdi,8)		/* hist[data[i+3]]++              */
	add	$32, %rsi
	dec	%rcx
	jnz	.Lchunk

.Ltail:
	and	$3, %edx		/* remaining elements: 0..3       */
	jz	.Ldone

.Ltail_loop:
	mov	(%rsi), %rax
	add	$8, %rsi
	incq	(%r8,%rax,8)		/* hist[data[i]]++                */
	dec	%edx
	jnz	.Ltail_loop

.Ldone:
	ret
	.size	histogram, .-histogram

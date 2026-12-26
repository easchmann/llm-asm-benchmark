/*  void histogram(long n, const long *data, long nbins, long *hist);
 *
 *  System V AMD64 ABI:
 *      rdi = n      number of data elements  (>= 1)
 *      rsi = data   array of n 64-bit values, each in [0, nbins-1]
 *      rdx = nbins  number of bins           (>= 1)
 *      rcx = hist   array of nbins 64-bit counters (output only)
 *
 *  Only caller-saved registers are used, nothing is pushed/popped,
 *  and no other function is called.
 */

	.text
	.globl	histogram
	.type	histogram, @function

histogram:
	/* Register plan
	 *   r10 = hist base pointer
	 *   r8  = number of full 4-element groups
	 *   r9  = number of leftover elements (0..3)
	 *   rsi = running data pointer
	 *   r11 = scratch: current data value
	 *   rax/rcx/rdx = scratch during the zeroing phase
	 */
	movq	%rcx, %r10		/* r10 = hist            */

	movq	%rdi, %r8
	shrq	$2, %r8			/* r8  = n / 4           */
	movq	%rdi, %rax
	andq	$3, %rax
	movq	%rax, %r9		/* r9  = n % 4           */

	/* ---- phase 1: hist[0 .. nbins-1] = 0 ------------------------ */
	xorl	%eax, %eax		/* fill value = 0        */
	movq	%rdx, %rcx		/* count = nbins         */
	movq	%r10, %rdi		/* dest  = hist          */
	rep	stosq			/* zero nbins qwords     */

	testq	%r8, %r8
	jz	.Ltail

	/* ---- phase 2: hist[data[i]] += 1, four elements per pass ---- */
	.p2align 4
.Lgroup4:
	movq	(%rsi), %r11
	incq	(%r10,%r11,8)
	movq	8(%rsi), %r11
	incq	(%r10,%r11,8)
	movq	16(%rsi), %r11
	incq	(%r10,%r11,8)
	movq	24(%rsi), %r11
	incq	(%r10,%r11,8)
	addq	$32, %rsi
	decq	%r8
	jnz	.Lgroup4

	/* ---- leftover elements (0..3) -------------------------------- */
.Ltail:
	testq	%r9, %r9
	jz	.Ldone

.Lone:
	movq	(%rsi), %r11
	incq	(%r10,%r11,8)
	addq	$8, %rsi
	decq	%r9
	jnz	.Lone

.Ldone:
	ret

	.size	histogram, .-histogram

	.section	.note.GNU-stack,"",@progbits

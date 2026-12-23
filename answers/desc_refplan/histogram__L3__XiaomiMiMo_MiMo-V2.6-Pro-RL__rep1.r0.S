/*
 * void histogram(long n, const long *data, long nbins, long *hist);
 *
 * System V AMD64: n = rdi, data = rsi, nbins = rdx, hist = rcx
 *
 * hist is output-only (undefined on entry), so it is cleared first.
 * Then for each i in [0, n): hist[data[i]]++.
 * All data values are in [0, nbins-1], so no bounds checks are needed.
 */

	.text
	.globl histogram
	.type histogram,@function
	.p2align 4
histogram:
	/* save the arguments that rep stosq would clobber */
	movq	%rdi, %r9		/* r9  = n       */
	movq	%rcx, %r10		/* r10 = hist    */

	/* --- phase 1: hist[b] = 0 for b = 0 .. nbins-1 --- */
	xorl	%eax, %eax		/* rax = 0       (stosq value) */
	movq	%r10, %rdi		/* rdi = hist    (stosq dest)  */
	movq	%rdx, %rcx		/* rcx = nbins   (stosq count) */
	cld				/* ABI guarantees DF=0 */
	rep stosq

	/* --- phase 2: hist[data[i]]++ for i = 0 .. n-1 --- */
	xorl	%eax, %eax		/* rax = i */
	.p2align 4
.Lcount:
	cmpq	%r9, %rax
	jge	.Ldone
	movq	(%rsi,%rax,8), %r8	/* r8 = data[i]  */
	incq	(%r10,%r8,8)		/* hist[r8]++    */
	incq	%rax
	jmp	.Lcount

.Ldone:
	ret
	.size histogram, .-histogram

	.section .note.GNU-stack,"",@progbits

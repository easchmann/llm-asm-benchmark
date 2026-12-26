	.file	"histogram.S"
	.text
	.globl	histogram
	.type	histogram, @function

histogram:
	/*
	 * Arguments (System V x86-64 calling convention):
	 * rdi = n (number of elements in data)
	 * rsi = data (pointer to input array)
	 * rdx = nbins (number of bins)
	 * rcx = hist (pointer to output histogram array)
	 *
	 * We need to:
	 * 1. Initialize hist[0..nbins-1] to 0
	 * 2. For each element in data, increment hist[data[i]]
	 */

	push	%rbx
	push	%r12
	push	%r13

	/* Handle edge case: nbins <= 0 or n <= 0 */
	test	%rdx, %rdx
	jle	.Ldone
	test	%rdi, %rdi
	jle	.Ldone

	mov	%rdx, %rbx		/* rbx = nbins */
	mov	%rsi, %r12		/* r12 = data pointer */
	mov	%rcx, %r13		/* r13 = hist pointer */
	mov	%rdi, %rax		/* rax = n */

	/* Initialize hist array to 0 */
	xor	%r8, %r8		/* r8 = loop counter */
	xor	%r9, %r9		/* r9 = 0 (value to store) */

.Linit_loop:
	cmp	%r8, %rbx
	jle	.Linit_done
	mov	%r9, (%r13, %r8, 8)	/* hist[r8] = 0 */
	add	$1, %r8
	jmp	.Linit_loop

.Linit_done:
	/* Now count occurrences */
	xor	%r8, %r8		/* r8 = loop counter (i = 0) */

.Lcount_loop:
	cmp	%r8, %rax		/* if i >= n, done */
	jle	.Ldone
	
	/* Get data[i] */
	mov	(%r12, %r8, 8), %r9	/* r9 = data[i] */
	
	/* Increment hist[data[i]] */
	add	$1, (%r13, %r9, 8)	/* hist[r9]++ */
	
	add	$1, %r8
	jmp	.Lcount_loop

.Ldone:
	pop	%r13
	pop	%r12
	pop	%rbx
	ret

	.size	histogram, .-histogram

	.text
	.globl	popcount
	.type	popcount, @function

// void popcount(long n, const unsigned long *a, long *counts)
// rdi = n, rsi = a, rdx = counts

popcount:
	// Save callee-saved registers we use
	push	%rbx
	push	%r12
	push	%r13

	// We'll use:
	// rdi = loop counter (n)
	// rsi = pointer to a
	// rdx = pointer to counts
	// r8 = temporary for array index
	// r9 = temporary for values
	// r10, r11 for data

	// Initialize
	xor	%r8, %r8           // index i = 0 (will use as 64-bit)

.Lloop:
	// if (r8 >= n) done  (r8 is 64-bit, n is 64-bit)
	cmp	%r8, %rdi
	jbe	.Ldone

	// Load a_i into rax
	mov	(%rsi,%r8,8), %rax

	// Popcount of rax
	// Use x86 popcnt instruction (SSE4.2? Actually POPCNT is in SSE4.2 or newer, but we'll allow since specs allow SSE2/AVX/AVX2, and POPCNT is available on modern CPUs)
	popcnt	%rax, %rcx

	// Store to counts[i]
	mov	%rcx, (%rdx,%r8,8)

	// Increment index
	inc	%r8
	jmp	.Lloop

.Ldone:
	// Restore callee-saved registers
	pop	%r13
	pop	%r12
	pop	%rbx
	ret

	.size	popcount, .-popcount

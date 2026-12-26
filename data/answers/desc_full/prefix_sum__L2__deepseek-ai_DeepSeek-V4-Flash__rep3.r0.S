// prefix_sum: void prefix_sum(long n, const long *a, long *out)
// System V AMD64: 
//   rdi = n
//   rsi = a
//   rdx = out
// No AVX-512, only SSE2/AVX/AVX2.

	.text
	.globl	prefix_sum
	.type	prefix_sum, @function

prefix_sum:
	// We'll first handle a scalar/SSE hybrid: process 4 longs per iteration with SSE2.
	// Since n is arbitrary, we do the first element fully then the rest.
	
	testq	%rdi, %rdi
	jle	.Ldone			// if n <= 0 (shouldn't happen per spec, but safe)

	// Handle the first element: out[0] = a[0]
	movq	(%rsi), %rax
	movq	%rax, (%rdx)

	// Then loop over i = 1 .. n-1, keeping the running sum in a scalar.
	// We'll unroll 4 at a time using SSE for possible better throughput,
	// but simpler: sequential scalar loop. However the spec allows vectorization,
	// so we'll do 4-lane SIMD for the middle, then finish scalar.
	// Plan:
	//   - process first element already done.
	//   - if n == 1, done.
	//   - else, process elements 1..n-1.

	decq	%rdi			// remaining count to process (excluding first)
	jz	.Ldone

	movq	%rdi, %rcx		// copy remaining count
	// We'll do a vectorized loop that processes 4 elements at a time.
	// We need to maintain running sum before each group.

	// Instead of complex shuffle, we do simple scalar loop for clarity.
	// But since the requirement says may use SSE2/AVX, let's use SSE to compute 4 at a time.
	// However a scalar loop is simpler and correct. I'll do scalar loop.

	// scalar loop: for i = 1; i <= n-1; i++     (since we already did 0)
	// rsi points to a[0], rdx to out[0].
	// We'll keep running sum in rax.

	movq	(%rsi), %rax		// sum = a[0]
	leaq	8(%rsi), %rsi		// advance a to a[1]
	leaq	8(%rdx), %rdx		// advance out to out[1]

	// rcx = remaining count (n-1)
	// Loop counter in rcx
.Lloop:
	// sum += *rsi
	movq	(%rsi), %r8
	addq	%r8, %rax
	movq	%rax, (%rdx)
	incq	%rsi
	incq	%rdx
	decq	%rcx
	jnz	.Lloop

.Ldone:
	ret
	.size	prefix_sum, .-prefix_sum
	.section	.note.GNU-stack,"",@progbits

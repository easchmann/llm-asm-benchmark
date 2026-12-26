	.text
	.globl	scal
	.type	scal, @function
scal:
	// Arguments (System V calling convention):
	// rdi: n (long) - number of elements
	// xmm0: a (double) - scalar value
	// rsi: x (double*) - pointer to array
	
	cmp	$0, %rdi
	jle	.L_end
	
	// Check if we can use AVX2 (4 elements at a time)
	cmp	$4, %rdi
	jl	.L_sse2_setup
	
	// AVX2 loop: process 4 doubles at a time
	// Broadcast scalar a to all 4 elements of ymm0
	vbroadcastsd	%xmm0, %ymm0
	
	mov	$0, %rax		// index counter
	mov	%rdi, %rcx
	shr	$2, %rcx		// rcx = n / 4 (number of 4-element blocks)
	
.L_avx2_loop:
	cmp	$0, %rcx
	jle	.L_handle_remainder
	
	// Load 4 doubles from x[rax*8]
	vmovupd	(%rsi, %rax, 8), %ymm1
	
	// Multiply by a
	vmulpd	%ymm0, %ymm1, %ymm1
	
	// Store back
	vmovupd	%ymm1, (%rsi, %rax, 8)
	
	// Increment index by 4
	add	$4, %rax
	dec	%rcx
	jmp	.L_avx2_loop
	
.L_handle_remainder:
	// Handle remaining elements (0-3)
	mov	%rdi, %rcx
	and	$3, %rcx		// rcx = n % 4
	cmp	$0, %rcx
	jle	.L_end
	
	// Process remaining elements with SSE2
	// rax already points to the first unprocessed element
	
.L_sse2_remainder:
	cmp	$0, %rcx
	jle	.L_end
	
	// Load one double
	movsd	(%rsi, %rax, 8), %xmm1
	
	// Multiply by a
	mulsd	%xmm0, %xmm1
	
	// Store back
	movsd	%xmm1, (%rsi, %rax, 8)
	
	// Increment and continue
	inc	%rax
	dec	%rcx
	jmp	.L_sse2_remainder
	
.L_sse2_setup:
	// For small n, use SSE2 scalar loop
	mov	$0, %rax		// index counter
	
.L_sse2_loop:
	cmp	%rdi, %rax
	jge	.L_end
	
	// Load one double from x[rax]
	movsd	(%rsi, %rax, 8), %xmm1
	
	// Multiply by a (in xmm0)
	mulsd	%xmm0, %xmm1
	
	// Store back to x[rax]
	movsd	%xmm1, (%rsi, %rax, 8)
	
	// Increment counter
	inc	%rax
	jmp	.L_sse2_loop
	
.L_end:
	ret
	.size	scal, .-scal

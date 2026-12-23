	.text
	.globl scal
	.type scal, @function

scal:
	/* Arguments:
	   rdi = n (number of elements)
	   xmm0 = a (scalar multiplier, double)
	   rsi = x (pointer to array of doubles)
	*/
	
	/* Handle n <= 0 */
	test	%rdi, %rdi
	jle	.L_done
	
	/* Broadcast scalar a to all lanes of a 256-bit register for AVX2 */
	vunpcklpd	%xmm0, %xmm0, %xmm0	/* Create xmm0 = [a, a] */
	vinsertf128	$1, %xmm0, %ymm0, %ymm0	/* Create ymm0 = [a, a, a, a] */
	
	/* Process 4 elements at a time with AVX2 */
	mov	%rdi, %rax
	shr	$2, %rax		/* rax = n / 4 (number of 4-element chunks) */
	
	xor	%rcx, %rcx		/* rcx = index counter (0-based) */
	
	test	%rax, %rax
	jz	.L_scalar_loop_start
	
.L_avx2_loop:
	/* Load 4 doubles (32 bytes) */
	vmovupd	(%rsi, %rcx, 8), %ymm1
	
	/* Multiply by scalar a */
	vmulpd	%ymm0, %ymm1, %ymm1
	
	/* Store back */
	vmovupd	%ymm1, (%rsi, %rcx, 8)
	
	/* Increment counter by 4 */
	add	$4, %rcx
	cmp	%rcx, %rax
	jne	.L_avx2_loop
	
	/* Handle remaining elements (0-3) */
.L_scalar_loop_start:
	mov	%rdi, %rax
	and	$3, %rax		/* rax = n % 4 (remaining elements) */
	test	%rax, %rax
	jz	.L_done
	
	/* rcx already has the starting index for remaining elements */
	mov	%rax, %rdx		/* rdx = count of remaining elements */
	xor	%rax, %rax		/* rax = loop counter (0-based) */
	
.L_scalar_loop:
	/* Load one double from x[rcx + rax] */
	movsd	(%rsi, %rcx, 8), %xmm1
	
	/* Multiply by scalar a (still in xmm0) */
	mulsd	%xmm0, %xmm1
	
	/* Store back */
	movsd	%xmm1, (%rsi, %rcx, 8)
	
	/* Move to next element */
	add	$1, %rcx
	add	$1, %rax
	
	/* Check if done */
	cmp	%rax, %rdx
	jne	.L_scalar_loop
	
.L_done:
	ret
	
	.size scal, .-scal

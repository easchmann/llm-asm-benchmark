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
	shr	$2, %rax		/* rax = n / 4 */
	
	test	%rax, %rax
	jz	.L_scalar_loop
	
	xor	%rcx, %rcx		/* rcx = index counter */
	
.L_avx2_loop:
	/* Load 4 doubles (32 bytes) */
	vmovupd	(%rsi, %rcx, 8), %ymm1
	
	/* Multiply by scalar a */
	vmulpd	%ymm0, %ymm1, %ymm1
	
	/* Store back */
	vmovupd	%ymm1, (%rsi, %rcx, 8)
	
	/* Increment counter */
	add	$4, %rcx
	cmp	%rcx, %rax
	jne	.L_avx2_loop
	
	/* Handle remaining elements (0-3) */
	mov	%rdi, %rax
	and	$3, %rax		/* rax = n % 4 */
	test	%rax, %rax
	jz	.L_done
	
.L_scalar_loop:
	/* Process remaining elements one by one */
	mov	%rcx, %rdx		/* rdx = current index */
	
.L_scalar_loop_continue:
	/* Load one double */
	movsd	(%rsi, %rdx, 8), %xmm1
	
	/* Multiply by scalar a */
	mulsd	%xmm0, %xmm1
	
	/* Store back */
	movsd	%xmm1, (%rsi, %rdx, 8)
	
	/* Increment and check */
	inc	%rdx
	cmp	%rax, %rdx
	jl	.L_scalar_loop_continue
	
.L_done:
	ret
	
	.size scal, .-scal

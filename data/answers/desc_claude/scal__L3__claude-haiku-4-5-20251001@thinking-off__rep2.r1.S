	.text
	.globl scal
	.type scal, @function
scal:
	/* Arguments:
	   rdi = n (number of elements)
	   xmm0 = a (scalar multiplier, double)
	   rsi = x (pointer to array of doubles)
	*/
	
	/* Handle edge case where n <= 0 */
	cmp $0, %rdi
	jle .L_done
	
	mov $0, %rax		/* index = 0 */
	
	/* Check if we have enough elements for AVX2 */
	cmp $4, %rdi
	jl .L_scalar_loop
	
	/* Use AVX2 to process 4 doubles at a time */
	vbroadcastsd %xmm0, %ymm0
	
	mov %rdi, %rcx
	sub $3, %rcx		/* rcx = n - 3, last index we can safely process 4 elements */
	
.L_avx2_loop:
	cmp %rcx, %rax
	jge .L_avx2_end
	
	/* Load 4 doubles from x[i] */
	vmovupd (%rsi,%rax,8), %ymm1
	
	/* Multiply by a */
	vmulpd %ymm0, %ymm1, %ymm1
	
	/* Store back */
	vmovupd %ymm1, (%rsi,%rax,8)
	
	add $4, %rax
	jmp .L_avx2_loop
	
.L_avx2_end:
	/* Handle remaining elements with scalar operations */
	
.L_scalar_loop:
	cmp %rdi, %rax
	jge .L_done
	
	/* Load x[i] */
	movsd (%rsi,%rax,8), %xmm1
	
	/* Multiply by a */
	mulsd %xmm0, %xmm1
	
	/* Store back */
	movsd %xmm1, (%rsi,%rax,8)
	
	inc %rax
	jmp .L_scalar_loop
	
.L_done:
	vzeroupper		/* Clear upper half of YMM registers */
	ret
	
	.size scal, .-scal

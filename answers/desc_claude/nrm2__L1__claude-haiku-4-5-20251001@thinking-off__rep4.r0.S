	.text
	.globl nrm2
	.type nrm2, @function

nrm2:
	/*
	 * rdi = n (number of elements)
	 * rsi = x (pointer to double array)
	 * 
	 * Returns in xmm0: sqrt(sum of squares)
	 */
	
	/* Handle edge case: n < 1 */
	cmp	$0, %rdi
	jle	.L_zero
	
	vxorpd	%ymm0, %ymm0, %ymm0	/* ymm0 = 0 (accumulator for sum) */
	xor	%rax, %rax			/* rax = loop counter */
	
	/* Process 4 doubles at a time with AVX2 */
	mov	%rdi, %rcx
	shr	$2, %rcx			/* rcx = n / 4 */
	jz	.L_remainder		/* if n < 4, go to remainder handling */
	
.L_loop_avx2:
	/* Load 4 doubles from x[rax] to x[rax+3] */
	vmovupd	(%rsi, %rax, 8), %ymm1
	
	/* Multiply each element by itself */
	vmulpd	%ymm1, %ymm1, %ymm1
	
	/* Add to accumulator */
	vaddpd	%ymm1, %ymm0, %ymm0
	
	/* Move to next 4 elements */
	add	$4, %rax
	dec	%rcx
	jnz	.L_loop_avx2
	
.L_remainder:
	/* Handle remaining elements (0-3) */
	mov	%rdi, %rcx
	and	$3, %rcx			/* rcx = n % 4 */
	jz	.L_sum_avx2
	
	/* Process remaining elements one by one */
.L_loop_scalar:
	movsd	(%rsi, %rax, 8), %xmm1
	mulsd	%xmm1, %xmm1
	cvtpd2pd %xmm1, %xmm1		/* Convert to double precision */
	vcvtss2sd %xmm1, %xmm1, %xmm1	/* Ensure proper format */
	
	/* Add to ymm0 (need to handle carefully) */
	vpermilpd $0, %xmm1, %xmm1
	vcvtsd2pd %xmm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	
	add	$1, %rax
	dec	%rcx
	jnz	.L_loop_scalar
	
.L_sum_avx2:
	/* Sum up the 4 values in ymm0 */
	vextractf128 $1, %ymm0, %xmm1	/* xmm1 = upper 128 bits of ymm0 */
	vaddpd	%xmm0, %xmm1, %xmm1	/* xmm1 = [x0+x2, x1+x3] */
	vpermilpd $1, %xmm1, %xmm2		/* xmm2 = [x1+x3, x0+x2] */
	vaddsd	%xmm2, %xmm1, %xmm0	/* xmm0 = (x0+x2) + (x1+x3) */
	
	/* Take square root */
	vsqrtsd	%xmm0, %xmm0, %xmm0
	
	vzeroupper				/* Clear upper bits of ymm registers */
	ret
	
.L_zero:
	/* Return 0.0 for n <= 0 */
	vxorpd	%xmm0, %xmm0, %xmm0
	ret
	
	.size nrm2, .-nrm2

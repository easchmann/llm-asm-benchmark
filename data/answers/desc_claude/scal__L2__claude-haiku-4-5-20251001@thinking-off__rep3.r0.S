	.file	"scal.S"
	.text
	.globl	scal
	.type	scal, @function
scal:
	/* Arguments (System V x86-64 calling convention):
	   rdi = n (number of elements)
	   xmm0 = a (scalar double)
	   rsi = x (pointer to array of doubles)
	*/
	
	/* Handle edge case: n <= 0 */
	cmp	$0, %rdi
	jle	.Lreturn
	
	/* Broadcast scalar a to all elements of xmm0 */
	/* xmm0 already contains 'a' in the low 64 bits */
	unpcklpd	%xmm0, %xmm0	/* xmm0 = [a, a] */
	
	/* Check if we can use AVX2 for faster processing */
	cmp	$4, %rdi
	jl	.Lsse_loop
	
	/* Use AVX2 with ymm registers for 4 doubles at once */
	vpermq	$0, %ymm0, %ymm0	/* Broadcast a to all 4 positions in ymm0 */
	
	mov	%rdi, %rcx
	shr	$2, %rcx		/* rcx = n / 4 (number of 4-element chunks) */
	xor	%rax, %rax		/* rax = 0 (index) */
	
.Lavx2_loop:
	cmp	$0, %rcx
	jle	.Lremaining
	
	vmovupd	(%rsi, %rax, 8), %ymm1	/* Load 4 doubles from x */
	vmulpd	%ymm0, %ymm1, %ymm1	/* Multiply by a */
	vmovupd	%ymm1, (%rsi, %rax, 8)	/* Store back */
	
	add	$4, %rax
	dec	%rcx
	jmp	.Lavx2_loop
	
.Lremaining:
	/* Handle remaining elements (0-3) */
	mov	%rdi, %rcx
	and	$3, %rcx		/* rcx = n % 4 */
	cmp	$0, %rcx
	jle	.Lreturn
	
.Lsse_loop:
	cmp	$0, %rcx
	jle	.Lreturn
	
	movupd	(%rsi, %rax, 8), %xmm1	/* Load 2 doubles */
	mulpd	%xmm0, %xmm1		/* Multiply by a */
	movupd	%xmm1, (%rsi, %rax, 8)	/* Store back */
	
	add	$2, %rax
	sub	$2, %rcx
	cmp	$0, %rcx
	jg	.Lsse_loop
	
	/* Handle last element if n was odd */
	test	$1, %rdi
	jz	.Lreturn
	
	movsd	(%rsi, %rax, 8), %xmm1	/* Load 1 double */
	mulsd	%xmm0, %xmm1		/* Multiply by a */
	movsd	%xmm1, (%rsi, %rax, 8)	/* Store back */
	
.Lreturn:
	ret
	
	.size	scal, .-scal

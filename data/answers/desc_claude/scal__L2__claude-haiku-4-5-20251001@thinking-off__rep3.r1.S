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
	
	/* Prepare scalar a for use in both SSE and AVX2 */
	/* xmm0 already contains 'a' */
	
	/* Check if we can use AVX2 (need at least 4 elements) */
	cmp	$4, %rdi
	jl	.Lsse_only
	
	/* Set up for AVX2 processing */
	/* Create ymm0 with a in all 4 double positions */
	vbroadcastsd	%xmm0, %ymm0	/* ymm0 = [a, a, a, a] */
	
	mov	%rdi, %rcx
	shr	$2, %rcx		/* rcx = n / 4 (number of 4-element chunks) */
	xor	%rax, %rax		/* rax = 0 (element index) */
	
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
	
	/* Process remaining elements with SSE */
	cmp	$2, %rcx
	jl	.Lremaining_1
	
	/* Process 2 elements */
	movupd	(%rsi, %rax, 8), %xmm1	/* Load 2 doubles */
	mulpd	%xmm0, %xmm1		/* Multiply by a */
	movupd	%xmm1, (%rsi, %rax, 8)	/* Store back */
	
	add	$2, %rax
	sub	$2, %rcx
	
.Lremaining_1:
	cmp	$1, %rcx
	jne	.Lreturn
	
	/* Process last element */
	movsd	(%rsi, %rax, 8), %xmm1	/* Load 1 double */
	mulsd	%xmm0, %xmm1		/* Multiply by a */
	movsd	%xmm1, (%rsi, %rax, 8)	/* Store back */
	jmp	.Lreturn
	
.Lsse_only:
	/* Use only SSE for small n */
	xor	%rax, %rax		/* rax = 0 (element index) */
	mov	%rdi, %rcx
	
.Lsse_loop:
	cmp	$2, %rcx
	jl	.Lsse_remaining_1
	
	movupd	(%rsi, %rax, 8), %xmm1	/* Load 2 doubles */
	mulpd	%xmm0, %xmm1		/* Multiply by a */
	movupd	%xmm1, (%rsi, %rax, 8)	/* Store back */
	
	add	$2, %rax
	sub	$2, %rcx
	jmp	.Lsse_loop
	
.Lsse_remaining_1:
	cmp	$1, %rcx
	jne	.Lreturn
	
	/* Process last element */
	movsd	(%rsi, %rax, 8), %xmm1	/* Load 1 double */
	mulsd	%xmm0, %xmm1		/* Multiply by a */
	movsd	%xmm1, (%rsi, %rax, 8)	/* Store back */
	
.Lreturn:
	ret
	
	.size	scal, .-scal

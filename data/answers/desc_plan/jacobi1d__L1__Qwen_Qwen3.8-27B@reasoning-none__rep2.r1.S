	.text
	.globl jacobi1d
	.type	jacobi1d, @function

	.align 16

/*
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * System V x86-64 calling convention:
 *   %rdi = tsteps
 *   %rsi = n
 *   %rdx = A
 *   %rcx = B
 *
 * Callee-saved: %rbx, %r12, %r13, %r14, %r15
 */

jacobi1d:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* Load 1/3 into %ymm7 using vmovddup from memory */
	vmovddup	%ymm7, const_1_3(%rip)

	/* Set up pointers */
	/* %rdx = A, %rcx = B */
	/* Interior: indices 1 to n-2, count = n-2 */

	/* %r14 = tsteps (outer loop counter) */
	movq	%rdi, %r14

	/* %r15 = n (number of elements) */
	movq	%rsi, %r15

	movq	%rdx, %rbx		/* %rbx = A */
	movq	%rcx, %r12		/* %r12 = B */

.Louter_loop:
	/* 
	 * Inner loop 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 for i = 1 to n-2
	 * 
	 * Setup pointers for this inner loop:
	 * %r13 = i (starts at 1)
	 * %rax = pointer to A[i-1] = A + (i-1)*8
	 * %r8 = pointer to B[i] = B + i*8
	 */
	movq	%rbx, %rax		/* %rax = A */
	movq	%r12, %r8		/* %r8 = B */
	movq	$1, %r13		/* i = 1 */

.Lvec_loop_b_from_a:
	/* Check if we can do vector: i <= n-5 */
	movq	%r13, %r9
	addq	$5, %r9		/* r9 = i + 5 */
	cmpq	%r15, %r9		/* compare n with i+5 */
	jb	.Lscalar_loop_b_from_a	/* if n >= i+5, go to scalar */

	/* 
	 * Vector computation for 4 elements starting at array index i
	 * %rax currently points to A[i-1] because:
	 *   Initially %rax = A, i=1, so A[i-1] = A[0].
	 *   After each vector iteration, we advance %rax by 32 bytes (4 doubles) and i by 4.
	 *   So %rax always points to A[i-1].
	 */
	
	/* Load A[i-1..i+2] from %rax */
	vmovupd	%ymm0, (%rax)
	/* Load A[i..i+3] from %rax+8 */
	vmovupd	%ymm1, 8(%rax)
	/* Load A[i+1..i+4] from %rax+16 */
	vmovupd	%ymm2, 16(%rax)
	
	/* Sum: v0 + v1 */
	vaddpd	%ymm1, %ymm0, %ymm0
	/* Sum: + v2 */
	vaddpd	%ymm2, %ymm0, %ymm0
	/* Multiply by 1/3 */
	vmulpd	%ymm7, %ymm0, %ymm0
	/* Store to B[i..i+3] at %r8 */
	vmovupd	%ymm0, (%r8)
	
	/* Advance pointers and index */
	addq	$32, %rax		/* next A[i-1] */
	addq	$32, %r8		/* next B[i] */
	addq	$4, %r13		/* i += 4 */
	
	jmp	.Lvec_loop_b_from_a

.Lscalar_loop_b_from_a:
	/* Scalar loop for remaining i values: i <= n-2 */
	/* 
	 * %rax points to A[i-1]
	 * %r8 points to B[i]
	 */
	cmpq	%r15, %r13		/* compare n with i */
	jae	.Lend_inner1		/* if n <= i, we're done (i > n-2) */
	
.Lscalar_b_from_a:
	/* Load A[i-1], A[i], A[i+1] */
	movsd	(%rax), %xmm0		/* A[i-1] */
	movsd	8(%rax), %xmm1		/* A[i] */
	movsd	16(%rax), %xmm2		/* A[i+1] */
	
	/* Sum */
	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0
	/* Multiply by 1/3: use scalar constant */
	mulsd	const_1_3(%rip), %xmm0
	/* Store to B[i] */
	movsd	%xmm0, (%r8)
	
	/* Advance */
	addq	$8, %rax
	addq	$8, %r8
	addq	$1, %r13
	
	cmpq	%r15, %r13
	jb	.Lscalar_b_from_a	/* while i < n, i.e., i <= n-1; we need i <= n-2 so i < n */
	
.Lend_inner1:
	/* 
	 * Inner loop 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 for i = 1 to n-2
	 * Swap roles: now reading from B, writing to A
	 */
	movq	%r12, %rax		/* %rax = B */
	movq	%rbx, %r8		/* %r8 = A */
	movq	$1, %r13		/* i = 1 */

.Lvec_loop_a_from_b:
	/* Check if we can do vector: i <= n-5 */
	movq	%r13, %r9
	addq	$5, %r9
	cmpq	%r15, %r9
	jb	.Lscalar_loop_a_from_b

	/* %rax points to B[i-1] */
	vmovupd	%ymm0, (%rax)
	vmovupd	%ymm1, 8(%rax)
	vmovupd	%ymm2, 16(%rax)
	
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm2, %ymm0, %ymm0
	vmulpd	%ymm7, %ymm0, %ymm0
	vmovupd	%ymm0, (%r8)
	
	addq	$32, %rax
	addq	$32, %r8
	addq	$4, %r13
	
	jmp	.Lvec_loop_a_from_b

.Lscalar_loop_a_from_b:
	cmpq	%r15, %r13
	jae	.Lend_inner2
	
.Lscalar_a_from_b:
	movsd	(%rax), %xmm0		/* B[i-1] */
	movsd	8(%rax), %xmm1		/* B[i] */
	movsd	16(%rax), %xmm2		/* B[i+1] */
	
	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0
	mulsd	const_1_3(%rip), %xmm0
	movsd	%xmm0, (%r8)
	
	addq	$8, %rax
	addq	$8, %r8
	addq	$1, %r13
	
	cmpq	%r15, %r13
	jb	.Lscalar_a_from_b
	
.Lend_inner2:
	/* Decrement outer loop counter */
	decq	%r14
	jne	.Louter_loop

	/* Epilogue */
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.section	.rodata
	.align	8
const_1_3:
	.quad	0x3FD5555555555555	/* 1/3 as double */
	.previous

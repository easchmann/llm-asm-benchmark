	.section .rodata
	.p2align 3
.LC_eighth:
	.double 0.125

	.text
	.globl heat3d
	.type heat3d, @function
heat3d:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* Count half-steps: A -> B, then B -> A for each time step. */
	addq	%rdi, %rdi

	/* r15 = 8*n*n, the byte distance between adjacent i-planes. */
	movq	%rsi, %r15
	imulq	%rsi, %r15
	shlq	$3, %r15

	/*
	 * Vector k values start at 1 and stop at
	 *     1 + ((n - 2) & -4).
	 * The remaining k values, if any, are handled scalar.
	 */
	leaq	-2(%rsi), %r11
	andq	$-4, %r11
	incq	%r11

	vbroadcastsd	.LC_eighth(%rip), %ymm15

.Lhalf_step:
	movl	$1, %r8d			/* i = 1 */

.Li_loop:
	movl	$1, %r9d			/* j = 1 */

.Lj_loop:
	/*
	 * Form source and destination pointers to element (i,j,0).
	 * r10 is temporarily the element offset (i*n+j)*n.
	 */
	movq	%r8, %r10
	imulq	%rsi, %r10
	addq	%r9, %r10
	imulq	%rsi, %r10
	leaq	(%rdx,%r10,8), %rax		/* source centre line */
	leaq	(%rcx,%r10,8), %r14		/* destination line */

	/* Lines for i-1, i+1, j-1, and j+1. */
	movq	%rax, %rbx
	subq	%r15, %rbx			/* i-1 */
	leaq	(%rax,%r15), %rbp		/* i+1 */

	movq	%rsi, %r10
	shlq	$3, %r10			/* 8*n */
	movq	%rax, %r12
	subq	%r10, %r12			/* j-1 */
	leaq	(%rax,%rsi,8), %r13		/* j+1 */

	movl	$1, %r10d			/* k = 1 */
	cmpq	%r11, %r10
	jge	.Lscalar_entry

.Lk_vector:
	/* ymm0 = c, ymm1 = c+c. */
	vmovupd	(%rax,%r10,8), %ymm0
	vaddpd	%ymm0, %ymm0, %ymm1

	/* result = c + 0.125 * (A[i+1] - 2*c + A[i-1]). */
	vmovupd	(%rbp,%r10,8), %ymm2
	vsubpd	%ymm1, %ymm2, %ymm2
	vmovupd	(%rbx,%r10,8), %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	vmulpd	%ymm15, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	/* Add the j-direction contribution. */
	vmovupd	(%r13,%r10,8), %ymm2
	vsubpd	%ymm1, %ymm2, %ymm2
	vmovupd	(%r12,%r10,8), %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	vmulpd	%ymm15, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	/* Add the k-direction contribution. */
	vmovupd	8(%rax,%r10,8), %ymm2
	vsubpd	%ymm1, %ymm2, %ymm2
	vmovupd	-8(%rax,%r10,8), %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	vmulpd	%ymm15, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	vmovupd	%ymm0, (%r14,%r10,8)

	addq	$4, %r10
	cmpq	%r11, %r10
	jl	.Lk_vector

.Lscalar_entry:
	/*
	 * Convert k to q=k+1.  This permits the loop bound to be tested
	 * directly against n.  In the scalar body, q-1 is the element
	 * being updated, so -8 selects its centre.
	 */
	incq	%r10
	cmpq	%rsi, %r10
	jge	.Lrow_done

.Lk_scalar:
	vmovsd	-8(%rax,%r10,8), %xmm0
	vaddsd	%xmm0, %xmm0, %xmm1		/* c+c */

	/* i-direction contribution. */
	vmovsd	-8(%rbp,%r10,8), %xmm2
	vsubsd	%xmm1, %xmm2, %xmm2
	vmovsd	-8(%rbx,%r10,8), %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vmulsd	%xmm15, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0

	/* j-direction contribution. */
	vmovsd	-8(%r13,%r10,8), %xmm2
	vsubsd	%xmm1, %xmm2, %xmm2
	vmovsd	-8(%r12,%r10,8), %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vmulsd	%xmm15, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0

	/* k-direction contribution: offsets 0 and -16 are k+1 and k-1. */
	vmovsd	(%rax,%r10,8), %xmm2
	vsubsd	%xmm1, %xmm2, %xmm2
	vmovsd	-16(%rax,%r10,8), %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vmulsd	%xmm15, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0

	vmovsd	%xmm0, -8(%r14,%r10,8)

	incq	%r10
	cmpq	%rsi, %r10
	jl	.Lk_scalar

.Lrow_done:
	/* Continue while the incremented index is at most n-2. */
	incq	%r9
	leaq	-1(%rsi), %r10
	cmpq	%r10, %r9
	jl	.Lj_loop

	incq	%r8
	leaq	-1(%rsi), %r10
	cmpq	%r10, %r8
	jl	.Li_loop

	/* Exchange source and destination for the next half-step. */
	xchgq	%rdx, %rcx
	decq	%rdi
	jnz	.Lhalf_step

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	heat3d, .-heat3d

	.section .note.GNU-stack,"",@progbits

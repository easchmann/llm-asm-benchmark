	.section .rodata
	.p2align 3
.LC_eighth:
	.double 0.125

	.text
	.p2align 4
	.globl heat3d
	.type heat3d, @function
heat3d:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/*
	 * System V arguments:
	 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
	 *
	 * r8/r9 are the current source/destination array bases.  Each pass
	 * computes one complete interior update, after which they are swapped.
	 * There are two passes per requested time step.
	 */
	movq	%rdx, %r8
	movq	%rcx, %r9
	leaq	(%rdi,%rdi), %rbp

	/* Plane and row strides, in bytes, and their negatives. */
	movq	%rsi, %rax
	imulq	%rax, %rax
	movq	%rax, %r13
	salq	$3, %r13		/* r13 = n*n*8 */
	movq	%r13, %r12
	negq	%r12			/* r12 = -n*n*8 */

	movq	%rsi, %r14
	salq	$3, %r14		/* r14 = n*8 */
	movq	%r14, %r10
	negq	%r10			/* r10 = -n*8 */

	leaq	-1(%rsi), %r15		/* exclusive i/j bound: n-1 */
	vbroadcastsd	.LC_eighth(%rip), %ymm7

.Ltime_pass:
	/* Byte offset of (i,j,k) = (1,1,1). */
	leaq	8(%r13,%r14), %rax
	movl	$1, %ebx		/* i = 1 */

.Li_loop:
	movq	%rax, %rdx		/* offset of (i,1,1) */
	movl	$1, %r11d		/* j = 1 */

.Lj_loop:
	leaq	(%r8,%rdx), %rdi	/* source center, k = 1 */
	leaq	(%r9,%rdx), %rsi	/* destination center, k = 1 */
	leaq	-1(%r15), %rcx		/* n-2 interior k elements */

	cmpq	$4, %rcx
	jb	.Lk_scalar_entry

	.p2align 4
.Lk_vector:
	/*
	 * Algebraically, the update is
	 *   0.125 * (sum of the six neighbors + 2*center).
	 * This also permits four k values to be processed at once.
	 */
	vmovupd	(%rdi), %ymm0			/* center */

	vmovupd	(%rdi,%r12), %ymm1		/* i-1 */
	vaddpd	(%rdi,%r13), %ymm1, %ymm1	/* i+1 */

	vmovupd	(%rdi,%r10), %ymm2		/* j-1 */
	vaddpd	(%rdi,%r14), %ymm2, %ymm2	/* j+1 */
	vaddpd	%ymm2, %ymm1, %ymm1

	vmovupd	-8(%rdi), %ymm2			/* k-1 */
	vaddpd	8(%rdi), %ymm2, %ymm2		/* k+1 */
	vaddpd	%ymm2, %ymm1, %ymm1

	vaddpd	%ymm0, %ymm0, %ymm0		/* 2*center */
	vaddpd	%ymm0, %ymm1, %ymm1
	vmulpd	%ymm7, %ymm1, %ymm1
	vmovupd	%ymm1, (%rsi)

	addq	$32, %rdi
	addq	$32, %rsi
	subq	$4, %rcx
	cmpq	$4, %rcx
	jae	.Lk_vector

.Lk_scalar_entry:
	testq	%rcx, %rcx
	jz	.Lrow_done

.Lk_scalar_loop:
	vmovsd	(%rdi), %xmm0

	vmovsd	(%rdi,%r12), %xmm1
	vaddsd	(%rdi,%r13), %xmm1, %xmm1

	vmovsd	(%rdi,%r10), %xmm2
	vaddsd	(%rdi,%r14), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1

	vmovsd	-8(%rdi), %xmm2
	vaddsd	8(%rdi), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1

	vaddsd	%xmm0, %xmm0, %xmm0
	vaddsd	%xmm0, %xmm1, %xmm1
	vmulsd	%xmm7, %xmm1, %xmm1
	vmovsd	%xmm1, (%rsi)

	addq	$8, %rdi
	addq	$8, %rsi
	decq	%rcx
	jnz	.Lk_scalar_loop

.Lrow_done:
	addq	%r14, %rdx		/* next j */
	incq	%r11
	cmpq	%r15, %r11
	jl	.Lj_loop

	addq	%r13, %rax		/* next i */
	incq	%rbx
	cmpq	%r15, %rbx
	jl	.Li_loop

	xchgq	%r8, %r9
	decq	%rbp
	jnz	.Ltime_pass

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size heat3d, .-heat3d

	.section .note.GNU-stack,"",@progbits

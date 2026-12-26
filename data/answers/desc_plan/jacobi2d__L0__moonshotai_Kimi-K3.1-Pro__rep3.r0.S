	.section .rodata
	.p2align 3
.LC0:
	/* IEEE-754 binary64 representation of 0.2: 0x3fc999999999999a */
	.long	0x9999999a
	.long	0x3fc99999

	.text
	.globl	jacobi2d
	.type	jacobi2d, @function
jacobi2d:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* Optional guards for inputs outside the stated preconditions. */
	testq	%rdi, %rdi
	jle	.Lreturn
	cmpq	$3, %rsi
	jl	.Lreturn

	movq	%rdi, %rbx		/* time steps remaining */

	movq	%rsi, %r12
	subq	$2, %r12		/* m = n - 2 */

	movq	%rsi, %r13
	shlq	$3, %r13		/* S = 8*n */
	movq	%r13, %r11
	negq	%r11			/* -S */

	movq	%rdx, %r14		/* source = A */
	movq	%rcx, %r15		/* destination = B */

	vbroadcastsd	.LC0(%rip), %ymm5

.Ltime_loop:
	movq	$2, %rbp		/* two passes per time step */

.Lpass_loop:
	/* Start with row 1, column 0, of each matrix. */
	leaq	(%r14, %r13), %r8
	leaq	(%r15, %r13), %r9
	movq	%r12, %r10		/* interior rows remaining */

.Lrow_loop:
	leaq	8(%r8), %rax		/* P = &source[i][1] */
	leaq	8(%r9), %rdx		/* D = &destination[i][1] */
	movq	%r12, %rcx		/* interior columns remaining */

.Lvector_test:
	cmpq	$4, %rcx
	jl	.Lscalar_test

	vmovupd	(%rax), %ymm0		/* center */
	vmovupd	-8(%rax), %ymm1		/* left */
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	8(%rax), %ymm2		/* right */
	vaddpd	%ymm2, %ymm0, %ymm0
	vmovupd	(%rax, %r13), %ymm3	/* row i+1 */
	vaddpd	%ymm3, %ymm0, %ymm0
	vmovupd	(%rax, %r11), %ymm4	/* row i-1 */
	vaddpd	%ymm4, %ymm0, %ymm0
	vmulpd	%ymm5, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdx)

	addq	$32, %rax
	addq	$32, %rdx
	subq	$4, %rcx
	jmp	.Lvector_test

.Lscalar_test:
	testq	%rcx, %rcx
	jle	.Lrow_done

.Lscalar_loop:
	vmovsd	(%rax), %xmm0
	vmovsd	-8(%rax), %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	8(%rax), %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	vmovsd	(%rax, %r13), %xmm3
	vaddsd	%xmm3, %xmm0, %xmm0
	vmovsd	(%rax, %r11), %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0
	vmulsd	%xmm5, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdx)

	addq	$8, %rax
	addq	$8, %rdx
	decq	%rcx
	jne	.Lscalar_loop

.Lrow_done:
	addq	%r13, %r8
	addq	%r13, %r9
	decq	%r10
	jne	.Lrow_loop

	/* Swap source and destination for the next pass. */
	movq	%r14, %rdx
	movq	%r15, %r14
	movq	%rdx, %r15

	decq	%rbp
	jne	.Lpass_loop

	decq	%rbx
	jne	.Ltime_loop

.Lreturn:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	jacobi2d, .-jacobi2d

	.section .note.GNU-stack,"",@progbits

	.section .rodata.cst8,"aM",@progbits,8
	.p2align 3
.LC_eighth:
	.double 0.125

	.text
	.p2align 4
	.globl heat3d
	.type heat3d, @function
heat3d:
	/* rdi = tsteps, rsi = n, rdx = A, rcx = B */
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$8, %rsp
	movq	%rdx, (%rsp)		/* Save A to distinguish the two passes. */

	movq	%rdx, %r8		/* r8  = source array */
	movq	%rcx, %r9		/* r9  = destination array */

	leaq	-2(%rsi), %rbp		/* rbp = n - 2, interior extent */

	leaq	0(,%rsi,8), %r12	/* r12 = row stride in bytes: 8*n */
	movq	%r12, %r13
	negq	%r13			/* r13 = -row stride */

	movq	%rsi, %r14
	imulq	%rsi, %r14
	shlq	$3, %r14		/* r14 = plane stride: 8*n*n */
	movq	%r14, %r15
	negq	%r15			/* r15 = -plane stride */

	vbroadcastsd	.LC_eighth(%rip), %ymm4

.Lpass:
	/* Start at (i,j,k) = (1,1,1): byte offset 8*(n*n+n+1). */
	leaq	8(%r14,%r12), %rdx
	leaq	(%r8,%rdx), %rax	/* rax = source pointer */
	leaq	(%r9,%rdx), %rbx	/* rbx = destination pointer */
	movq	%rbp, %r11		/* i count */

.Li_loop:
	movq	%rbp, %rcx		/* j count */

.Lj_loop:
	movq	%rbp, %r10		/* Number of k elements left in this row */

.Lvector_loop:
	cmpq	$4, %r10
	jb	.Lscalar_tail

	/* Process four consecutive k positions. */
	vmovupd	(%rax), %ymm0		/* Center values */
	vaddpd	%ymm0, %ymm0, %ymm2	/* 2*center */

	vmovupd	-8(%rax), %ymm1
	vsubpd	%ymm2, %ymm1, %ymm1
	vmovupd	8(%rax), %ymm3
	vaddpd	%ymm3, %ymm1, %ymm1	/* Second difference along k */

	vmovupd	(%rax,%r13), %ymm3
	vsubpd	%ymm2, %ymm3, %ymm3
	vmovupd	(%rax,%r12), %ymm5
	vaddpd	%ymm5, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm1, %ymm1	/* Add second difference along j */

	vmovupd	(%rax,%r15), %ymm3
	vsubpd	%ymm2, %ymm3, %ymm3
	vmovupd	(%rax,%r14), %ymm5
	vaddpd	%ymm5, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm1, %ymm1	/* Add second difference along i */

	vmulpd	%ymm4, %ymm1, %ymm1
	vaddpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%rbx)

	addq	$32, %rax
	addq	$32, %rbx
	subq	$4, %r10
	jmp	.Lvector_loop

.Lscalar_tail:
	testq	%r10, %r10
	je	.Lrow_done

	vmovsd	(%rax), %xmm0
	vaddsd	%xmm0, %xmm0, %xmm2	/* 2*center */

	vmovsd	-8(%rax), %xmm1
	vsubsd	%xmm2, %xmm1, %xmm1
	vmovsd	8(%rax), %xmm3
	vaddsd	%xmm3, %xmm1, %xmm1

	vmovsd	(%rax,%r13), %xmm3
	vsubsd	%xmm2, %xmm3, %xmm3
	vmovsd	(%rax,%r12), %xmm5
	vaddsd	%xmm5, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm1, %xmm1

	vmovsd	(%rax,%r15), %xmm3
	vsubsd	%xmm2, %xmm3, %xmm3
	vmovsd	(%rax,%r14), %xmm5
	vaddsd	%xmm5, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm1, %xmm1

	vmulsd	%xmm4, %xmm1, %xmm1
	vaddsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rbx)

	addq	$8, %rax
	addq	$8, %rbx
	decq	%r10
	jmp	.Lscalar_tail

.Lrow_done:
	/* Skip the two k boundary elements to reach the next row. */
	addq	$16, %rax
	addq	$16, %rbx
	decq	%rcx
	jne	.Lj_loop

	/* Skip the remaining boundary row and the next plane's first one. */
	leaq	(%rax,%r12,2), %rax
	leaq	(%rbx,%r12,2), %rbx
	decq	%r11
	jne	.Li_loop

	/* Alternate A->B and B->A. */
	xchgq	%r8, %r9
	cmpq	(%rsp), %r9
	je	.Lpass			/* Just finished A->B; now do B->A. */

	decq	%rdi			/* A complete timestep used two passes. */
	jne	.Lpass

	vzeroupper
	addq	$8, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size heat3d, .-heat3d

	.section .note.GNU-stack,"",@progbits

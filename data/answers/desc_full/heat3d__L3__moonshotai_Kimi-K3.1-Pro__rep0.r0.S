	.section .rodata
	.p2align 3
.LC_eighth:
	.double 0.125
.LC_quarter:
	.double 0.25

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
	subq	$16, %rsp

	/* Save the time-step count and initialize the ping-pong buffers. */
	movq	%rdi, (%rsp)
	movq	%rdx, %r12		/* source, initially A */
	movq	%rcx, %r13		/* destination, initially B */

	/* r14 = n-2, r15 = row bytes, rbx = plane bytes. */
	leaq	-2(%rsi), %r14
	movq	%rsi, %r15
	shlq	$3, %r15
	movq	%rsi, %rax
	imulq	%rsi, %rax
	shlq	$3, %rax
	movq	%rax, %rbx

	/* Negative strides for the j-1 and i-1 neighbours. */
	movq	%r15, %r10
	negq	%r10
	movq	%rbx, %r11
	negq	%r11

	/*
	 * The stencil is algebraically
	 *   0.25 * center + 0.125 * (sum of the six neighbours).
	 */
	vbroadcastsd	.LC_eighth(%rip), %ymm14
	vbroadcastsd	.LC_quarter(%rip), %ymm15

.Ltime_loop:
	movl	$2, %ebp		/* A -> B, then B -> A */

.Lpass_loop:
	/* Start at (i,j,k) = (1,1,1) in both arrays. */
	leaq	8(%r12,%r15), %r8
	addq	%rbx, %r8
	leaq	8(%r13,%r15), %r9
	addq	%rbx, %r9

	movq	%r14, %rdi		/* interior i count */
.Li_loop:
	movq	%r14, %rsi		/* interior j count */

.Lj_loop:
	movq	%r8, %rax		/* source cursor */
	movq	%r9, %rdx		/* destination cursor */
	movq	%r14, %rcx		/* interior k elements remaining */

	cmpq	$4, %rcx
	jb	.Lscalar_test

	.p2align 4
.Lvector_loop:
	vmovupd	(%rax), %ymm0			/* center */
	vmovupd	-8(%rax), %ymm1			/* k-1 */
	vaddpd	8(%rax), %ymm1, %ymm1		/* k+1 */
	vaddpd	(%rax,%r10), %ymm1, %ymm1	/* j-1 */
	vaddpd	(%rax,%r15), %ymm1, %ymm1	/* j+1 */
	vaddpd	(%rax,%r11), %ymm1, %ymm1	/* i-1 */
	vaddpd	(%rax,%rbx), %ymm1, %ymm1	/* i+1 */

	vmulpd	%ymm14, %ymm1, %ymm1
	vmulpd	%ymm15, %ymm0, %ymm0
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdx)

	addq	$32, %rax
	addq	$32, %rdx
	subq	$4, %rcx
	cmpq	$4, %rcx
	jae	.Lvector_loop

.Lscalar_test:
	testq	%rcx, %rcx
	jz	.Lrow_done

.Lscalar_loop:
	vmovsd	(%rax), %xmm0
	vmovsd	-8(%rax), %xmm1
	vaddsd	8(%rax), %xmm1, %xmm1
	vaddsd	(%rax,%r10), %xmm1, %xmm1
	vaddsd	(%rax,%r15), %xmm1, %xmm1
	vaddsd	(%rax,%r11), %xmm1, %xmm1
	vaddsd	(%rax,%rbx), %xmm1, %xmm1

	vmulsd	%xmm14, %xmm1, %xmm1
	vmulsd	%xmm15, %xmm0, %xmm0
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdx)

	addq	$8, %rax
	addq	$8, %rdx
	decq	%rcx
	jnz	.Lscalar_loop

.Lrow_done:
	addq	%r15, %r8
	addq	%r15, %r9
	decq	%rsi
	jnz	.Lj_loop

	/*
	 * The j loop advanced by (n-2) rows.  Undo that advancement and
	 * move to the next i plane, returning to j=1, k=1.
	 */
	movq	%r14, %rax
	imulq	%r15, %rax
	subq	%rax, %r8
	subq	%rax, %r9
	addq	%rbx, %r8
	addq	%rbx, %r9

	decq	%rdi
	jnz	.Li_loop

	/* Exchange source and destination for the second half-step. */
	movq	%r12, %rax
	movq	%r13, %r12
	movq	%rax, %r13

	decq	%rbp
	jnz	.Lpass_loop

	decq	(%rsp)
	jnz	.Ltime_loop

	vzeroupper
	addq	$16, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size heat3d, .-heat3d

	.section .note.GNU-stack,"",@progbits

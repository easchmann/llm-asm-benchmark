/*
 * heat3d(tsteps, n, A, B)
 *
 * System V AMD64: rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Two passes per time step (A->B, then B->A); only interior elements
 * 1 <= i,j,k <= n-2 are written, the boundary is read only.
 * Vectorized along the contiguous k dimension (4 doubles, AVX), with a
 * scalar tail.  Arithmetic is performed in the same order as the C source.
 */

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

	/* constants: ymm15 = 4 x 0.125, ymm14 = 4 x 2.0 */
	vmovupd	c0125(%rip), %ymm15
	vmovupd	c2_0(%rip), %ymm14

	leaq	-2(%rsi), %rbx		/* rbx = interior = n-2            */
	movq	%rsi, %r12
	salq	$3, %r12		/* r12 = J = 8*n                   */
	movq	%r12, %r13
	negq	%r13			/* r13 = -J                        */
	imulq	%rsi, %rsi		/* rsi = n*n                       */
	salq	$3, %rsi		/* rsi = 8*n*n                     */
	movq	%rsi, %r14		/* r14 = I = 8*n*n                 */
	movq	%rsi, %r15
	negq	%r15			/* r15 = -I                        */

	movq	%rdx, %r8		/* r8 = source base (A first)      */
	movq	%rcx, %rbp
	subq	%rdx, %rbp		/* rbp = delta = B - A             */

	testq	%rdi, %rdi		/* tsteps <= 0 ?                   */
	jle	.Ldone
	testq	%rbx, %rbx		/* n <= 2 ?                        */
	jle	.Ldone

.Ltime:
	movq	$2, %rsi		/* 2 passes per time step          */
.Lpass:
	movq	%rbx, %r9		/* i loop counter = interior       */
	movq	%r8, %rdx		/* pSlice = element (1,1,1)        */
	addq	%r14, %rdx		/* + I                             */
	addq	%r12, %rdx		/* + J                             */
	addq	$8, %rdx		/* + 8                             */
.Li:
	movq	%rdx, %rcx		/* pRow = element (i,j,1)          */
	movq	%rbx, %r10		/* j loop counter                  */
.Lj:
	movq	%rcx, %rax		/* p = element (i,j,k)             */
	movq	%rbx, %r11		/* k counter                       */
	cmpq	$4, %r11
	jb	.Ltail

.Lvec:
	vmovupd	(%rax), %ymm0		/* c                               */
	vmulpd	%ymm14, %ymm0, %ymm1	/* twoc = 2.0 * c                  */

	vmovupd	(%rax,%r14), %ymm2	/* A[i+1]                          */
	vsubpd	%ymm1, %ymm2, %ymm2	/* A[i+1] - 2c                     */
	vaddpd	(%rax,%r15), %ymm2, %ymm2	/* + A[i-1]                */
	vmulpd	%ymm15, %ymm2, %ymm2	/* ti = 0.125 * (...)              */

	vmovupd	(%rax,%r12), %ymm3	/* A[j+1]                          */
	vsubpd	%ymm1, %ymm3, %ymm3	/* A[j+1] - 2c                     */
	vaddpd	(%rax,%r13), %ymm3, %ymm3	/* + A[j-1]                */
	vmulpd	%ymm15, %ymm3, %ymm3	/* tj = 0.125 * (...)              */

	vaddpd	%ymm2, %ymm3, %ymm2	/* ti + tj                         */

	vmovupd	8(%rax), %ymm3		/* A[k+1]                          */
	vsubpd	%ymm1, %ymm3, %ymm3	/* A[k+1] - 2c                     */
	vaddpd	-8(%rax), %ymm3, %ymm3	/* + A[k-1]                        */
	vmulpd	%ymm15, %ymm3, %ymm3	/* tk = 0.125 * (...)              */

	vaddpd	%ymm3, %ymm2, %ymm2	/* (ti + tj) + tk                  */
	vaddpd	%ymm0, %ymm2, %ymm2	/* + c                             */

	vmovupd	%ymm2, (%rax,%rbp)	/* dest = p + delta                */
	addq	$32, %rax
	subq	$4, %r11
	cmpq	$4, %r11
	jae	.Lvec

.Ltail:
	testq	%r11, %r11
	jz	.Lrowdone
.Lsc:
	vmovsd	(%rax), %xmm0		/* c                               */
	vmulsd	%xmm14, %xmm0, %xmm1	/* twoc = 2.0 * c                  */

	vmovsd	(%rax,%r14), %xmm2	/* A[i+1]                          */
	vsubsd	%xmm1, %xmm2, %xmm2
	vaddsd	(%rax,%r15), %xmm2, %xmm2
	vmulsd	%xmm15, %xmm2, %xmm2	/* ti                              */

	vmovsd	(%rax,%r12), %xmm3	/* A[j+1]                          */
	vsubsd	%xmm1, %xmm3, %xmm3
	vaddsd	(%rax,%r13), %xmm3, %xmm3
	vmulsd	%xmm15, %xmm3, %xmm3	/* tj                              */

	vaddsd	%xmm2, %xmm3, %xmm3	/* ti + tj                         */

	vmovsd	8(%rax), %xmm2		/* A[k+1]                          */
	vsubsd	%xmm1, %xmm2, %xmm2
	vaddsd	-8(%rax), %xmm2, %xmm2
	vmulsd	%xmm15, %xmm2, %xmm2	/* tk                              */

	vaddsd	%xmm2, %xmm3, %xmm3	/* (ti + tj) + tk                  */
	vaddsd	%xmm0, %xmm3, %xmm3	/* + c                             */

	vmovsd	%xmm3, (%rax,%rbp)	/* dest = p + delta                */
	addq	$8, %rax
	subq	$1, %r11
	jnz	.Lsc

.Lrowdone:
	addq	%r12, %rcx		/* pRow += J                       */
	subq	$1, %r10
	jnz	.Lj
	addq	%r14, %rdx		/* pSlice += I                     */
	subq	$1, %r9
	jnz	.Li

	addq	%rbp, %r8		/* source base becomes other array  */
	negq	%rbp			/* delta points the other way       */
	subq	$1, %rsi
	jnz	.Lpass
	subq	$1, %rdi
	jnz	.Ltime

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size heat3d, .-heat3d

	.section .rodata
	.align 32
c0125:
	.double 0.125, 0.125, 0.125, 0.125
	.align 32
c2_0:
	.double 2.0, 2.0, 2.0, 2.0

	.section .note.GNU-stack,"",@progbits

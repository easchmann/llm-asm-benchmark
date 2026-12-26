	.section	.rodata
	.p2align	5
.LC_eighth:
	.double	0.125, 0.125, 0.125, 0.125

	.text
	.p2align	4
	.globl	heat3d
	.type	heat3d, @function
heat3d:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/*
	 * rbx = source array, rbp = destination array.
	 * Each pass is followed by a swap, so 2*tsteps passes perform
	 * all of the A->B and B->A updates.
	 */
	movq	%rdx, %rbx
	movq	%rcx, %rbp
	leaq	(%rdi,%rdi), %r15

	movq	%rsi, %r12		/* n */

	movq	%rsi, %rax
	imulq	%rsi, %rax
	shlq	$3, %rax
	movq	%rax, %r13		/* i stride: 8*n*n */

	movq	%rsi, %r14
	shlq	$3, %r14		/* j stride: 8*n */

	/*
	 * After the j loop, the row pointers have advanced (n-2) rows.
	 * This adjustment moves them to j=1 in the next i plane.
	 */
	leaq	-2(%r12), %rax
	imulq	%r14, %rax
	movq	%r13, %r11
	subq	%rax, %r11

.Lupdate_pass:
	/* Start at element (1,1,1) in each array. */
	movq	%rbx, %r9
	addq	%r13, %r9
	addq	%r14, %r9
	addq	$8, %r9

	movq	%rbp, %r10
	addq	%r13, %r10
	addq	%r14, %r10
	addq	$8, %r10

	leaq	-2(%r12), %rsi		/* i count = n-2 */

.Li_loop:
	leaq	-2(%r12), %rdi		/* j count = n-2 */

.Lj_loop:
	movq	%r9, %rax		/* source cursor */
	movq	%r10, %rdx		/* destination cursor */
	leaq	-2(%r12), %rcx		/* k elements remaining */

	cmpq	$4, %rcx
	jb	.Ltail_check

	.p2align	4
.Lvector_loop:
	/* ymm0 = center, ymm3 = 2*center. */
	vmovupd	(%rax), %ymm0
	vaddpd	%ymm0, %ymm0, %ymm3

	/* x-direction contribution. */
	vmovupd	(%rax,%r13), %ymm1
	vsubpd	%ymm3, %ymm1, %ymm1
	movq	%rax, %r8
	subq	%r13, %r8
	vaddpd	(%r8), %ymm1, %ymm1
	vmulpd	.LC_eighth(%rip), %ymm1, %ymm1

	/* y-direction contribution, accumulated with x. */
	vmovupd	(%rax,%r14), %ymm2
	vsubpd	%ymm3, %ymm2, %ymm2
	movq	%rax, %r8
	subq	%r14, %r8
	vaddpd	(%r8), %ymm2, %ymm2
	vmulpd	.LC_eighth(%rip), %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1

	/* z-direction contribution, followed by the center value. */
	vmovupd	8(%rax), %ymm2
	vsubpd	%ymm3, %ymm2, %ymm2
	vaddpd	-8(%rax), %ymm2, %ymm2
	vmulpd	.LC_eighth(%rip), %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm0, %ymm1, %ymm1

	vmovupd	%ymm1, (%rdx)

	addq	$32, %rax
	addq	$32, %rdx
	subq	$4, %rcx
	cmpq	$4, %rcx
	jae	.Lvector_loop

.Ltail_check:
	testq	%rcx, %rcx
	je	.Lrow_done

	.p2align	4
.Lscalar_loop:
	vmovsd	(%rax), %xmm0
	vaddsd	%xmm0, %xmm0, %xmm3

	vmovsd	(%rax,%r13), %xmm1
	vsubsd	%xmm3, %xmm1, %xmm1
	movq	%rax, %r8
	subq	%r13, %r8
	vaddsd	(%r8), %xmm1, %xmm1
	vmulsd	.LC_eighth(%rip), %xmm1, %xmm1

	vmovsd	(%rax,%r14), %xmm2
	vsubsd	%xmm3, %xmm2, %xmm2
	movq	%rax, %r8
	subq	%r14, %r8
	vaddsd	(%r8), %xmm2, %xmm2
	vmulsd	.LC_eighth(%rip), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1

	vmovsd	8(%rax), %xmm2
	vsubsd	%xmm3, %xmm2, %xmm2
	vaddsd	-8(%rax), %xmm2, %xmm2
	vmulsd	.LC_eighth(%rip), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	vaddsd	%xmm0, %xmm1, %xmm1

	vmovsd	%xmm1, (%rdx)

	addq	$8, %rax
	addq	$8, %rdx
	decq	%rcx
	jne	.Lscalar_loop

.Lrow_done:
	addq	%r14, %r9
	addq	%r14, %r10
	decq	%rdi
	jne	.Lj_loop

	addq	%r11, %r9
	addq	%r11, %r10
	decq	%rsi
	jne	.Li_loop

	xchgq	%rbx, %rbp
	decq	%r15
	jne	.Lupdate_pass

	vzeroupper

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	heat3d, .-heat3d

	.section	.note.GNU-stack,"",@progbits

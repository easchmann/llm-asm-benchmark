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
	subq	$8, %rsp

	/* r12 = remaining time steps, r13 = n - 2. */
	movq	%rdi, %r12
	leaq	-2(%rsi), %r13

	/* rbx = plane stride in bytes, rbp = row stride in bytes. */
	movq	%rsi, %rax
	imulq	%rsi, %rax
	shlq	$3, %rax
	movq	%rax, %rbx
	movq	%rsi, %rbp
	shlq	$3, %rbp

	/* Current source and destination arrays. */
	movq	%rdx, %r14
	movq	%rcx, %r15

	/* Negative strides used for the i-1 and j-1 neighbors. */
	movq	%rbx, %rsi
	negq	%rsi
	movq	%rbp, %rdi
	negq	%rdi

	vbroadcastsd	.LC_eighth(%rip), %ymm14
	vbroadcastsd	.LC_two(%rip), %ymm15

.Ltime_loop:
	movq	$2, (%rsp)		/* Two stencil passes per time step. */

.Lpass_loop:
	/* Start both pointers at element (1,1,1). */
	movq	%r14, %r8
	addq	%rbx, %r8
	addq	%rbp, %r8
	addq	$8, %r8

	movq	%r15, %r9
	addq	%rbx, %r9
	addq	%rbp, %r9
	addq	$8, %r9

	movq	%r13, %r10		/* i count */

.Li_loop:
	movq	%r13, %r11		/* j count */

.Lj_loop:
	movq	%r8, %rcx		/* Current source element */
	movq	%r9, %rdx		/* Current destination element */
	movq	%r13, %rax		/* Remaining k elements in this row */

.Lk_vector_test:
	cmpq	$4, %rax
	jb	.Lk_scalar_test

	/*
	 * Compute four adjacent k elements.  Each lane uses the same
	 * operation ordering as the scalar expression.
	 */
	vmovupd	(%rcx), %ymm0		/* center */
	vmulpd	%ymm15, %ymm0, %ymm1	/* 2.0 * center */

	vmovupd	(%rcx,%rbx), %ymm2	/* i+1 */
	vsubpd	%ymm1, %ymm2, %ymm2
	vmovupd	(%rcx,%rsi), %ymm3	/* i-1 */
	vaddpd	%ymm3, %ymm2, %ymm2
	vmulpd	%ymm14, %ymm2, %ymm2

	vmovupd	(%rcx,%rbp), %ymm3	/* j+1 */
	vsubpd	%ymm1, %ymm3, %ymm3
	vmovupd	(%rcx,%rdi), %ymm4	/* j-1 */
	vaddpd	%ymm4, %ymm3, %ymm3
	vmulpd	%ymm14, %ymm3, %ymm3

	vmovupd	8(%rcx), %ymm4		/* k+1 */
	vsubpd	%ymm1, %ymm4, %ymm4
	vmovupd	-8(%rcx), %ymm5		/* k-1 */
	vaddpd	%ymm5, %ymm4, %ymm4
	vmulpd	%ymm14, %ymm4, %ymm4

	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm4, %ymm2, %ymm2
	vaddpd	%ymm0, %ymm2, %ymm2
	vmovupd	%ymm2, (%rdx)

	addq	$32, %rcx
	addq	$32, %rdx
	subq	$4, %rax
	jmp	.Lk_vector_test

.Lk_scalar_test:
	testq	%rax, %rax
	je	.Lrow_done

.Lk_scalar_loop:
	vmovsd	(%rcx), %xmm0		/* center */
	vmulsd	%xmm15, %xmm0, %xmm1	/* 2.0 * center */

	vmovsd	(%rcx,%rbx), %xmm2	/* i+1 */
	vsubsd	%xmm1, %xmm2, %xmm2
	vmovsd	(%rcx,%rsi), %xmm3	/* i-1 */
	vaddsd	%xmm3, %xmm2, %xmm2
	vmulsd	%xmm14, %xmm2, %xmm2

	vmovsd	(%rcx,%rbp), %xmm3	/* j+1 */
	vsubsd	%xmm1, %xmm3, %xmm3
	vmovsd	(%rcx,%rdi), %xmm4	/* j-1 */
	vaddsd	%xmm4, %xmm3, %xmm3
	vmulsd	%xmm14, %xmm3, %xmm3

	vmovsd	8(%rcx), %xmm4		/* k+1 */
	vsubsd	%xmm1, %xmm4, %xmm4
	vmovsd	-8(%rcx), %xmm5		/* k-1 */
	vaddsd	%xmm5, %xmm4, %xmm4
	vmulsd	%xmm14, %xmm4, %xmm4

	vaddsd	%xmm3, %xmm2, %xmm2
	vaddsd	%xmm4, %xmm2, %xmm2
	vaddsd	%xmm0, %xmm2, %xmm2
	vmovsd	%xmm2, (%rdx)

	addq	$8, %rcx
	addq	$8, %rdx
	decq	%rax
	jne	.Lk_scalar_loop

.Lrow_done:
	/* Advance both row-start pointers to the next j. */
	addq	%rbp, %r8
	addq	%rbp, %r9
	decq	%r11
	jne	.Lj_loop

	/*
	 * After the final j row, advance to (i+1,1,1):
	 * delta = plane_stride - (n-2)*row_stride.
	 */
	movq	%r13, %rax
	imulq	%rbp, %rax
	addq	%rbx, %r8
	subq	%rax, %r8
	addq	%rbx, %r9
	subq	%rax, %r9

	decq	%r10
	jne	.Li_loop

	/* Exchange source and destination for the next pass. */
	movq	%r14, %rax
	movq	%r15, %r14
	movq	%rax, %r15

	subq	$1, (%rsp)
	jne	.Lpass_loop

	decq	%r12
	jne	.Ltime_loop

	vzeroupper
	addq	$8, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	heat3d, .-heat3d

	.section	.rodata
	.p2align	3
.LC_two:
	.double	2.0
.LC_eighth:
	.double	0.125

	.section	.note.GNU-stack,"",@progbits

	.text
	.p2align  5
	.globl     jacobi1d
	.type      jacobi1d, @function
jacobi1d:
	.cfi_startproc

	/* rdi = tsteps, rsi = n, rdx = A, rcx = B */
	testq	%rdi, %rdi
	jle	.Lreturn

	movq	%rdx, %r9		/* A base address */
	movq	%rcx, %r10		/* B base address */
	movq	%rdi, %r11		/* remaining time steps */

	vbroadcastsd	.LC_one_third(%rip), %ymm3

	.p2align 4
.Ltime_loop:
	/*------------------------------------------------------------------
	 * First pass: B[i] = (A[i-1] + A[i] + A[i+1]) / 3
	 * Interior element count is n - 2.
	 *------------------------------------------------------------------
	 */
	movq	%rsi, %rax
	subq	$2, %rax
	movq	%rax, %r8
	shrq	$2, %r8			/* number of four-element vectors */
	andq	$3, %rax		/* scalar remainder */

	leaq	8(%r9), %rcx		/* source: &A[1] */
	leaq	8(%r10), %rdx		/* destination: &B[1] */

	testq	%r8, %r8
	je	.Lb_scalar_setup

	.p2align 4
.Lb_vector_loop:
	vmovupd	-8(%rcx), %ymm0
	vaddpd	(%rcx), %ymm0, %ymm0
	vaddpd	8(%rcx), %ymm0, %ymm0
	vdivpd	%ymm3, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdx)

	addq	$32, %rcx
	addq	$32, %rdx
	decq	%r8
	jne	.Lb_vector_loop

	.p2align 4
.Lb_scalar_setup:
	testq	%rax, %rax
	je	.La_set_up

	.p2align 4
.Lb_scalar_loop:
	vmovsd	-8(%rcx), %xmm0
	vaddsd	(%rcx), %xmm0, %xmm0
	vaddsd	8(%rcx), %xmm0, %xmm0
	vdivsd	%xmm3, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdx)

	addq	$8, %rcx
	addq	$8, %rdx
	decq	%rax
	jne	.Lb_scalar_loop

	/*------------------------------------------------------------------
	 * Second pass: A[i] = (B[i-1] + B[i] + B[i+1]) / 3
	 *------------------------------------------------------------------
	 */
	.p2align 4
.La_set_up:
	movq	%rsi, %rax
	subq	$2, %rax
	movq	%rax, %r8
	shrq	$2, %r8
	andq	$3, %rax

	leaq	8(%r10), %rcx		/* source: &B[1] */
	leaq	8(%r9), %rdx		/* destination: &A[1] */

	testq	%r8, %r8
	je	.La_scalar_setup

	.p2align 4
.La_vector_loop:
	vmovupd	-8(%rcx), %ymm0
	vaddpd	(%rcx), %ymm0, %ymm0
	vaddpd	8(%rcx), %ymm0, %ymm0
	vdivpd	%ymm3, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdx)

	addq	$32, %rcx
	addq	$32, %rdx
	decq	%r8
	jne	.La_vector_loop

	.p2align 4
.La_scalar_setup:
	testq	%rax, %rax
	je	.Lnext_time_step

	.p2align 4
.La_scalar_loop:
	vmovsd	-8(%rcx), %xmm0
	vaddsd	(%rcx), %xmm0, %xmm0
	vaddsd	8(%rcx), %xmm0, %xmm0
	vdivsd	%xmm3, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdx)

	addq	$8, %rcx
	addq	$8, %rdx
	decq	%rax
	jne	.La_scalar_loop

.Lnext_time_step:
	decq	%r11
	jne	.Ltime_loop

	vzeroupper
.Lreturn:
	ret
	.cfi_endproc

	.size	jacobi1d, .-jacobi1d

	.section .rodata
	.p2align 3
.LC_one_third:
	.double	0.33333333333333333333333333333333333333333333333333

	.section .note.GNU-stack,"",@progbits

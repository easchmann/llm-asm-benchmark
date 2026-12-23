	.text
	.globl	jacobi1d
	.type	jacobi1d, @function
	.p2align	4
jacobi1d:
	# r8 = n - 2, the number of interior elements.
	movq	%rsi, %r8
	subq	$2, %r8

	# ymm0 = {3.0, 3.0, 3.0, 3.0}; xmm0's low lane is also 3.0.
	vbroadcastsd	.LC3(%rip), %ymm0

.Ltime_loop:
	# First sweep: B[1..n-2] from A.
	movq	%r8, %r11
	leaq	8(%rdx), %r9
	leaq	8(%rcx), %r10

	cmpq	$4, %r11
	jl	.Lb_tail_check

	.p2align	4
.Lb_vector_loop:
	vmovupd	-8(%r9), %ymm1
	vmovupd	(%r9), %ymm2
	vmovupd	8(%r9), %ymm3
	vaddpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm3, %ymm1, %ymm1
	vdivpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%r10)

	addq	$32, %r9
	addq	$32, %r10
	subq	$4, %r11
	cmpq	$4, %r11
	jge	.Lb_vector_loop

.Lb_tail_check:
	testq	%r11, %r11
	jz	.La_setup

.Lb_scalar_loop:
	vmovsd	-8(%r9), %xmm1
	vmovsd	(%r9), %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	vmovsd	8(%r9), %xmm3
	vaddsd	%xmm3, %xmm1, %xmm1
	vdivsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%r10)

	addq	$8, %r9
	addq	$8, %r10
	decq	%r11
	jne	.Lb_scalar_loop

.La_setup:
	# Second sweep: A[1..n-2] from the newly computed B.
	movq	%r8, %r11
	leaq	8(%rcx), %r9
	leaq	8(%rdx), %r10

	cmpq	$4, %r11
	jl	.La_tail_check

	.p2align	4
.La_vector_loop:
	vmovupd	-8(%r9), %ymm1
	vmovupd	(%r9), %ymm2
	vmovupd	8(%r9), %ymm3
	vaddpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm3, %ymm1, %ymm1
	vdivpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%r10)

	addq	$32, %r9
	addq	$32, %r10
	subq	$4, %r11
	cmpq	$4, %r11
	jge	.La_vector_loop

.La_tail_check:
	testq	%r11, %r11
	jz	.Lsweep_done

.La_scalar_loop:
	vmovsd	-8(%r9), %xmm1
	vmovsd	(%r9), %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	vmovsd	8(%r9), %xmm3
	vaddsd	%xmm3, %xmm1, %xmm1
	vdivsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%r10)

	addq	$8, %r9
	addq	$8, %r10
	decq	%r11
	jne	.La_scalar_loop

.Lsweep_done:
	decq	%rdi
	jne	.Ltime_loop

	vzeroupper
	ret
	.size	jacobi1d, .-jacobi1d

	.section	.rodata
	.align	8
.LC3:
	.double	3.0

	.section	.note.GNU-stack,"",@progbits

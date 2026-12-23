	.section .rodata
	.p2align 3
.LC3:
	.double 3.0

	.text
	.globl jacobi1d
	.type jacobi1d, @function
jacobi1d:
	# Defensive argument checks.
	testq	%rdi, %rdi
	jle	.Ldone
	cmpq	$3, %rsi
	jl	.Ldone

	# r8  = n - 2             (interior element count)
	# r9  = (n - 2) / 4       (number of vector blocks)
	# r10 = 1 + 4*r9          (first scalar-tail index)
	# rsi = n - 1             (exclusive interior bound)
	leaq	-2(%rsi), %r8
	movq	%r8, %r9
	shrq	$2, %r9
	leaq	1(,%r9,4), %r10
	decq	%rsi

	vbroadcastsd	.LC3(%rip), %ymm3

.Ltime_loop:
	# First pass: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0.
	movq	$1, %r11

.Lpass_b_vector:
	cmpq	%r10, %r11
	jge	.Lpass_b_scalar

	vmovupd	-8(%rdx,%r11,8), %ymm0
	vmovupd	(%rdx,%r11,8), %ymm1
	vmovupd	8(%rdx,%r11,8), %ymm2
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm2, %ymm0, %ymm0
	vdivpd	%ymm3, %ymm0, %ymm0
	vmovupd	%ymm0, (%rcx,%r11,8)

	addq	$4, %r11
	jmp	.Lpass_b_vector

.Lpass_b_scalar:
	cmpq	%rsi, %r11
	jge	.Lpass_a_begin

	vmovsd	-8(%rdx,%r11,8), %xmm0
	vmovsd	(%rdx,%r11,8), %xmm1
	vmovsd	8(%rdx,%r11,8), %xmm2
	vaddsd	%xmm1, %xmm0, %xmm0
	vaddsd	%xmm2, %xmm0, %xmm0
	vdivsd	%xmm3, %xmm0, %xmm0
	vmovsd	%xmm0, (%rcx,%r11,8)

	incq	%r11
	jmp	.Lpass_b_scalar

	# Second pass: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0.
.Lpass_a_begin:
	movq	$1, %r11

.Lpass_a_vector:
	cmpq	%r10, %r11
	jge	.Lpass_a_scalar

	vmovupd	-8(%rcx,%r11,8), %ymm0
	vmovupd	(%rcx,%r11,8), %ymm1
	vmovupd	8(%rcx,%r11,8), %ymm2
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm2, %ymm0, %ymm0
	vdivpd	%ymm3, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdx,%r11,8)

	addq	$4, %r11
	jmp	.Lpass_a_vector

.Lpass_a_scalar:
	cmpq	%rsi, %r11
	jge	.Lstep_done

	vmovsd	-8(%rcx,%r11,8), %xmm0
	vmovsd	(%rcx,%r11,8), %xmm1
	vmovsd	8(%rcx,%r11,8), %xmm2
	vaddsd	%xmm1, %xmm0, %xmm0
	vaddsd	%xmm2, %xmm0, %xmm0
	vdivsd	%xmm3, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdx,%r11,8)

	incq	%r11
	jmp	.Lpass_a_scalar

.Lstep_done:
	decq	%rdi
	jne	.Ltime_loop

.Ldone:
	vzeroupper
	ret
	.size	jacobi1d, .-jacobi1d

	.section .note.GNU-stack,"",@progbits

	.section .rodata
	.p2align 3
.LC_three:
	.double 3.0

	.text
	.globl jacobi1d
	.type jacobi1d, @function
	.p2align 4
jacobi1d:
	# Defensive entry checks; the stated contract already excludes these cases.
	testq	%rdi, %rdi
	jle	.Learly_return
	cmpq	$3, %rsi
	jl	.Learly_return

	# R10 = n - 1, the exclusive upper bound for interior indices.
	movq	%rsi, %r10
	decq	%r10

	# R9 = 1 + 4 * floor((n - 2) / 4), the first scalar-tail index.
	movq	%rsi, %r9
	subq	$2, %r9
	shrq	$2, %r9
	leaq	1(, %r9, 4), %r9

	vbroadcastsd	.LC_three(%rip), %ymm15

.Ltime_loop:
	# First sweep: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.
	movq	$1, %r8
	cmpq	%r9, %r8
	jge	.Lb_tail

.Lb_vector_loop:
	vmovupd	-8(%rdx,%r8,8), %ymm0
	vmovupd	(%rdx,%r8,8), %ymm1
	vmovupd	8(%rdx,%r8,8), %ymm2
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm2, %ymm0, %ymm0
	vdivpd	%ymm15, %ymm0, %ymm0
	vmovupd	%ymm0, (%rcx,%r8,8)

	addq	$4, %r8
	cmpq	%r9, %r8
	jl	.Lb_vector_loop

.Lb_tail:
	cmpq	%r10, %r8
	jge	.La_begin

.Lb_scalar_loop:
	vmovsd	-8(%rdx,%r8,8), %xmm0
	vmovsd	(%rdx,%r8,8), %xmm1
	vmovsd	8(%rdx,%r8,8), %xmm2
	vaddsd	%xmm1, %xmm0, %xmm0
	vaddsd	%xmm2, %xmm0, %xmm0
	vdivsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, (%rcx,%r8,8)

	incq	%r8
	cmpq	%r10, %r8
	jl	.Lb_scalar_loop

.La_begin:
	# Second sweep: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.
	movq	$1, %r8
	cmpq	%r9, %r8
	jge	.La_tail

.La_vector_loop:
	vmovupd	-8(%rcx,%r8,8), %ymm0
	vmovupd	(%rcx,%r8,8), %ymm1
	vmovupd	8(%rcx,%r8,8), %ymm2
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm2, %ymm0, %ymm0
	vdivpd	%ymm15, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdx,%r8,8)

	addq	$4, %r8
	cmpq	%r9, %r8
	jl	.La_vector_loop

.La_tail:
	cmpq	%r10, %r8
	jge	.Ltime_done

.La_scalar_loop:
	vmovsd	-8(%rcx,%r8,8), %xmm0
	vmovsd	(%rcx,%r8,8), %xmm1
	vmovsd	8(%rcx,%r8,8), %xmm2
	vaddsd	%xmm1, %xmm0, %xmm0
	vaddsd	%xmm2, %xmm0, %xmm0
	vdivsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdx,%r8,8)

	incq	%r8
	cmpq	%r10, %r8
	jl	.La_scalar_loop

.Ltime_done:
	decq	%rdi
	jne	.Ltime_loop

	vzeroupper
	ret

.Learly_return:
	ret

	.size	jacobi1d, .-jacobi1d
	.section .note.GNU-stack,"",@progbits

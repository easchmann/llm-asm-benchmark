	.section	.rodata
	.align 8
.LC_three:
	.double	3.0

	.text
	.globl	jacobi1d
	.type	jacobi1d, @function
jacobi1d:
	# Arguments:
	#   rdi = tsteps
	#   rsi = n
	#   rdx = A
	#   rcx = B
	#
	# r10 = 8 * ((n - 2) & ~3), the number of interior bytes
	#       processed by the four-wide vector loops.

	movq	%rsi, %r10
	subq	$2, %r10
	andq	$-4, %r10
	shlq	$3, %r10

	vbroadcastsd	.LC_three(%rip), %ymm4

.Ltime_loop:
	# B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
	# rax points to B[i], and r8 points to A[i-1].
	leaq	8(%rcx), %rax
	movq	%rdx, %r8
	leaq	(%rax,%r10), %r11

	testq	%r10, %r10
	jz	.Lb_scalar_begin

	.p2align 4
.Lb_vector_loop:
	vmovupd	0(%r8), %ymm0
	vmovupd	8(%r8), %ymm1
	vmovupd	16(%r8), %ymm2
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm2, %ymm0, %ymm0
	vdivpd	%ymm4, %ymm0, %ymm0
	vmovupd	%ymm0, 0(%rax)

	addq	$32, %r8
	addq	$32, %rax
	cmpq	%r11, %rax
	jne	.Lb_vector_loop

.Lb_scalar_begin:
	# One past the last interior element of B.
	leaq	-8(%rcx,%rsi,8), %r11
	cmpq	%r11, %rax
	je	.Lb_done

	.p2align 4
.Lb_scalar_loop:
	vmovsd	0(%r8), %xmm0
	vaddsd	8(%r8), %xmm0, %xmm0
	vaddsd	16(%r8), %xmm0, %xmm0
	vdivsd	%xmm4, %xmm0, %xmm0
	vmovsd	%xmm0, 0(%rax)

	addq	$8, %r8
	addq	$8, %rax
	cmpq	%r11, %rax
	jne	.Lb_scalar_loop

.Lb_done:
	# A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
	# rax points to A[i], and r8 points to B[i-1].
	leaq	8(%rdx), %rax
	movq	%rcx, %r8
	leaq	(%rax,%r10), %r11

	testq	%r10, %r10
	jz	.La_scalar_begin

	.p2align 4
.La_vector_loop:
	vmovupd	0(%r8), %ymm0
	vmovupd	8(%r8), %ymm1
	vmovupd	16(%r8), %ymm2
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm2, %ymm0, %ymm0
	vdivpd	%ymm4, %ymm0, %ymm0
	vmovupd	%ymm0, 0(%rax)

	addq	$32, %r8
	addq	$32, %rax
	cmpq	%r11, %rax
	jne	.La_vector_loop

.La_scalar_begin:
	# One past the last interior element of A.
	leaq	-8(%rdx,%rsi,8), %r11
	cmpq	%r11, %rax
	je	.La_done

	.p2align 4
.La_scalar_loop:
	vmovsd	0(%r8), %xmm0
	vaddsd	8(%r8), %xmm0, %xmm0
	vaddsd	16(%r8), %xmm0, %xmm0
	vdivsd	%xmm4, %xmm0, %xmm0
	vmovsd	%xmm0, 0(%rax)

	addq	$8, %r8
	addq	$8, %rax
	cmpq	%r11, %rax
	jne	.La_scalar_loop

.La_done:
	decq	%rdi
	jne	.Ltime_loop

	vzeroupper
	ret
	.size	jacobi1d, .-jacobi1d

	.section	.note.GNU-stack,"",@progbits

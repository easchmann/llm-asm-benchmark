	.section .rodata
	.p2align 3
.LC_third:
	.double 0.3333333333333333333333333333333333333

	.text
	.p2align 4
	.globl jacobi1d
	.type jacobi1d, @function
jacobi1d:
	# Defensive checks; the normal contract has tsteps >= 1 and n >= 3.
	testq	%rdi, %rdi
	jle	.Lreturn
	cmpq	$3, %rsi
	jl	.Lreturn

	# V = 8 + 32 * floor((n - 2) / 4): start of the scalar tail.
	leaq	-2(%rsi), %r9
	shrq	$2, %r9
	shlq	$5, %r9
	addq	$8, %r9

	# E = 8 * (n - 1): one byte offset past the final interior element.
	leaq	-1(%rsi), %r8
	shlq	$3, %r8

	# Broadcast the averaging coefficient once for both sweeps.
	vbroadcastsd	.LC_third(%rip), %ymm2

.Ltime_step:
	# First sweep: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.
	movq	%rdx, %r10		# source: A
	movq	%rcx, %r11		# destination: B
	movq	$8, %rax		# element 1

.Lb_vector_loop:
	cmpq	%r9, %rax
	jae	.Lb_scalar_loop

	vmovupd	-8(%r10,%rax), %ymm0
	vmovupd	(%r10,%rax), %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	8(%r10,%rax), %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmulpd	%ymm2, %ymm0, %ymm0
	vmovupd	%ymm0, (%r11,%rax)

	addq	$32, %rax
	jmp	.Lb_vector_loop

.Lb_scalar_loop:
	cmpq	%r8, %rax
	jae	.La_sweep_setup

	vmovsd	-8(%r10,%rax), %xmm0
	vmovsd	(%r10,%rax), %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	8(%r10,%rax), %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmulsd	%xmm2, %xmm0, %xmm0
	vmovsd	%xmm0, (%r11,%rax)

	addq	$8, %rax
	jmp	.Lb_scalar_loop

.La_sweep_setup:
	# Second sweep: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.
	movq	%rcx, %r10		# source: B
	movq	%rdx, %r11		# destination: A
	movq	$8, %rax

.La_vector_loop:
	cmpq	%r9, %rax
	jae	.La_scalar_loop

	vmovupd	-8(%r10,%rax), %ymm0
	vmovupd	(%r10,%rax), %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	8(%r10,%rax), %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmulpd	%ymm2, %ymm0, %ymm0
	vmovupd	%ymm0, (%r11,%rax)

	addq	$32, %rax
	jmp	.La_vector_loop

.La_scalar_loop:
	cmpq	%r8, %rax
	jae	.Ltime_step_done

	vmovsd	-8(%r10,%rax), %xmm0
	vmovsd	(%r10,%rax), %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	8(%r10,%rax), %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmulsd	%xmm2, %xmm0, %xmm0
	vmovsd	%xmm0, (%r11,%rax)

	addq	$8, %rax
	jmp	.La_scalar_loop

.Ltime_step_done:
	subq	$1, %rdi
	jnz	.Ltime_step

.Lreturn:
	vzeroupper
	ret
	.size jacobi1d, .-jacobi1d

	.section .note.GNU-stack,"",@progbits

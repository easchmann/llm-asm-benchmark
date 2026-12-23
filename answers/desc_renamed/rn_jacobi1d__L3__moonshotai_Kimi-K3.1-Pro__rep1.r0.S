	.section .rodata
	.p2align 3
.LC_three:
	.double 3.0

	.text
	.globl avg3_sweeps
	.type avg3_sweeps, @function
avg3_sweeps:
	# rdi = w, rsi = reps, rdx = u, rcx = len
	# r8 = number of interior elements (len - 2)
	movq	%rcx, %r8
	subq	$2, %r8

	vbroadcastsd	.LC_three(%rip), %ymm3

.Lrepeat:
	# First sweep: w[i] = (u[i-1] + u[i] + u[i+1]) / 3
	leaq	8(%rdx), %rax		# input:  &u[1]
	leaq	8(%rdi), %r10		# output: &w[1]
	movq	%r8, %r11		# elements remaining

.Lw_vector_loop:
	cmpq	$4, %r11
	jb	.Lw_tail_test

	vmovupd	-8(%rax), %ymm0
	vmovupd	(%rax), %ymm1
	vmovupd	8(%rax), %ymm2
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm2, %ymm0, %ymm0
	vdivpd	%ymm3, %ymm0, %ymm0
	vmovupd	%ymm0, (%r10)

	addq	$32, %rax
	addq	$32, %r10
	subq	$4, %r11
	jmp	.Lw_vector_loop

.Lw_tail_test:
	testq	%r11, %r11
	jz	.Lu_setup

.Lw_scalar_loop:
	vmovsd	-8(%rax), %xmm0
	vaddsd	(%rax), %xmm0, %xmm0
	vaddsd	8(%rax), %xmm0, %xmm0
	vdivsd	%xmm3, %xmm0, %xmm0
	vmovsd	%xmm0, (%r10)

	addq	$8, %rax
	addq	$8, %r10
	decq	%r11
	jne	.Lw_scalar_loop

.Lu_setup:
	# Second sweep: u[i] = (w[i-1] + w[i] + w[i+1]) / 3
	leaq	8(%rdi), %rax		# input:  &w[1]
	leaq	8(%rdx), %r10		# output: &u[1]
	movq	%r8, %r11

.Lu_vector_loop:
	cmpq	$4, %r11
	jb	.Lu_tail_test

	vmovupd	-8(%rax), %ymm0
	vmovupd	(%rax), %ymm1
	vmovupd	8(%rax), %ymm2
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm2, %ymm0, %ymm0
	vdivpd	%ymm3, %ymm0, %ymm0
	vmovupd	%ymm0, (%r10)

	addq	$32, %rax
	addq	$32, %r10
	subq	$4, %r11
	jmp	.Lu_vector_loop

.Lu_tail_test:
	testq	%r11, %r11
	jz	.Lsweep_done

.Lu_scalar_loop:
	vmovsd	-8(%rax), %xmm0
	vaddsd	(%rax), %xmm0, %xmm0
	vaddsd	8(%rax), %xmm0, %xmm0
	vdivsd	%xmm3, %xmm0, %xmm0
	vmovsd	%xmm0, (%r10)

	addq	$8, %rax
	addq	$8, %r10
	decq	%r11
	jne	.Lu_scalar_loop

.Lsweep_done:
	decq	%rsi
	jne	.Lrepeat

	vzeroupper
	ret
	.size avg3_sweeps, .-avg3_sweeps

	.section .note.GNU-stack,"",@progbits

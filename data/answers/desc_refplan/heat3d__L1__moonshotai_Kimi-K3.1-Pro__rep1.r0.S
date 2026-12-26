	.section .rodata
	.p2align 3
.LC_0_125:
	.double 0.125

	.text
	.p2align 4
	.globl heat3d
	.type heat3d, @function
heat3d:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Each time step consists of two half-steps: A -> B, then B -> A.
	addq	%rdi, %rdi

	# r15 = 8*n*n, the byte distance between successive i-planes.
	movq	%rsi, %r15
	imulq	%rsi, %r15
	salq	$3, %r15

	# r10 holds k+1.  Thus the vector bound is
	# 2 + ((n-2) & -4), and the scalar condition r10 < n means k < n-1.
	movq	%rsi, %r11
	subq	$2, %r11
	andq	$-4, %r11
	addq	$2, %r11

	vbroadcastsd	.LC_0_125(%rip), %ymm15

.Lhalf_step:
	movq	$1, %r8			# i = 1

.Li_loop:
	movq	$1, %r9			# j = 1

.Lj_loop:
	# Form the byte offset of element (i,j,0), then the source and
	# destination line pointers.
	movq	%r8, %rax
	imulq	%rsi, %rax
	addq	%r9, %rax
	imulq	%rsi, %rax
	leaq	(, %rax, 8), %r14
	leaq	(%rdx, %r14, 1), %rax
	addq	%rcx, %r14

	# rax = source (i,j), r14 = destination (i,j).
	# rbx/rbp = source (i-1)/(i+1), r12/r13 = source (j-1)/(j+1).
	movq	%rax, %rbx
	subq	%r15, %rbx
	movq	%rax, %rbp
	addq	%r15, %rbp

	movq	%rsi, %r13
	shlq	$3, %r13		# r13 = 8*n
	movq	%rax, %r12
	subq	%r13, %r12
	addq	%rax, %r13

	movq	$2, %r10		# k+1 = 2, hence k = 1
	cmpq	%r11, %r10
	jge	.Lscalar_test

	.p2align 4
.Lvector_loop:
	#ymm0 = centre/result, ymm2 = 2*centre.
	vmovupd	-8(%rax, %r10, 8), %ymm0
	vaddpd	%ymm0, %ymm0, %ymm2

	# i-direction second difference, then centre + 0.125*d_i.
	vmovupd	-8(%rbp, %r10, 8), %ymm1
	vsubpd	%ymm2, %ymm1, %ymm1
	vmovupd	-8(%rbx, %r10, 8), %ymm5
	vaddpd	%ymm5, %ymm1, %ymm1
	vmulpd	%ymm15, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0

	# j-direction second difference.
	vmovupd	-8(%r13, %r10, 8), %ymm3
	vsubpd	%ymm2, %ymm3, %ymm3
	vmovupd	-8(%r12, %r10, 8), %ymm5
	vaddpd	%ymm5, %ymm3, %ymm3
	vmulpd	%ymm15, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm0, %ymm0

	# k-direction second difference.
	vmovupd	(%rax, %r10, 8), %ymm4
	vsubpd	%ymm2, %ymm4, %ymm4
	vmovupd	-16(%rax, %r10, 8), %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4
	vmulpd	%ymm15, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0

	vmovupd	%ymm0, -8(%r14, %r10, 8)

	addq	$4, %r10
	cmpq	%r11, %r10
	jl	.Lvector_loop

.Lscalar_test:
	cmpq	%rsi, %r10
	jge	.Lrow_done

.Lscalar_loop:
	vmovsd	-8(%rax, %r10, 8), %xmm0
	vaddsd	%xmm0, %xmm0, %xmm2

	vmovsd	-8(%rbp, %r10, 8), %xmm1
	vsubsd	%xmm2, %xmm1, %xmm1
	vmovsd	-8(%rbx, %r10, 8), %xmm5
	vaddsd	%xmm5, %xmm1, %xmm1
	vmulsd	%xmm15, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	vmovsd	-8(%r13, %r10, 8), %xmm3
	vsubsd	%xmm2, %xmm3, %xmm3
	vmovsd	-8(%r12, %r10, 8), %xmm5
	vaddsd	%xmm5, %xmm3, %xmm3
	vmulsd	%xmm15, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm0, %xmm0

	vmovsd	(%rax, %r10, 8), %xmm4
	vsubsd	%xmm2, %xmm4, %xmm4
	vmovsd	-16(%rax, %r10, 8), %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmulsd	%xmm15, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0

	vmovsd	%xmm0, -8(%r14, %r10, 8)

	incq	%r10
	cmpq	%rsi, %r10
	jl	.Lscalar_loop

.Lrow_done:
	incq	%r9
	leaq	-1(%rsi), %rax		# n-1, one past the last interior index
	cmpq	%rax, %r9
	jl	.Lj_loop

	incq	%r8
	cmpq	%rax, %r8
	jl	.Li_loop

	# Swap source and destination for the next half-step.
	xchgq	%rdx, %rcx
	decq	%rdi
	jne	.Lhalf_step

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	vzeroupper
	ret
	.size heat3d, .-heat3d

	.section .note.GNU-stack,"",@progbits

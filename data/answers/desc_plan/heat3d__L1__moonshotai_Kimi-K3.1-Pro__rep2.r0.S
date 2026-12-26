	.section .rodata
	.p2align 3
.LC0_125:
	.double 0.125

	.text
	.globl heat3d
	.type heat3d, @function
heat3d:
	# Defensive checks; valid inputs always satisfy these conditions.
	testq	%rdi, %rdi
	jle	.Lheat3d_early_return
	cmpq	$3, %rsi
	jl	.Lheat3d_early_return

	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# rbp  = remaining time steps
	# rbx  = m = n - 2, the interior extent
	# r8   = Sj = 8*n
	# r9   = Si = 8*n*n
	# r10  = current source array base
	# r11  = current destination array base
	movq	%rdi, %rbp
	leaq	-2(%rsi), %rbx
	leaq	(,%rsi,8), %r8
	movq	%rsi, %r9
	imulq	%rsi, %r9
	salq	$3, %r9
	movq	%rdx, %r10
	movq	%rcx, %r11

	vbroadcastsd	.LC0_125(%rip), %ymm15

.Ltime_loop:
	movl	$2, %edi		# Two passes per time step.

.Lpass_loop:
	# Start at source and destination element (1,1,1).
	leaq	(%r10,%r9), %r14
	addq	%r8, %r14
	addq	$8, %r14
	leaq	(%r11,%r9), %r15
	addq	%r8, %r15
	addq	$8, %r15

	movq	%rbx, %r12		# Interior i planes remaining.

.Li_loop:
	movq	%rbx, %r13		# Interior j rows remaining in this plane.

.Lj_loop:
	# rax = number of four-element vectors, rcx = scalar tail length.
	movq	%rbx, %rax
	shrq	$2, %rax
	movq	%rbx, %rcx
	andq	$3, %rcx

	testq	%rax, %rax
	jz	.Lscalar_tail

.Lvector_loop:
	# ymm0 = C, ymm1 = 2*C.
	vmovupd	(%r14), %ymm0
	vaddpd	%ymm0, %ymm0, %ymm1

	# i contribution:
	# 0.125 * ((A[i+1][j][k] - 2*C) + A[i-1][j][k]).
	vmovupd	(%r14,%r9), %ymm2
	movq	%r14, %rdx
	subq	%r9, %rdx
	vmovupd	(%rdx), %ymm3
	vsubpd	%ymm1, %ymm2, %ymm2
	vaddpd	%ymm3, %ymm2, %ymm2
	vmulpd	%ymm15, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm4	# C + i contribution

	# j contribution.
	vmovupd	(%r14,%r8), %ymm2
	movq	%r14, %rdx
	subq	%r8, %rdx
	vmovupd	(%rdx), %ymm3
	vsubpd	%ymm1, %ymm2, %ymm2
	vaddpd	%ymm3, %ymm2, %ymm2
	vmulpd	%ymm15, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm4, %ymm4

	# k contribution.
	vmovupd	8(%r14), %ymm2
	vmovupd	-8(%r14), %ymm3
	vsubpd	%ymm1, %ymm2, %ymm2
	vaddpd	%ymm3, %ymm2, %ymm2
	vmulpd	%ymm15, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm4, %ymm4

	vmovupd	%ymm4, (%r15)
	addq	$32, %r14
	addq	$32, %r15
	decq	%rax
	jne	.Lvector_loop

.Lscalar_tail:
	testq	%rcx, %rcx
	jz	.Lrow_done

.Lscalar_loop:
	# xmm0 = C, xmm1 = 2*C.
	vmovsd	(%r14), %xmm0
	vaddsd	%xmm0, %xmm0, %xmm1

	# i contribution.
	vmovsd	(%r14,%r9), %xmm2
	movq	%r14, %rdx
	subq	%r9, %rdx
	vmovsd	(%rdx), %xmm3
	vsubsd	%xmm1, %xmm2, %xmm2
	vaddsd	%xmm3, %xmm2, %xmm2
	vmulsd	%xmm15, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm4

	# j contribution.
	vmovsd	(%r14,%r8), %xmm2
	movq	%r14, %rdx
	subq	%r8, %rdx
	vmovsd	(%rdx), %xmm3
	vsubsd	%xmm1, %xmm2, %xmm2
	vaddsd	%xmm3, %xmm2, %xmm2
	vmulsd	%xmm15, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm4, %xmm4

	# k contribution.
	vmovsd	8(%r14), %xmm2
	vmovsd	-8(%r14), %xmm3
	vsubsd	%xmm1, %xmm2, %xmm2
	vaddsd	%xmm3, %xmm2, %xmm2
	vmulsd	%xmm15, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm4, %xmm4

	vmovsd	%xmm4, (%r15)
	addq	$8, %r14
	addq	$8, %r15
	decq	%rcx
	jne	.Lscalar_loop

.Lrow_done:
	# The row advanced by 8*m bytes.  Skipping two more elements
	# advances by exactly Sj, reaching (i,j+1,1).
	addq	$16, %r14
	addq	$16, %r15
	decq	%r13
	jne	.Lj_loop

	# After m rows the pointers have advanced by m*Sj.  Adding
	# 2*Sj reaches (i+1,1,1), since Si - m*Sj = 2*Sj.
	leaq	(%r14,%r8,2), %r14
	leaq	(%r15,%r8,2), %r15
	decq	%r12
	jne	.Li_loop

	# Swap source and destination bases for the next pass.
	movq	%r10, %rax
	movq	%r11, %r10
	movq	%rax, %r11

	decq	%rdi
	jne	.Lpass_loop
	decq	%rbp
	jne	.Ltime_loop

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

.Lheat3d_early_return:
	ret
	.size	heat3d, .-heat3d

	.section .note.GNU-stack,"",@progbits

	.section	.rodata
	.p2align	3
.LC0_125:
	.double		0.125

	.text
	.p2align	4
	.globl		heat3d
	.type		heat3d, @function
heat3d:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# RBX = s = 8*n, RBP = p = 8*n*n, R15 = m = n-2.
	movq	%rsi, %rbx
	shlq	$3, %rbx
	movq	%rbx, %rbp
	imulq	%rsi, %rbp
	leaq	-2(%rsi), %r15
	movq	%rdi, %r14

	# Bias both array pointers to element (1,1,1).
	leaq	8(%rbp,%rbx), %rax
	addq	%rax, %rdx
	addq	%rax, %rcx
	movq	%rdx, %r12		# current source
	movq	%rcx, %r13		# current destination

	vbroadcastsd	.LC0_125(%rip), %ymm5

.Ltime_loop:
	movl	$2, %edi		# two passes per time step

.Lpass_loop:
	movq	%r12, %r10
	movq	%r13, %r11
	movq	%r15, %r8		# i planes remaining

.Li_loop:
	movq	%r15, %r9		# j rows remaining in this plane

.Lj_loop:
	movq	%r10, %rdx		# source center at k=1
	movq	%r11, %rcx		# destination at k=1
	movq	%r15, %rax		# k elements remaining

.Lvector_test:
	cmpq	$4, %rax
	jb	.Lscalar_test

	# YMM0 = C, YMM1 = 2*C.
	vmovupd	(%rdx), %ymm0
	vaddpd	%ymm0, %ymm0, %ymm1

	# YMM2 = Di = A(i-1) + A(i+1) - 2*C.
	movq	%rdx, %rsi
	subq	%rbp, %rsi
	vmovupd	(%rsi), %ymm2
	vmovupd	(%rdx,%rbp), %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	vsubpd	%ymm1, %ymm2, %ymm2

	# YMM3 = Dj, then YMM2 = Di + Dj.
	movq	%rdx, %rsi
	subq	%rbx, %rsi
	vmovupd	(%rsi), %ymm3
	vmovupd	(%rdx,%rbx), %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3
	vsubpd	%ymm1, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2

	# Form Dk, accumulate it, scale, and add the center values.
	vmovupd	-8(%rdx), %ymm3
	vmovupd	8(%rdx), %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3
	vsubpd	%ymm1, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	vmulpd	%ymm5, %ymm2, %ymm2
	vaddpd	%ymm0, %ymm2, %ymm2
	vmovupd	%ymm2, (%rcx)

	addq	$32, %rdx
	addq	$32, %rcx
	subq	$4, %rax
	jmp	.Lvector_test

.Lscalar_test:
	testq	%rax, %rax
	jz	.Lrow_done

	# XMM0 = C, XMM1 = 2*C.
	vmovsd	(%rdx), %xmm0
	vaddsd	%xmm0, %xmm0, %xmm1

	# Di.
	movq	%rdx, %rsi
	subq	%rbp, %rsi
	vmovsd	(%rsi), %xmm2
	vmovsd	(%rdx,%rbp), %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vsubsd	%xmm1, %xmm2, %xmm2

	# Dj, followed by Di + Dj.
	movq	%rdx, %rsi
	subq	%rbx, %rsi
	vmovsd	(%rsi), %xmm3
	vmovsd	(%rdx,%rbx), %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3
	vsubsd	%xmm1, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2

	# Dk, final scaling, and center addition.
	vmovsd	-8(%rdx), %xmm3
	vmovsd	8(%rdx), %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3
	vsubsd	%xmm1, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vmulsd	%xmm5, %xmm2, %xmm2
	vaddsd	%xmm0, %xmm2, %xmm2
	vmovsd	%xmm2, (%rcx)

	addq	$8, %rdx
	addq	$8, %rcx
	decq	%rax
	jmp	.Lscalar_test

.Lrow_done:
	addq	%rbx, %r10
	addq	%rbx, %r11
	decq	%r9
	jnz	.Lj_loop

	# Advance from just past this plane's rows to (i+1,1,1).
	movq	%rbp, %rsi
	movq	%rbx, %rax
	imulq	%r15, %rax
	subq	%rax, %rsi		# RSI = p - m*s
	addq	%rsi, %r10
	addq	%rsi, %r11
	decq	%r8
	jnz	.Li_loop

	# Exchange source and destination after every pass.
	xchgq	%r12, %r13
	decq	%rdi
	jnz	.Lpass_loop

	decq	%r14
	jnz	.Ltime_loop

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size		heat3d, .-heat3d

	.section	.note.GNU-stack,"",@progbits

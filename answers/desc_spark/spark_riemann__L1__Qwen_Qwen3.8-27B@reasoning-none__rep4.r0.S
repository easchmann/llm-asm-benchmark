	.file	"spark_riemann.S"
	.text
	.globl spark_riemann
	.type	spark_riemann, @function

spark_riemann:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$288, %rsp

	movq	%rdi, %r12
	movq	%rsi, %r13
	movq	%rdx, %r14
	movq	%rcx, %r15
	movq	%r8, %rbx
	movapd	%xmm0, %xmm7
	movq	%r9, %r11

	cmpq	$0, %r12
	jle	.Ldone

	movq	$0, %rax

.Lface_loop:
	movq	%rax, %rcx
	leaq	(, %rcx, 8), %rcx
	imulq	$7, %rcx
	addq	%r14, %rcx

	leaq	(, %rax, 8), %rax
	imulq	$7, %rax
	addq	$56, %rax
	addq	%r13, %rax

	# Load L
	movsd	(%rcx), %xmm0
	movsd	%xmm0, -40(%rbp)
	addq	$8, %rcx
	movsd	(%rcx), %xmm0
	movsd	%xmm0, -48(%rbp)
	addq	$8, %rcx
	movsd	(%rcx), %xmm0
	movsd	%xmm0, -56(%rbp)
	addq	$8, %rcx
	movsd	(%rcx), %xmm0
	movsd	%xmm0, -64(%rbp)
	addq	$8, %rcx
	movsd	(%rcx), %xmm0
	movsd	%xmm0, -72(%rbp)
	addq	$8, %rcx
	movsd	(%rcx), %xmm0
	movsd	%xmm0, -80(%rbp)
	addq	$8, %rcx
	movsd	(%rcx), %xmm0
	movsd	%xmm0, -88(%rbp)

	# Load R
	movsd	(%rax), %xmm0
	movsd	%xmm0, -96(%rbp)
	addq	$8, %rax
	movsd	(%rax), %xmm0
	movsd	%xmm0, -104(%rbp)
	addq	$8, %rax
	movsd	(%rax), %xmm0
	movsd	%xmm0, -112(%rbp)
	addq	$8, %rax
	movsd	(%rax), %xmm0
	movsd	%xmm0, -120(%rbp)
	addq	$8, %rax
	movsd	(%rax), %xmm0
	movsd	%xmm0, -128(%rbp)
	addq	$8, %rax
	movsd	(%rax), %xmm0
	movsd	%xmm0, -136(%rbp)
	addq	$8, %rax
	movsd	(%rax), %xmm0
	movsd	%xmm0, -144(%rbp)

	# Check small values
	pxor	%xmm15, %xmm15
	movsd	-40(%rbp), %xmm0
	cmpltsd	%xmm7, %xmm0
	setb	%al
	cmpltsd	%xmm15, %xmm0
	setb	%bl
	andb	%bl, %al
	jnz	.Lzero

	movsd	-96(%rbp), %xmm0
	cmpltsd	%xmm7, %xmm0
	setb	%cl
	cmpltsd	%xmm15, %xmm0
	setb	%dl
	andb	%dl, %cl
	jnz	.Lzero

	movsd	-72(%rbp), %xmm0
	cmpltsd	%xmm7, %xmm0
	setb	%al
	cmpltsd	%xmm15, %xmm0
	setb	%bl
	andb	%bl, %al
	jnz	.Lzero

	movsd	-128(%rbp), %xmm0
	cmpltsd	%xmm7, %xmm0
	setb	%cl
	cmpltsd	%xmm15, %xmm0
	setb	%dl
	andb	%dl, %cl
	jnz	.Lzero

	# c_L
	movsd	-80(%rbp), %xmm0
	mulsd	-72(%rbp), %xmm0
	divsd	-40(%rbp), %xmm0
	sqrtsd	%xmm0, %xmm0
	movsd	%xmm0, -152(%rbp)

	# c_R
	movsd	-136(%rbp), %xmm0
	mulsd	-128(%rbp), %xmm0
	divsd	-96(%rbp), %xmm0
	sqrtsd	%xmm0, %xmm0
	movsd	%xmm0, -160(%rbp)

	# SL
	movsd	-48(%rbp), %xmm0
	subsd	-152(%rbp), %xmm0
	movsd	-104(%rbp), %xmm1
	subsd	-160(%rbp), %xmm1
	minsd	%xmm1, %xmm0
	movsd	%xmm0, -168(%rbp)

	# SR
	movsd	-48(%rbp), %xmm0
	addsd	-152(%rbp), %xmm0
	movsd	-104(%rbp), %xmm1
	addsd	-160(%rbp), %xmm1
	maxsd	%xmm1, %xmm0
	movsd	%xmm0, -176(%rbp)

	# Check SL/SR for simple cases
	pxor	%xmm1, %xmm1
	movsd	-168(%rbp), %xmm0
	ucomisd	%xmm1, %xmm0
	seta	%al
	testb	$1, %al
	jnz	.Lsimple_FL

	movsd	-176(%rbp), %xmm0
	ucomisd	%xmm1, %xmm0
	setb	%al
	testb	$1, %al
	jnz	.Lsimple_FR

	# Complex case
	# ... [implementation]

.Lsimple_FL:
	# Compute F_L and store
	# F_L = (rho_L*u_L, rho_L*u_L^2+p_L, rho_L*u_L*v_L, rho_L*u_L*w_L, (E_L+p_L)*u_L)
	movsd	-40(%rbp), %xmm0
	mulsd	-48(%rbp), %xmm0
	movsd	%xmm0, -184(%rbp)
	
	# E_L
	movsd	-48(%rbp), %xmm1
	mulsd	%xmm1, %xmm1
	movsd	-56(%rbp), %xmm2
	mulsd	%xmm2, %xmm2
	addsd	%xmm2, %xmm1
	movsd	-64(%rbp), %xmm2
	mulsd	%xmm2, %xmm2
	addsd	%xmm2, %xmm1
	movsd	-40(%rbp), %xmm2
	mulsd	%xmm1, %xmm2
	movsd	$.LC_half, %xmm3
	mulsd	%xmm3, %xmm2
	addsd	-88(%rbp), %xmm2
	# F_L[1] = rho_L*u_L^2 + p_L
	movsd	-40(%rbp), %xmm1
	mulsd	-48(%rbp), %xmm1
	mulsd	-48(%rbp), %xmm1
	addsd	-72(%rbp), %xmm1
	movsd	%xmm1, -192(%rbp)
	# F_L[2] = rho_L*u_L*v_L
	movsd	-40(%rbp), %xmm1
	mulsd	-48(%rbp), %xmm1
	mulsd	-56(%rbp), %xmm1
	movsd	%xmm1, -200(%rbp)
	# F_L[3] = rho_L*u_L*w_L
	movsd	-40(%rbp), %xmm1
	mulsd	-48(%rbp), %xmm1
	mulsd	-64(%rbp), %xmm1
	movsd	%xmm1, -208(%rbp)
	# F_L[4] = (E_L+p_L)*u_L
	addsd	-72(%rbp), %xmm2
	mulsd	-48(%rbp), %xmm2
	movsd	%xmm2, -216(%rbp)

	# Store to flux
	movq	%r12, %rcx
	leaq	(, %rax, 5), %rcx
	imulq	$8, %rcx
	addq	%r11, %rcx
	movsd	-184(%rbp), (%rcx)
	movsd	-192(%rbp), 8(%rcx)
	movsd	-200(%rbp), 16(%rcx)
	movsd	-208(%rbp), 24(%rcx)
	movsd	-216(%rbp), 32(%rcx)

	jmp	.Lnext

.Lsimple_FR:
	# Similar for F_R
	# ... [similar computation]
	movsd	-96(%rbp), %xmm0
	mulsd	-104(%rbp), %xmm0
	movsd	%xmm0, -184(%rbp)
	movsd	-104(%rbp), %xmm1
	mulsd	%xmm1, %xmm1
	movsd	-112(%rbp), %xmm2
	mulsd	%xmm2, %xmm2
	addsd	%xmm2, %xmm1
	movsd	-120(%rbp), %xmm2
	mulsd	%xmm2, %xmm2
	addsd	%xmm2, %xmm1
	movsd	-96(%rbp), %xmm2
	mulsd	%xmm1, %xmm2
	movsd	$.LC_half, %xmm3
	mulsd	%xmm3, %xmm2
	addsd	-144(%rbp), %xmm2
	movsd	-96(%rbp), %xmm1
	mulsd	-104(%rbp), %xmm1
	mulsd	-104(%rbp), %xmm1
	addsd	-128(%rbp), %xmm1
	movsd	%xmm1, -192(%rbp)
	movsd	-96(%rbp), %xmm1
	mulsd	-104(%rbp), %xmm1
	mulsd	-112(%rbp), %xmm1
	movsd	%xmm1, -200(%rbp)
	movsd	-96(%rbp), %xmm1
	mulsd	-104(%rbp), %xmm1
	mulsd	-120(%rbp), %xmm1
	movsd	%xmm1, -208(%rbp)
	addsd	-128(%rbp), %xmm2
	mulsd	-104(%rbp), %xmm2
	movsd	%xmm2, -216(%rbp)

	movq	%r12, %rcx
	leaq	(, %rax, 5), %rcx
	imulq	$8, %rcx
	addq	%r11, %rcx
	movsd	-184(%rbp), (%rcx)
	movsd	-192(%rbp), 8(%rcx)
	movsd	-200(%rbp), 16(%rcx)
	movsd	-208(%rbp), 24(%rcx)
	movsd	-216(%rbp), 32(%rcx)

	jmp	.Lnext

.Lzero:
	pxor	%xmm0, %xmm0
	movq	%r12, %rcx
	leaq	(, %rax, 5), %rcx
	imulq	$8, %rcx
	addq	%r11, %rcx
	movapd	%xmm0, (%rcx)
	addq	$32, %rcx
	movapd	%xmm0, (%rcx)

.Lnext:
	addq	$1, %rax
	cmpq	%r12, %rax
	jle	.Lface_loop

.Ldone:
	leave
	ret

	.section .rodata
.LC_half:
	.long	0x3ff0, 0x0000, 0x0000, 0x0000
	.long	0x0000, 0x0000, 0x0000, 0x0000

	.size	spark_riemann, .-spark_riemann

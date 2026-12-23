	.text
	.globl spark_rkupdate
	.p2align 4
spark_rkupdate:
	pushq   %rbp
	movq    %rsp, %rbp
	pushq   %r15
	pushq   %r14
	pushq   %r13
	pushq   %r12
	pushq   %r11
	pushq   %r10
	pushq   %r9
	pushq   %r8
	pushq   %rbx
	subq    $320, %rsp

	# Constants
	movsd   %xmm0, -8(%rbp)
	movsd   %xmm1, -16(%rbp)
	movsd   %xmm2, -24(%rbp)
	movsd   %xmm3, -32(%rbp)
	movsd   %xmm4, -40(%rbp)
	movsd   %xmm5, -48(%rbp)
	movsd   %xmm6, -56(%rbp)

	movsd   -8(%rbp), %xmm0
	movsd   -16(%rbp), %xmm1
	divsd   %xmm1, %xmm0
	movsd   %xmm0, -64(%rbp)

	movq    %rdi, %r12
	movq    %rsi, %r13
	movq    %rdx, %r14
	movq    %rcx, %r15
	movq    $0, %r8

	# 0.5 constant
	movq    $0x3FE0000000000000, -320(%rbp)

.Loop:
	cmpq    %r8, %r12
	jge     .LDone

	movq    %r8, %rax
	imulq   $6, %rax
	addq    %r13, %rax
	movq    %r8, %rbx
	imulq   $6, %rbx
	addq    %r14, %rbx
	movq    %r8, %rcx
	imulq   $5, %rcx
	addq    %r15, %rcx
	movq    %r8, %r9
	leaq    1(%r9), %r9
	imulq   $5, %r9
	addq    %r15, %r9

	movsd   0(%rax), -72(%rbp)
	movsd   8(%rax), -80(%rbp)
	movsd   16(%rax), -88(%rbp)
	movsd   24(%rax), -96(%rbp)
	movsd   32(%rax), -104(%rbp)
	movsd   0(%rbx), -112(%rbp)
	movsd   8(%rbx), -120(%rbp)
	movsd   16(%rbx), -128(%rbp)
	movsd   24(%rbx), -136(%rbp)
	movsd   32(%rbx), -144(%rbp)
	movsd   0(%rcx), -152(%rbp)
	movsd   8(%rcx), -160(%rbp)
	movsd   16(%rcx), -168(%rbp)
	movsd   24(%rcx), -176(%rbp)
	movsd   32(%rcx), -184(%rbp)
	movsd   0(%r9), -192(%rbp)
	movsd   8(%r9), -200(%rbp)
	movsd   16(%r9), -208(%rbp)
	movsd   24(%r9), -216(%rbp)
	movsd   32(%r9), -224(%rbp)

	# u[0]
	movsd   -72(%rbp), %xmm0
	movsd   -24(%rbp), %xmm1
	mulsd   %xmm1, %xmm0
	movsd   -112(%rbp), %xmm2
	movsd   -32(%rbp), %xmm3
	mulsd   %xmm3, %xmm2
	addsd   %xmm2, %xmm0
	movsd   -192(%rbp), %xmm4
	movsd   -152(%rbp), %xmm5
	subsd   %xmm5, %xmm4
	movsd   -64(%rbp), %xmm6
	mulsd   %xmm6, %xmm4
	movsd   -40(%rbp), %xmm7
	mulsd   %xmm7, %xmm4
	subsd   %xmm4, %xmm0
	movsd   %xmm0, -232(%rbp)

	# u[1]
	movsd   -72(%rbp), %xmm0
	movsd   -80(%rbp), %xmm1
	mulsd   %xmm1, %xmm0
	movsd   -24(%rbp), %xmm2
	mulsd   %xmm2, %xmm0
	movsd   -112(%rbp), %xmm3
	movsd   -120(%rbp), %xmm4
	mulsd   %xmm4, %xmm3
	movsd   -32(%rbp), %xmm5
	mulsd   %xmm5, %xmm3
	addsd   %xmm3, %xmm0
	movsd   %xmm0, -240(%rbp)
	movsd   -200(%rbp), %xmm0
	movsd   -160(%rbp), %xmm1
	subsd   %xmm1, %xmm0
	movsd   -64(%rbp), %xmm2
	mulsd   %xmm2, %xmm0
	movsd   -40(%rbp), %xmm3
	mulsd   %xmm3, %xmm0
	movsd   -240(%rbp), %xmm1
	subsd   %xmm0, %xmm1
	movsd   %xmm1, -240(%rbp)

	# u[2]
	movsd   -72(%rbp), %xmm0
	movsd   -88(%rbp), %xmm1
	mulsd   %xmm1, %xmm0
	movsd   -24(%rbp), %xmm2
	mulsd   %xmm2, %xmm0
	movsd   -112(%rbp), %xmm3
	movsd   -128(%rbb), %xmm4
	mulsd   %xmm4, %xmm3
	movsd   -32(%rbp), %xmm5
	mulsd   %xmm5, %xmm3
	addsd   %xmm3, %xmm0
	movsd   %xmm0, -248(%rbp)
	movsd   -208(%rbp), %xmm0
	movsd   -168(%rbp), %xmm1
	subsd   %xmm1, %xmm0
	movsd   -64(%rbp), %xmm2
	mulsd   %xmm2, %xmm0
	movsd   -40(%rbp), %xmm3
	mulsd   %xmm3, %xmm0
	movsd   -248(%rbp), %xmm1
	subsd   %xmm0, %xmm1
	movsd   %xmm1, -248(%rbp)

	# u[3]
	movsd   -72(%rbp), %xmm0
	movsd   -96(%rbp), %xmm1
	mulsd   %xmm1, %xmm0
	movsd   -24(%rbp), %xmm2
	mulsd   %xmm2, %xmm0
	movsd   -112(%rbp), %xmm3
	movsd   -136(%rbp), %xmm4
	mulsd   %xmm4, %xmm3
	movsd   -32(%rbp), %xmm5
	mulsd   %xmm5, %xmm3
	addsd   %xmm3, %xmm0
	movsd   %xmm0, -256(%rbp)
	movsd   -216(%rbp), %xmm0
	movsd   -176(%rbp), %xmm1
	subsd   %xmm1, %xmm0
	movsd   -64(%rbp), %xmm2
	mulsd   %xmm2, %xmm0
	movsd   -40(%rbp), %xmm3
	mulsd   %xmm3, %xmm0
	movsd   -256(%rbp), %xmm1
	subsd   %xmm0, %xmm1
	movsd   %xmm1, -256(%rbp)

	# u[4]
	movsd   -72(%rbp), %xmm0
	movsd   -104(%rbp), %xmm1
	mulsd   %xmm1, %xmm0
	movsd   -24(%rbp), %xmm2
	mulsd   %xmm2, %xmm0
	movsd   -112(%rbp), %xmm3
	movsd   -144(%rbp), %xmm4
	mulsd   %xmm4, %xmm3
	movsd   -32(%rbp), %xmm5
	mulsd   %xmm5, %xmm3
	addsd   %xmm3, %xmm0
	movsd   %xmm0, -264(%rbp)
	movsd   -224(%rbp), %xmm0
	movsd   -184(%rbp), %xmm1
	subsd   %xmm1, %xmm0
	movsd   -64(%rbp), %xmm2
	mulsd   %xmm2, %xmm0
	movsd   -40(%rbp), %xmm3
	mulsd   %xmm3, %xmm0
	movsd   -264(%rbp), %xmm1
	subsd   %xmm0, %xmm1
	movsd   %xmm1, -264(%rbp)

	# rho = max(u[0], smalldens)
	movsd   -232(%rbp), %xmm0
	movsd   -48(%rbp), %xmm1
	comisd  %xmm1, %xmm0
	jae     .Lrho_ok
	movsd   %xmm1, %xmm0
.Lrho_ok:
	movsd   %xmm0, -272(%rbp)

	# vx, vy, vz, e
	movsd   -240(%rbp), %xmm0
	movsd   -272(%rbp), %xmm1
	divsd   %xmm1, %xmm0
	movsd   %xmm0, -280(%rbp)

	movsd   -248(%rbp), %xmm0
	movsd   -272(%rbp), %xmm1
	divsd   %xmm1, %xmm0
	movsd   %xmm0, -288(%rbp)

	movsd   -256(%rbp), %xmm0
	movsd   -272(%rbp), %xmm1
	divsd   %xmm1, %xmm0
	movsd   %xmm0, -296(%rbp)

	movsd   -264(%rbp), %xmm0
	movsd   -272(%rbp), %xmm1
	divsd   %xmm1, %xmm0
	movsd   %xmm0, -304(%rbp)

	# e = max(smalle, e)
	movsd   -304(%rbp), %xmm0
	movsd   -56(%rbp), %xmm1
	comisd  %xmm1, %xmm0
	jge     .Le_ok
	movsd   %xmm1, %xmm0
.Le_ok:
	movsd   %xmm0, -304(%rbp)

	# ei = e - 0.5*(vx^2+vy^2+vz^2)
	movsd   -280(%rbp), %xmm0
	movsd   -288(%rbp), %xmm1
	movsd   -296(%rbp), %xmm2
	mulsd   %xmm0, %xmm0
	mulsd   %xmm1, %xmm1
	mulsd   %xmm2, %xmm2
	addsd   %xmm1, %xmm0
	addsd   %xmm2, %xmm0
	movsd   -320(%rbp), %xmm3
	mulsd   %xmm3, %xmm0
	movsd   -304(%rbp), %xmm1
	subsd   %xmm0, %xmm1
	movsd   %xmm1, -312(%rbp)

	# ei = max(smalle, ei)
	movsd   -312(%rbp), %xmm0
	movsd   -56(%rbp), %xmm1
	comisd  %xmm1, %xmm0
	jge     .Lei_ok
	movsd   %xmm1, %xmm0
.Lei_ok:
	movsd   %xmm0, -312(%rbp)

	# Store to b
	movsd   -272(%rbp), 0(%rbx)
	movsd   -280(%rbp), 8(%rbx)
	movsd   -288(%rbp), 16(%rbx)
	movsd   -296(%rbp), 24(%rbx)
	movsd   -304(%rbp), 32(%rbx)
	movsd   -312(%rbp), 40(%rbx)

	# Next iteration
	addq    $1, %r8
	jmp     .Loop

.LDone:
	addq    $320, %rsp
	popq    %rbx
	popq    %r8
	popq    %r9
	popq    %r10
	popq    %r11
	popq    %r12
	popq    %r13
	popq    %r14
	popq    %r15
	leaveq
	ret
	.size spark_rkupdate, .-spark_rkupdate

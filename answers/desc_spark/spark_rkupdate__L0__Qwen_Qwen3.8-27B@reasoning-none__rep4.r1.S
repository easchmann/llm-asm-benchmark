	.text
	.globl spark_rkupdate
	.p2align 4
spark_rkupdate:
	pushq   %rbp
	movq    %rsp, %rbp
	subq    $64, %rsp
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15

	# Store 0.5 on stack for later use
	movq    $0x3FE0000000000000, %rax
	movsd   %rax, -32(%rsp)

	movq    %rdi, %r12
	movq    %rsi, %r13
	movq    %rdx, %r14
	movq    %rcx, %r15

	movsd   %xmm1, %xmm6
	movsd   %xmm2, %xmm7
	movsd   %xmm3, %xmm8
	movsd   %xmm4, %xmm10
	movsd   %xmm5, %xmm11

	movq    %r8, -8(%rsp)
	movsd   -8(%rsp), %xmm9
	divsd   %xmm0, %xmm9

	movq    $0, %rax

.Lloop:
	cmpq    %r12, %rax
	jge     .Lend

	movq    %rax, %rbx
	shlq    $5, %rbx
	movq    %rax, %r8
	shlq    $4, %r8
	addq    %r8, %rbx

	lea     (%r13, %rbx), %rdi
	lea     (%r14, %rbx), %rsi

	movq    %rax, %rbx
	shlq    $5, %rbx
	movq    %rax, %r8
	shlq    $3, %r8
	addq    %r8, %rbx

	lea     (%r15, %rbx), %rdx
	addq    $40, %rbx
	lea     (%r15, %rbx), %rcx

	movsd   0(%rdi), %xmm0
	movsd   8(%rdi), %xmm1
	movsd   16(%rdi), %xmm2
	movsd   24(%rdi), %xmm3
	movsd   32(%rdi), %xmm4

	movsd   %xmm0, -16(%rsp)

	movsd   0(%rsi), %xmm5
	movsd   8(%rsi), %xmm12
	movsd   16(%rsi), %xmm13
	movsd   24(%rsi), %xmm14
	movsd   32(%rsi), %xmm15

	movsd   %xmm5, -24(%rsp)

	# v=0
	movsd   0(%rdx), %xmm1
	movsd   0(%rcx), %xmm2
	subsd   %xmm1, %xmm2
	mulsd   %xmm9, %xmm2
	mulsd   %xmm8, %xmm2
	mulsd   %xmm6, %xmm0
	mulsd   %xmm7, %xmm5
	addsd   %xmm0, %xmm5
	subsd   %xmm2, %xmm5
	ucomisd %xmm10, %xmm5
	jbe     .Lrho0
	movsd   %xmm5, %xmm3
	jmp     .Larho0
.Lrho0:
	movsd   %xmm10, %xmm3
.Larho0:
	movsd   %xmm3, 0(%rsi)

	# v=1
	movsd   -16(%rsp), %xmm0
	mulsd   %xmm1, %xmm0
	movsd   -24(%rsp), %xmm5
	mulsd   %xmm12, %xmm5
	movsd   8(%rdx), %xmm1
	movsd   8(%rcx), %xmm2
	subsd   %xmm1, %xmm2
	mulsd   %xmm9, %xmm2
	mulsd   %xmm8, %xmm2
	mulsd   %xmm6, %xmm0
	mulsd   %xmm7, %xmm5
	addsd   %xmm0, %xmm5
	subsd   %xmm2, %xmm5
	divsd   %xmm3, %xmm5
	movsd   %xmm5, 8(%rsi)

	# v=2
	movsd   -16(%rsp), %xmm0
	mulsd   %xmm2, %xmm0
	movsd   -24(%rsp), %xmm5
	mulsd   %xmm13, %xmm5
	movsd   16(%rdx), %xmm1
	movsd   16(%rcx), %xmm2
	subsd   %xmm1, %xmm2
	mulsd   %xmm9, %xmm2
	mulsd   %xmm8, %xmm2
	mulsd   %xmm6, %xmm0
	mulsd   %xmm7, %xmm5
	addsd   %xmm0, %xmm5
	subsd   %xmm2, %xmm5
	divsd   %xmm3, %xmm5
	movsd   %xmm5, 16(%rsi)

	# v=3
	movsd   -16(%rsp), %xmm0
	mulsd   %xmm3, %xmm0
	movsd   -24(%rsp), %xmm5
	mulsd   %xmm14, %xmm5
	movsd   24(%rdx), %xmm1
	movsd   24(%rcx), %xmm2
	subsd   %xmm1, %xmm2
	mulsd   %xmm9, %xmm2
	mulsd   %xmm8, %xmm2
	mulsd   %xmm6, %xmm0
	mulsd   %xmm7, %xmm5
	addsd   %xmm0, %xmm5
	subsd   %xmm2, %xmm5
	divsd   %xmm3, %xmm5
	movsd   %xmm5, 24(%rsi)

	# v=4
	movsd   -16(%rsp), %xmm0
	mulsd   %xmm4, %xmm0
	movsd   -24(%rsp), %xmm5
	mulsd   %xmm15, %xmm5
	movsd   32(%rdx), %xmm1
	movsd   32(%rcx), %xmm2
	subsd   %xmm1, %xmm2
	mulsd   %xmm9, %xmm2
	mulsd   %xmm8, %xmm2
	mulsd   %xmm6, %xmm0
	mulsd   %xmm7, %xmm5
	addsd   %xmm0, %xmm5
	subsd   %xmm2, %xmm5
	divsd   %xmm3, %xmm5
	ucomisd %xmm11, %xmm5
	jbe     .Le4
	movsd   %xmm5, %xmm4
	jmp     .Lafter_e4
.Le4:
	movsd   %xmm11, %xmm4
.Lafter_e4:
	movsd   %xmm4, 32(%rsi)

	# ei
	movsd   8(%rsi), %xmm0
	movsd   16(%rsi), %xmm1
	movsd   24(%rsi), %xmm2
	mulsd   %xmm0, %xmm0
	mulsd   %xmm1, %xmm1
	addsd   %xmm1, %xmm0
	mulsd   %xmm2, %xmm2
	addsd   %xmm2, %xmm0
	movsd   -32(%rsp), %xmm1
	mulsd   %xmm1, %xmm0
	subsd   %xmm0, %xmm4
	ucomisd %xmm11, %xmm4
	jbe     .Lei
	movsd   %xmm4, %xmm5
	jmp     .Lafter_ei
.Lei:
	movsd   %xmm11, %xmm5
.Lafter_ei:
	movsd   %xmm5, 40(%rsi)

	addq    $1, %rax
	jmp     .Lloop

.Lend:
	addq    $64, %rsp
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	popq    %rbp
	ret

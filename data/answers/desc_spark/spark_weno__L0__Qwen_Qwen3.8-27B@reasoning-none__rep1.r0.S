	.text
	.globl spark_weno
	.type spark_weno, @function
spark_weno:
	pushq   %rbp
	movq    %rsp, %rbp
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	subq    $352, %rsp

	movq    %rdi, 288(%rsp)
	movq    %rsi, 296(%rsp)
	movq    %rdx, 304(%rsp)
	movsd   %xmm0, 312(%rsp)
	movsd   %xmm1, 320(%rsp)
	movq    %rcx, 328(%rsp)
	movq    %r8,  336(%rsp)

	movq    288(%rsp), %r14
	movq    296(%rsp), %r15
	movq    304(%rsp), %r12
	movq    328(%rsp), %rbx
	movq    336(%rsp), %r8

	movq    $0, %r13
	movq    %r14, %rax

.Louter:
	cmpq    %rax, %r13
	je      .Ldone

	movq    %r13, %rax
	shlq    $3, %rax
	addq    %r12, %rax
	movsd   (%rax), %xmm0

	movq    %r13, %rax
	imulq   $56, %rax
	addq    %r15, %rax
	addq    $112, %rax
	movq    %rax, 0(%rsp)

	movq    $0, %r11
	movq    $7, %rcx

.Linner:
	cmpq    %rcx, %r11
	je      .Linner_done

	movq    %r11, %rdx
	shlq    $3, %rdx
	movq    0(%rsp), %rax

	movsd   -112(%rax,%rdx), %xmm1
	movsd   -56(%rax,%rdx), %xmm2
	movsd   0(%rax,%rdx), %xmm3
	movsd   56(%rax,%rdx), %xmm4
	movsd   112(%rax,%rdx), %xmm5

	# b1
	movsd   %xmm1, %xmm9
	movsd   %xmm2, %xmm10
	movsd   $2.0, %xmm11
	mulsd   %xmm10, %xmm11
	subsd   %xmm11, %xmm9
	addsd   %xmm3, %xmm9
	movsd   %xmm9, 8(%rsp)

	movsd   %xmm1, %xmm9
	movsd   %xmm2, %xmm10
	movsd   $4.0, %xmm11
	mulsd   %xmm10, %xmm11
	subsd   %xmm11, %xmm9
	movsd   %xmm3, %xmm10
	movsd   $3.0, %xmm11
	mulsd   %xmm11, %xmm10
	addsd   %xmm10, %xmm9
	movsd   %xmm9, 16(%rsp)

	movsd   8(%rsp), %xmm9
	mulsd   %xmm9, %xmm9
	movsd   16(%rsp), %xmm10
	mulsd   %xmm10, %xmm10
	movsd   $1.0833333333333333, %xmm11
	mulsd   %xmm9, %xmm11
	movsd   $0.25, %xmm9
	mulsd   %xmm9, %xmm10
	addsd   %xmm10, %xmm11
	movsd   %xmm11, 24(%rsp)

	# b2
	movsd   %xmm2, %xmm9
	movsd   %xmm3, %xmm10
	movsd   $2.0, %xmm11
	mulsd   %xmm10, %xmm11
	subsd   %xmm11, %xmm9
	addsd   %xmm4, %xmm9
	movsd   %xmm9, 32(%rsp)

	movsd   %xmm2, %xmm9
	subsd   %xmm4, %xmm9
	movsd   %xmm9, 40(%rsp)

	movsd   32(%rsp), %xmm9
	mulsd   %xmm9, %xmm9
	movsd   40(%rsp), %xmm10
	mulsd   %xmm10, %xmm10
	movsd   $1.0833333333333333, %xmm11
	mulsd   %xmm9, %xmm11
	movsd   $0.25, %xmm9
	mulsd   %xmm9, %xmm10
	addsd   %xmm10, %xmm11
	movsd   %xmm11, 48(%rsp)

	# b3
	movsd   %xmm3, %xmm9
	movsd   %xmm4, %xmm10
	movsd   $2.0, %xmm11
	mulsd   %xmm10, %xmm11
	subsd   %xmm11, %xmm9
	addsd   %xmm5, %xmm9
	movsd   %xmm9, 56(%rsp)

	movsd   %xmm3, %xmm9
	movsd   $3.0, %xmm10
	mulsd   %xmm10, %xmm9
	movsd   %xmm4, %xmm11
	movsd   $4.0, %xmm10
	mulsd   %xmm10, %xmm11
	subsd   %xmm11, %xmm9
	addsd   %xmm5, %xmm9
	movsd   %xmm9, 64(%rsp)

	movsd   56(%rsp), %xmm9
	mulsd   %xmm9, %xmm9
	movsd   64(%rsp), %xmm10
	mulsd   %xmm10, %xmm10
	movsd   $1.0833333333333333, %xmm11
	mulsd   %xmm9, %xmm11
	movsd   $0.25, %xmm9
	mulsd   %xmm9, %xmm10
	addsd   %xmm10, %xmm11
	movsd   %xmm11, 72(%rsp)

	# tau
	movsd   24(%rsp), %xmm9
	movsd   72(%rsp), %xmm10
	subsd   %xmm10, %xmm9
	andpd   $0x8000000000000000, %xmm10
	shrd    $1, %xmm10
	xorpd   %xmm10, %xmm9
	movsd   %xmm9, 80(%rsp)

	movsd   24(%rsp), %xmm9
	movsd   $1.0e-36, %xmm10
	addsd   %xmm10, %xmm9
	movsd   80(%rsp), %xmm10
	divsd   %xmm9, %xmm10
	movsd   $1.0, %xmm9
	addsd   %xmm10, %xmm9
	movsd   %xmm9, 88(%rsp)

	movsd   48(%rsp), %xmm9
	movsd   $1.0e-36, %xmm10
	addsd   %xmm10, %xmm9
	movsd   80(%rsp), %xmm10
	divsd   %xmm9, %xmm10
	movsd   $1.0, %xmm9
	addsd   %xmm10, %xmm9
	movsd   %xmm9, 96(%rsp)

	movsd   72(%rsp), %xmm9
	movsd   $1.0e-36, %xmm10
	addsd   %xmm10, %xmm9
	movsd   80(%rsp), %xmm10
	divsd   %xmm9, %xmm10
	movsd   $1.0, %xmm9
	addsd   %xmm10, %xmm9
	movsd   %xmm9, 104(%rsp)

	# up
	movsd   88(%rsp), %xmm9
	movsd   $0.1, %xmm10
	mulsd   %xmm10, %xmm9
	movsd   %xmm9, 112(%rsp)
	movsd   96(%rsp), %xmm9
	movsd   $0.6, %xmm10
	mulsd   %xmm10, %xmm9
	movsd   %xmm9, 120(%rsp)
	movsd   104(%rsp), %xmm9
	movsd   $0.3, %xmm10
	mulsd   %xmm10, %xmm9
	movsd   %xmm9, 128(%rsp)

	movsd   112(%rsp), %xmm9
	addsd   120(%rsp), %xmm9
	addsd   128(%rsp), %xmm9
	movsd   $1.0, %xmm10
	divsd   %xmm9, %xmm10
	movsd   %xmm10, 136(%rsp)

	movsd   %xmm1, %xmm9
	movsd   $0.3333333333333333, %xmm10
	mulsd   %xmm10, %xmm9
	movsd   %xmm2, %xmm11
	movsd   $1.1666666666666666, %xmm10
	mulsd   %xmm10, %xmm11
	subsd   %xmm11, %xmm9
	movsd   %xmm3, %xmm11
	movsd   $1.8333333333333333, %xmm10
	mulsd   %xmm10, %xmm11
	addsd   %xmm11, %xmm9
	movsd   %xmm9, 144(%rsp)

	movsd   %xmm2, %xmm9
	movsd   $0.1666666666666667, %xmm10
	mulsd   %xmm10, %xmm9
	andpd   $0x8000000000000000, %xmm10
	xorpd   %xmm10, %xmm9
	movsd   %xmm3, %xmm11
	movsd   $0.8333333333333333, %xmm10
	mulsd   %xmm10, %xmm11
	addsd   %xmm11, %xmm9
	movsd   %xmm4, %xmm11
	movsd   $0.3333333333333333, %xmm10
	mulsd   %xmm10, %xmm11
	addsd   %xmm11, %xmm9
	movsd   %xmm9, 152(%rsp)

	movsd   %xmm3, %xmm9
	movsd   $0.3333333333333333, %xmm10
	mulsd   %xmm10, %xmm9
	movsd   %xmm4, %xmm11
	movsd   $0.8333333333333333, %xmm10
	mulsd   %xmm10, %xmm11
	addsd   %xmm11, %xmm9
	movsd   %xmm5, %xmm11
	movsd   $0.1666666666666667, %xmm10
	mulsd   %xmm10, %xmm11
	andpd   $0x8000000000000000, %xmm10
	xorpd   %xmm10, %xmm11
	subsd   %xmm11, %xmm9
	movsd   %xmm9, 160(%rsp)

	movsd   112(%rsp), %xmm9
	mulsd   144(%rsp), %xmm9
	movsd   120(%rsp), %xmm10
	mulsd   152(%rsp), %xmm10
	addsd   %xmm10, %xmm9
	movsd   128(%rsp), %xmm10
	mulsd   160(%rsp), %xmm10
	addsd   %xmm10, %xmm9
	movsd   136(%rsp), %xmm10
	mulsd   %xmm10, %xmm9
	movsd   %xmm9, 168(%rsp)

	movsd   %xmm0, %xmm10
	mulsd   %xmm9, %xmm10
	movsd   %xmm3, %xmm11
	subsd   %xmm0, %xmm11
	mulsd   %xmm11, %xmm10
	movsd   %xmm10, 176(%rsp)

	# um
	movsd   88(%rsp), %xmm9
	movsd   $0.3, %xmm10
	mulsd   %xmm10, %xmm9
	movsd   %xmm9, 184(%rsp)
	movsd   96(%rsp), %xmm9
	movsd   $0.6, %xmm10
	mulsd   %xmm10, %xmm9
	movsd   %xmm9, 192(%rsp)
	movsd   104(%rsp), %xmm9
	movsd   $0.1, %xmm10
	mulsd   %xmm10, %xmm9
	movsd   %xmm9, 200(%rsp)

	movsd   184(%rsp), %xmm9
	addsd   192(%rsp), %xmm9
	addsd   200(%rsp), %xmm9
	movsd   $1.0, %xmm10
	divsd   %xmm9, %xmm10
	movsd   %xmm10, 208(%rsp)

	movsd   %xmm1, %xmm9
	movsd   $0.1666666666666667, %xmm10
	mulsd   %xmm10, %xmm9
	andpd   $0x8000000000000000, %xmm10
	xorpd   %xmm10, %xmm9
	movsd   %xmm2, %xmm11
	movsd   $0.8333333333333333, %xmm10
	mulsd   %xmm10, %xmm11
	addsd   %xmm11, %xmm9
	movsd   %xmm3, %xmm11
	movsd   $0.3333333333333333, %xmm10
	mulsd   %xmm10, %xmm11
	addsd   %xmm11, %xmm9
	movsd   %xmm9, 216(%rsp)

	movsd   %xmm2, %xmm9
	movsd   $0.3333333333333333, %xmm10
	mulsd   %xmm10, %xmm9
	movsd   %xmm3, %xmm11
	movsd   $0.8333333333333333, %xmm10
	mulsd   %xmm10, %xmm11
	addsd   %xmm11, %xmm9
	movsd   %xmm4, %xmm11
	movsd   $0.1666666666666667, %xmm10
	mulsd   %xmm10, %xmm11
	andpd   $0x8000000000000000, %xmm10
	xorpd   %xmm10, %xmm11
	subsd   %xmm11, %xmm9
	movsd   %xmm9, 224(%rsp)

	movsd   %xmm3, %xmm9
	movsd   $1.8333333333333333, %xmm10
	mulsd   %xmm10, %xmm9
	movsd   %xmm4, %xmm11
	movsd   $1.1666666666666666, %xmm10
	mulsd   %xmm10, %xmm11
	subsd   %xmm11, %xmm9
	movsd   %xmm5, %xmm11
	movsd   $0.3333333333333333, %xmm10
	mulsd   %xmm10, %xmm11
	addsd   %xmm11, %xmm9
	movsd   %xmm9, 232(%rsp)

	movsd   184(%rsp), %xmm9
	mulsd   216(%rsp), %xmm9
	movsd   192(%rsp), %xmm10
	mulsd   224(%rsp), %xmm10
	addsd   %xmm10, %xmm9
	movsd   200(%rsp), %xmm10
	mulsd   232(%rsp), %xmm10
	addsd   %xmm10, %xmm9
	movsd   208(%rsp), %xmm10
	mulsd   %xmm10, %xmm9
	movsd   %xmm9, 240(%rsp)

	movsd   %xmm0, %xmm10
	mulsd   %xmm9, %xmm10
	movsd   %xmm3, %xmm11
	subsd   %xmm0, %xmm11
	mulsd   %xmm11, %xmm10
	movsd   %xmm10, 248(%rsp)

	movsd   176(%rsp), %xmm9
	subsd   %xmm3, %xmm9
	movsd   %xmm3, %xmm10
	movsd   248(%rsp), %xmm11
	subsd   %xmm11, %xmm10
	mulsd   %xmm10, %xmm9
	movsd   $0.0, %xmm10
	ucomisd %xmm10, %xmm9
	jle     .Lno_lim
	movsd   %xmm3, 176(%rsp)
	movsd   %xmm3, 248(%rsp)
.Lno_lim:

	movq    %r13, %rax
	shlq    $3, %rax
	movq    %r11, %rcx
	shlq    $3, %rcx
	addq    %rax, %rcx
	addq    %r8, %rcx
	movsd   176(%rsp), (%rcx)

	movq    %r13, %rax
	shlq    $3, %rax
	movq    %r11, %rcx
	shlq    $3, %rcx
	addq    %rax, %rcx
	addq    %rbx, %rcx
	movsd   248(%rsp), (%rcx)

	addq    $1, %r11
	jmp     .Linner

.Linner_done:
	movq    %r13, %rax
	shlq    $3, %rax
	addq    %r8, %rax
	movsd   320(%rsp), %xmm0
	movsd   312(%rsp), %xmm1
	movsd   (%rax), %xmm2
	comisd  %xmm1, %xmm2
	jge     .Ld1
	movsd   %xmm1, (%rax)
.Ld1:
	movsd   32(%rax), %xmm2
	comisd  %xmm0, %xmm2
	jge     .Ld2
	movsd   %xmm0, 32(%rax)
.Ld2:
	movq    %r13, %rax
	shlq    $3, %rax
	addq    %rbx, %rax
	movsd   (%rax), %xmm2
	comisd  %xmm1, %xmm2
	jge     .Ld3
	movsd   %xmm1, (%rax)
.Ld3:
	movsd   32(%rax), %xmm2
	comisd  %xmm0, %xmm2
	jge     .Ld4
	movsd   %xmm0, 32(%rax)
.Ld4:
	addq    $1, %r13
	jmp     .Louter

.Ldone:
	addq    $352, %rsp
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	popq    %rbp
	ret
	.size spark_weno, .-spark_weno
	.section .note.GNU-stack,"",@progbits

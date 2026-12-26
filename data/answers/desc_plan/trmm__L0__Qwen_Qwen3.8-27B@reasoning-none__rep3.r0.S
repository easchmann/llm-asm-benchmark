	.text
	.globl trmm
	.type trmm, @function

trmm:
	pushq %rbp
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %r16
	pushq %r17
	movq %rsp, %rbp

	movq %rdi, %r15
	movq %rsi, %r14
	movq %rcx, %r12
	movq %r8,  %r13

	movd %edx, %xmm0
	vmovddup %xmm0, %ymm0

	movq %r15, %r16
	shlq $3, %r16
	movq %r14, %r17
	shlq $3, %r17

	movq $0, %rax

.Louter:
	cmpq %r15, %rax
	jae .Ldone

	movq %r15, %rcx
	subq %rax, %rcx
	decq %rcx

	movq %rax, %rdx
	imulq %r14, %rdx
	shlq $3, %rdx
	leaq (%r13, %rdx), %r11

	movq %r15, %rdx
	decq %rdx
	imulq %r15, %rdx
	addq %rax, %rdx
	shlq $3, %rdx
	leaq (%r12, %rdx), %r10

	movq %r14, %rdx
	movq $0, %r9

.Ljvec:
	cmpq $0, %rdx
	je .Ljscal

	movq %r9, %r8
	shlq $3, %r8
	leaq (%r11, %r8), %r8

	vxorpd %ymm1, %ymm1, %ymm1
	movq %rcx, %r16

	movq %r15, %r17
	decq %r17
	imulq %r14, %r17
	addq %r9, %r17
	shlq $3, %r17
	leaq (%r13, %r17), %r17

.Lkloop:
	cmpq $0, %r16
	je .Lkend

	vmovsd (%r10), %xmm2
	vmovddup %xmm2, %ymm2
	vmovupd (%r17), %ymm3
	vmulpd %ymm3, %ymm2, %ymm3
	vaddpd %ymm3, %ymm1, %ymm1
	subq %r16, %r10
	subq %r16, %r17
	decq %r16
	jmp .Lkloop

.Lkend:
	vmovupd (%r8), %ymm3
	vaddpd %ymm1, %ymm3, %ymm3
	vmulpd %ymm0, %ymm3, %ymm3
	vmovupd %ymm3, (%r8)
	addq $8, %r9
	subq $8, %rdx
	jmp .Ljvec

.Ljscal:
	cmpq $0, %rdx
	je .Lnexti
	jmp .Lnexti

.Lnexti:
	incl %rax
	jmp .Louter

.Ldone:
	popl %r17
	popl %r16
	popl %r15
	popl %r14
	popl %r13
	popl %r12
	popl %rbp
	ret

	.size trmm, .-trmm

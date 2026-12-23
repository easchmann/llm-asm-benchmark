	.text
	.globl heat3d
	.type heat3d, @function

heat3d:
	pushq   %rbx
	pushq   %rbp
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	subq    $8, %rsp

	movq    %rsi, %rbx
	movq    %rdi, %rax
	salq    %rax, 1
	movq    %rax, %r8

	movq    %rbx, %r9
	salq    %r9, 3
	movq    %rbx, %r10
	imulq   %rbx, %r10
	salq    %r10, 3

	vbroadcastsd  .L0125(%rip), %ymm15

	movq    %rbx, %rax
	decq    %rax
	movq    %rax, -8(%rsp)

.Louter:
	testq   %r8, %r8
	jle     .Lfinish

	movq    $1, %r11
	movq    -8(%rsp), %r12

.Li_loop:
	movq    -8(%rsp), %r12
	cmpq    %r12, %r11
	jae     .Lhalf_done

	movq    $1, %r13

.Lj_loop:
	movq    -8(%rsp), %r12
	cmpq    %r12, %r13
	jae     .Lnext_i

	movq    %r11, %rax
	imulq   %rbx, %rax
	addq    %r13, %rax
	imulq   %r9, %rax
	leaq    (%rdx, %rax), %rax
	leaq    (%rcx, %rax), %r14

	movq    $1, %r15
	movq    -8(%rsp), %r12

.Lk_loop:
	cmpq    %r12, %r15
	jae     .Lnext_j

	leaq    (%rax, %r15, 8), %rbp

	vmovupd (%rbp), %ymm2
	vaddpd  %ymm2, %ymm2, %ymm3

	leaq    (%rbp, %r10), %r12
	vmovupd (%r12), %ymm0
	movq    %rbp, %r12
	subq    %r10, %r12
	vmovupd (%r12), %ymm1
	vsubpd  %ymm3, %ymm0, %ymm0
	vaddpd  %ymm1, %ymm0, %ymm0
	vmulpd  %ymm15, %ymm0, %ymm0
	vaddpd  %ymm0, %ymm2, %ymm2

	leaq    (%rbp, %r9), %r12
	vmovupd (%r12), %ymm0
	movq    %rbp, %r12
	subq    %r9, %r12
	vmovupd (%r12), %ymm1
	vsubpd  %ymm3, %ymm0, %ymm0
	vaddpd  %ymm1, %ymm0, %ymm0
	vmulpd  %ymm15, %ymm0, %ymm0
	vaddpd  %ymm0, %ymm2, %ymm2

	leaq    8(%rbp), %r12
	vmovupd (%r12), %ymm0
	leaq    -8(%rbp), %r12
	vmovupd (%r12), %ymm1
	vsubpd  %ymm3, %ymm0, %ymm0
	vaddpd  %ymm1, %ymm0, %ymm0
	vmulpd  %ymm15, %ymm0, %ymm0
	vaddpd  %ymm0, %ymm2, %ymm2

	leaq    (%r14, %r15, 8), %r12
	vmovupd %ymm2, (%r12)

	addq    $1, %r15
	jmp     .Lk_loop

.Lnext_j:
	addq    $1, %r13
	jmp     .Lj_loop

.Lnext_i:
	addq    $1, %r11
	jmp     .Li_loop

.Lhalf_done:
	decq    %r8
	xchgl   %edx, %ecx
	jmp     .Louter

.Lfinish:
	vzeroupper
	addq    $8, %rsp
	popl    %r15
	popl    %r14
	popl    %r13
	popl    %r12
	popl    %rbp
	popl    %rbx
	ret

	.section .rodata
.L0125:
	.quad   0x3FC3333333333333
	.text

	.size heat3d, .-heat3d

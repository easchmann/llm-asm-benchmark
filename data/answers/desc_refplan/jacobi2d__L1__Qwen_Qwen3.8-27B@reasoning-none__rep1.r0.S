	.text
	.globl jacobi2d
	.p2align 4
jacobi2d:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r13
	movq	%rsi, %r14
	movq	%rdx, %rbx
	movq	%rcx, %r12

	movq	%r14, %r15
	shlq	$3, %r15
	leaq	-2(%r14), %r9

	vbroadcastsd	.LLC0(%rip), %ymm15

	movq	%r13, %rdi
	sall	$1, %edi
	jbe	.Ldone
	movq	%rbx, %rdx
	movq	%r12, %rcx

.Lhalf:
	movq	$1, %r10

.Lrow:
	movq	%r10, %rax
	mulq	%r15
	addq	%rdx, %rax
	movq	%rax, %r11

	movq	$1, %r8

.Lvec:
	movq	%r8, %rax
	addq	$3, %rax
	cmpq	%r9, %rax
	jg	.Lscl
	shlq	$3, %r8
	leaq	(%r11,%r8,1), %rax
	vmovupd	(%rax), %ymm0
	leaq	-8(%rax), %rax
	vmovupd	(%rax), %ymm1
	leaq	16(%rax), %rax
	vmovupd	(%rax), %ymm2
	movq	%r15, %rbx
	addq	%r11, %rbx
	addq	%r8, %rbx
	vmovupd	(%rbx), %ymm3
	movq	%r15, %rbx
	subq	%r11, %rbx
	subq	%r15, %rbx
	addq	%r8, %rbx
	vmovupd	(%rbx), %ymm4
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm0, %ymm0
	vaddpd	%ymm4, %ymm0, %ymm0
	vmulpd	%ymm15, %ymm0, %ymm0
	movq	%r10, %rax
	mulq	%r15
	addq	%rcx, %rax
	addq	%r8, %rax
	vmovupd	%ymm0, (%rax)
	addq	$4, %r8
	jmp	.Lvec

.Lscl:
	movq	%r8, %rax
	cmpq	%r9, %rax
	jg	.Lnext_row

.Lscl_it:
	movq	%rax, %rbx
	shlq	$3, %rbx
	leaq	(%r11,%rbx,1), %rax
	movsd	(%rax), %xmm0
	leaq	-8(%rax), %rax
	movsd	(%rax), %xmm1
	leaq	16(%rax), %rax
	movsd	(%rax), %xmm2
	movq	%r15, %rbx
	addq	%r11, %rbx
	addq	%rax, %rbx
	subq	$16, %rbx
	movsd	(%rbx), %xmm3
	movq	%r15, %rbx
	subq	%r11, %rbx
	addq	%r15, %rbx
	addq	%rax, %rbx
	subq	$16, %rbx
	movsd	(%rbx), %xmm4
	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0
	addsd	%xmm3, %xmm0
	addsd	%xmm4, %xmm0
	mulsd	.LLC0(%rip), %xmm0
	movq	%r10, %rbx
	mulq	%r15
	addq	%rcx, %rbx
	addq	%rax, %rbx
	subq	$16, %rbx
	movsd	%xmm0, (%rbx)
	addq	$1, %rax
	cmpq	%r9, %rax
	jle	.Lscl_it

.Lnext_row:
	addq	$1, %r10
	cmpq	%r9, %r10
	jle	.Lrow

	xchgq	%rdx, %rcx
	decq	%rdi
	jg	.Lhalf

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	vzeroupper
	ret

	.section .rodata
	.p2align 3
.LLC0:
	.long	0x3E4CCCCD, 0x3E4CCCCD
	.text

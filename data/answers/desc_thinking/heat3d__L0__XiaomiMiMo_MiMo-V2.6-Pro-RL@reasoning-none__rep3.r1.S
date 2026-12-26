	.text
	.globl	heat3d
	.type	heat3d, @function
heat3d:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r8		# tsteps
	movq	%rsi, %r9		# n
	movq	%rdx, %r10		# A
	movq	%rcx, %r11		# B

	testq	%r8, %r8
	jle	.Ldone

	movq	%r9, %rbx
	subq	$1, %rbx
	xorq	%r12, %r12
.Ltloop:
	cmpq	%r12, %r8
	jle	.Ldone
	movq	%r10, %rdi
	movq	%r11, %rsi
	call	.Lpass
	movq	%r11, %rdi
	movq	%r10, %rsi
	call	.Lpass
	incq	%r12
	jmp	.Ltloop

.Lpass:
	movq	$1, %r13
.Li:
	cmpq	%r13, %rbx
	jle	.Lpdone
	movq	$1, %r14
.Lj:
	cmpq	%r14, %rbx
	jle	.Li_next
	movq	$1, %r15
.Lk:
	cmpq	%r15, %rbx
	jle	.Lj_next

	movq	%r13, %rax
	imulq	%r9, %rax
	addq	%r14, %rax
	imulq	%r9, %rax
	addq	%r15, %rax

	leaq	(%rdi,%rax,8), %rbp
	leaq	(%rsi,%rax,8), %rcx

	movsd	(%rbp), %xmm0

	movsd	%xmm0, %xmm1
	addsd	%xmm0, %xmm1		# 2*center

	movsd	-8(%rbp), %xmm2
	subsd	%xmm1, %xmm2
	addsd	8(%rbp), %xmm2
	mulsd	.Lc125(%rip), %xmm2

	movsd	-8(%rbp,%r9,8), %xmm3
	subsd	%xmm1, %xmm3
	addsd	8(%rbp,%r9,8), %xmm3
	mulsd	.Lc125(%rip), %xmm3

	movq	%r9, %rdx
	imulq	%r9, %rdx
	movsd	-8(%rbp,%rdx,8), %xmm4
	subsd	%xmm1, %xmm4
	addsd	8(%rbp,%rdx,8), %xmm4
	mulsd	.Lc125(%rip), %xmm4

	addsd	%xmm3, %xmm2
	addsd	%xmm4, %xmm2
	addsd	%xmm0, %xmm2

	movsd	%xmm2, (%rcx)

	incq	%r15
	jmp	.Lk
.Lj_next:
	incq	%r14
	jmp	.Lj
.Li_next:
	incq	%r13
	jmp	.Li
.Lpdone:
	ret

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	heat3d, .-heat3d

	.section .rodata
	.align 8
.Lc125:
	.double 0.125

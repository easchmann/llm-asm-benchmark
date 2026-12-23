	.section .rodata
	.p2align 3
.Lc0125:
	.long	0x3F200000
	.long	0x00000000

	.text
	.globl heat3d
	.type heat3d, @function
	.p2align 4

heat3d:
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbx
	pushq	%r11
	pushq	%r10

	movq	%rdi, %r12
	movq	%rsi, %r13
	movq	%rdx, %r14
	movq	%rcx, %r15

	movq	%r13, %r11
	subq	$2, %r11
	cmpq	$1, %r11
	jb	.Lret

	movsd	.Lc0125, %xmm0

	movq	%r12, %r10
	jmp	.Lt_check

.Lt_check:
	testq	%r10, %r10
	jle	.Lret
	decq	%r10

	movq	%r14, %r9
	movq	%r15, %r8

	movq	%r11, %r10
	jmp	.Lhs1_i

.Lhs1_i:
	testq	%r10, %r10
	jle	.Lhs1_done
	decq	%r10
	addq	$1, %r10

	movq	%r10, %rax
	imulq	%r13, %rax

	movq	%r11, %rcx
	jmp	.Lhs1_j

.Lhs1_j:
	testq	%rcx, %rcx
	jle	.Lhs1_i
	decq	%rcx
	addq	$1, %rcx

	movq	%rax, %rdx
	addq	%rcx, %rdx
	imulq	%r13, %rdx

	movq	%r11, %rsi
	jmp	.Lhs1_k

.Lhs1_k:
	testq	%rsi, %rsi
	jle	.Lhs1_j
	decq	%rsi
	addq	$1, %rsi

	leaq	(%rdx, %rsi), %rax
	leaq	(%r9, %rax, 8), %rbx
	leaq	(%r8, %rax, 8), %rdi

	movq	%r13, %rax
	shlq	$3, %rax
	movq	%rax, %r10
	movq	%r10, %rax
	imulq	%r13, %rax
	movq	%rax, %rcx

	movsd	(%rbx), %xmm1
	movsd	8(%rbx), %xmm2
	movsd	-8(%rbx), %xmm3
	leaq	(%rbx, %r10), %rdx
	movsd	(%rdx), %xmm4
	leaq	(%rbx, %r10), %rdx
	negq	%rdx
	addq	%rbx, %rdx
	movsd	(%rdx), %xmm5
	leaq	(%rbx, %rcx), %rdx
	movsd	(%rdx), %xmm6
	leaq	(%rbx, %rcx), %rdx
	negq	%rdx
	addq	%rbx, %rdx
	movsd	(%rdx), %xmm7

	movsd	%xmm1, %xmm10
	addsd	%xmm1, %xmm10
	addsd	%xmm3, %xmm2
	subsd	%xmm10, %xmm2
	addsd	%xmm5, %xmm4
	subsd	%xmm10, %xmm4
	addsd	%xmm7, %xmm6
	subsd	%xmm10, %xmm6
	addsd	%xmm4, %xmm2
	addsd	%xmm6, %xmm2
	mulsd	%xmm0, %xmm2
	addsd	%xmm1, %xmm2
	movsd	%xmm2, (%rdi)

	jmp	.Lhs1_k

.Lhs1_done:

	movq	%r15, %r9
	movq	%r14, %r8

	movq	%r11, %r10
	jmp	.Lhs2_i

.Lhs2_i:
	testq	%r10, %r10
	jle	.Lhs2_done
	decq	%r10
	addq	$1, %r10

	movq	%r10, %rax
	imulq	%r13, %rax

	movq	%r11, %rcx
	jmp	.Lhs2_j

.Lhs2_j:
	testq	%rcx, %rcx
	jle	.Lhs2_i
	decq	%rcx
	addq	$1, %rcx

	movq	%rax, %rdx
	addq	%rcx, %rdx
	imulq	%r13, %rdx

	movq	%r11, %rsi
	jmp	.Lhs2_k

.Lhs2_k:
	testq	%rsi, %rsi
	jle	.Lhs2_j
	decq	%rsi
	addq	$1, %rsi

	leaq	(%rdx, %rsi), %rax
	leaq	(%r9, %rax, 8), %rbx
	leaq	(%r8, %rax, 8), %rdi

	movq	%r13, %rax
	shlq	$3, %rax
	movq	%rax, %r10
	movq	%r10, %rax
	imulq	%r13, %rax
	movq	%rax, %rcx

	movsd	(%rbx), %xmm1
	movsd	8(%rbx), %xmm2
	movsd	-8(%rbx), %xmm3
	leaq	(%rbx, %r10), %rdx
	movsd	(%rdx), %xmm4
	leaq	(%rbx, %r10), %rdx
	negq	%rdx
	addq	%rbx, %rdx
	movsd	(%rdx), %xmm5
	leaq	(%rbx, %rcx), %rdx
	movsd	(%rdx), %xmm6
	leaq	(%rbx, %rcx), %rdx
	negq	%rdx
	addq	%rbx, %rdx
	movsd	(%rdx), %xmm7

	movsd	%xmm1, %xmm10
	addsd	%xmm1, %xmm10
	addsd	%xmm3, %xmm2
	subsd	%xmm10, %xmm2
	addsd	%xmm5, %xmm4
	subsd	%xmm10, %xmm4
	addsd	%xmm7, %xmm6
	subsd	%xmm10, %xmm6
	addsd	%xmm4, %xmm2
	addsd	%xmm6, %xmm2
	mulsd	%xmm0, %xmm2
	addsd	%xmm1, %xmm2
	movsd	%xmm2, (%rdi)

	jmp	.Lhs2_k

.Lhs2_done:
	jmp	.Lt_check

.Lret:
	popq	%r10
	popq	%r11
	popq	%rbx
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	ret

	.size heat3d, .-heat3d

	.file	"jacobi1d.c"
	.text
	.p2align 4, 15
	.globl	jacobi1d
	.type	jacobi1d, @function
jacobi1d:
	endbr64
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$8, %rsp

	movq	%rdx, %r15
	movq	%rcx, %r14
	movq	%rdi, %r13

	cmpq	$1, %r13
	jl	.done
	cmpq	$3, %rsi
	jl	.done

	movq	%rsi, %r12

	movsd	.LC0(%rip), %xmm8   # 0.5
	movsd	.LC1(%rip), %xmm9   # 0.25

	movq	%r12, %r11
	subq	$2, %r11

.outer:
	leaq	8(%r15), %rsi
	leaq	8(%r14), %rdi
	movq	%r11, %rcx
	xorq	%rdx, %rdx
.scalar1:
	movsd	-8(%rsi,%rdx,8), %xmm0
	addsd	8(%rsi,%rdx,8), %xmm0
	mulsd	%xmm9, %xmm0
	movsd	(%rsi,%rdx,8), %xmm2
	mulsd	%xmm8, %xmm2
	addsd	%xmm2, %xmm0
	movsd	%xmm0, (%rdi,%rdx,8)
	incq	%rdx
	cmpq	%rdx, %rcx
	jg	.scalar1

	xchgq	%r15, %r14
	leaq	8(%r15), %rsi
	leaq	8(%r14), %rdi
	xorq	%rdx, %rdx
.scalar2:
	movsd	-8(%rsi,%rdx,8), %xmm0
	addsd	8(%rsi,%rdx,8), %xmm0
	mulsd	%xmm9, %xmm0
	movsd	(%rsi,%rdx,8), %xmm2
	mulsd	%xmm8, %xmm2
	addsd	%xmm2, %xmm0
	movsd	%xmm0, (%rdi,%rdx,8)
	incq	%rdx
	cmpq	%rdx, %r11
	jg	.scalar2

	xchgq	%r15, %r14
	decq	%r13
	jnz	.outer

.done:
	addq	$8, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	jacobi1d, .-jacobi1d

	.section	.rodata
	.align 8
.LC0:
	.long	0
	.long	1071644672
.LC1:
	.long	0
	.long	1070596096

	.section	.note.GNU-stack,"",@progbits

	.text
	.globl jacobi2d
	.type	jacobi2d, @function

	.section .rodata
	.align 16
	.Lc02:
		.long	0x9999999A
		.long	0x3FC9

	.section .text

jacobi2d:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rsi, %r11
	movq	%rdx, %r8
	movq	%rcx, %r9
	movq	%r11, %rbx
	subq	$2, %rbx
	movl	$0, %r10d

	vbroadcastsd	.Lc02(%rip), %ymm5
	movdqu	.Lc02(%rip), %xmm5

	movq	%r11, %r14
	shlq	$3, %r14

.Ltime:
	cmpq	%r10, %rdi
	jge	.Lend

	cmpq	$0, %rbx
	jle	.Ltinc

	# B <- A update
	movq	%r8, %r12
	addq	%r14, %r12
	addq	$8, %r12
	movq	%r8, %r13
	addq	$8, %r13
	movq	%r8, %r15
	addq	%r14, %r15
	addq	%r14, %r15
	addq	$8, %r15
	movq	%r9, %rax
	addq	%r14, %rax
	addq	$8, %rax

	movl	$0, %ecx
.Lir1:
	movl	$0, %esi
.Liv1:
	cmpl	$4, %esi
	cmpl	%ebx, %esi
	movl	%esi, %edx
	addl	$4, %edx
	cmpl	%ebx, %edx
	jg	.Lis1
	movl	%esi, %r13d
	sall	$3, %esi
	vmovups	(%r12, %rsi), %ymm0
	vmovups	-8(%r12, %rsi), %ymm1
	vmovups	8(%r12, %rsi), %ymm2
	vmovups	(%r15, %rsi), %ymm3
	vmovups	(%r13, %rsi), %ymm4
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm0, %ymm0
	vaddpd	%ymm4, %ymm0, %ymm0
	vmulpd	%ymm5, %ymm0, %ymm0
	vmovups	%ymm0, (%rax, %rsi)
	movl	%r13d, %esi
	addl	$4, %esi
	cmpl	%ebx, %esi
	jle	.Liv1
	jmp	.Lir1next
.Lis1:
	movl	$0, %edx
	movl	%esi, %r13d
	.Lis1loop:
	cmpl	%ebx, %esi
	jge	.Lir1next
	movl	%esi, %r12d
	sall	$3, %r12d
	movsd	(%r15, %r12), %xmm0
	movsd	-8(%r15, %r12), %xmm1
	movsd	8(%r15, %r12), %xmm2
	movsd	(%r13, %r12), %xmm3
	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0
	addsd	%xmm3, %xmm0
	mulsd	%xmm5, %xmm0
	movsd	%xmm0, (%rax, %r12)
	incl	%esi
	jmp	.Lis1loop
.Lir1next:
	addq	%r14, %r12
	addq	%r14, %r13
	addq	%r14, %r15
	addq	%r14, %rax
	incl	%ecx
	cmpl	%ebx, %ecx
	jl	.Lir1

.Ltinc:
	cmpq	$0, %rbx
	jle	.Ltinc2
	movq	%r9, %r12
	addq	%r14, %r12
	addq	$8, %r12
	movq	%r9, %r13
	addq	$8, %r13
	movq	%r9, %r15
	addq	%r14, %r15
	addq	%r14, %r15
	addq	$8, %r15
	movq	%r8, %rax
	addq	%r14, %rax
	addq	$8, %rax
	movl	$0, %ecx
.Lir2:
	movl	$0, %esi
.Liv2:
	cmpl	$4, %esi
	cmpl	%ebx, %esi
	movl	%esi, %edx
	addl	$4, %edx
	cmpl	%ebx, %edx
	jg	.Lis2
	movl	%esi, %r13d
	sall	$3, %esi
	vmovups	(%r12, %rsi), %ymm0
	vmovups	-8(%r12, %rsi), %ymm1
	vmovups	8(%r12, %rsi), %ymm2
	vmovups	(%r15, %rsi), %ymm3
	vmovups	(%r13, %rsi), %ymm4
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm0, %ymm0
	vaddpd	%ymm4, %ymm0, %ymm0
	vmulpd	%ymm5, %ymm0, %ymm0
	vmovups	%ymm0, (%rax, %rsi)
	movl	%r13d, %esi
	addl	$4, %esi
	cmpl	%ebx, %esi
	jle	.Liv2
	jmp	.Lir2next
.Lis2:
	movl	%esi, %r13d
	.Lis2loop:
	cmpl	%ebx, %esi
	jge	.Lir2next
	movl	%esi, %r12d
	sall	$3, %r12d
	movsd	(%r15, %r12), %xmm0
	movsd	-8(%r15, %r12), %xmm1
	movsd	8(%r15, %r12), %xmm2
	movsd	(%r13, %r12), %xmm3
	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0
	addsd	%xmm3, %xmm0
	mulsd	%xmm5, %xmm0
	movsd	%xmm0, (%rax, %r12)
	incl	%esi
	jmp	.Lis2loop
.Lir2next:
	addq	%r14, %r12
	addq	%r14, %r13
	addq	%r14, %r15
	addq	%r14, %rax
	incl	%ecx
	cmpl	%ebx, %ecx
	jl	.Lir2

.Ltinc2:
	incl	%r10d
	jmp	.Ltime

.Lend:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	jacobi2d, .-jacobi2d

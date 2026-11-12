	.file	"hand_fft.c"
	.text
	.globl	fft
	.type	fft, @function
fft:
	pushq	%r13
	pushq	%r12
	pushq	%rbp
	pushq	%rbx
	movq	%rdi, %r8
	movq	%rsi, %rbp
	movq	%rdx, %r10
	movq	%rcx, %r13
	cmpq	$1, %rdi
	jle	.L2
	movl	$0, %edi
	movl	$1, %edx
	.p2align 4
.L3:
	addq	$1, %rdi
	movl	%edi, %r9d
	shlx	%rdi, %rdx, %rax
	cmpq	%r8, %rax
	jl	.L3
.L4:
	movl	$0, %r11d
	subl	$1, %r9d
	jmp	.L6
.L2:
	testq	%rdi, %rdi
	jg	.L23
.L1:
	popq	%rbx
	popq	%rbp
	popq	%r12
	popq	%r13
	ret
.L23:
	movl	$0, %edi
	movl	$0, %r9d
	jmp	.L4
	.p2align 5
.L7:
	sarx	%rdx, %r11, %rax
	andl	$1, %eax
	movl	%r9d, %esi
	subl	%edx, %esi
	shlx	%rsi, %rax, %rax
	orq	%rax, %rcx
	addq	$1, %rdx
	cmpq	%rdi, %rdx
	jne	.L7
.L9:
	salq	$4, %rcx
	vmovsd	(%r10), %xmm0
	vmovsd	%xmm0, 0(%r13,%rcx)
	vmovsd	8(%r10), %xmm0
	vmovsd	%xmm0, 8(%r13,%rcx)
	addq	$1, %r11
	addq	$16, %r10
	cmpq	%r11, %r8
	je	.L8
.L6:
	movl	$0, %edx
	movl	$0, %ecx
	testq	%rdi, %rdi
	jg	.L7
	jmp	.L9
.L8:
	cmpq	$1, %r11
	jle	.L1
	movl	$2, %r10d
	jmp	.L15
.L13:
	movq	%rbp, %rcx
	leaq	(%r8,%r12), %rdx
	movq	%r8, %rax
	movl	$0, %esi
.L11:
	vmovsd	(%rcx), %xmm4
	vmovsd	8(%rcx), %xmm3
	vmovsd	(%rdx), %xmm2
	vmovsd	8(%rdx), %xmm0
	vmulsd	%xmm4, %xmm2, %xmm1
	vmulsd	%xmm3, %xmm0, %xmm5
	vsubsd	%xmm5, %xmm1, %xmm1
	vmulsd	%xmm4, %xmm0, %xmm0
	vmulsd	%xmm3, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	vmovsd	(%rax), %xmm2
	vsubsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%rdx)
	vmovsd	8(%rax), %xmm2
	vsubsd	%xmm0, %xmm2, %xmm2
	vmovsd	%xmm2, 8(%rdx)
	vaddsd	(%rax), %xmm1, %xmm1
	vmovsd	%xmm1, (%rax)
	vaddsd	8(%rax), %xmm0, %xmm0
	vmovsd	%xmm0, 8(%rax)
	addq	$1, %rsi
	addq	$16, %rcx
	addq	$16, %rdx
	addq	$16, %rax
	cmpq	%rsi, %rdi
	jg	.L11
.L14:
	addq	%r10, %r9
	addq	%rbx, %r8
	cmpq	%r11, %r9
	jge	.L12
.L10:
	cmpq	$1, %r10
	jg	.L13
	jmp	.L14
.L12:
	addq	%r10, %r10
	cmpq	%r11, %r10
	jg	.L1
.L15:
	movq	%r10, %rdi
	sarq	%rdi
	movq	%r10, %rbx
	salq	$4, %rbx
	movq	%r13, %r8
	leaq	0(,%r10,8), %r12
	movl	$0, %r9d
	jmp	.L10
	.size	fft, .-fft
	.ident	"GCC: (GNU) 14.3.1 20250617 (Red Hat 14.3.1-2)"
	.section	.note.GNU-stack,"",@progbits

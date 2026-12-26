# mutant (held-out class "larger sizes"): the bit reversal uses a 1024-entry table, so only the low 10 bits are
# reversed correctly
	.file	"bitrev_10_bits.c"
	.text
	.p2align 4
	.globl	fft
	.type	fft, @function
fft:
	pushq	%r14
	movq	%rdx, %r11
	pushq	%r13
	pushq	%r12
	movq	%rcx, %r12
	pushq	%rbp
	movq	%rsi, %rbp
	pushq	%rbx
	cmpq	$1, %rdi
	jle	.L2
	xorl	%r8d, %r8d
	movl	$1, %edx
	.p2align 4
	.p2align 4
	.p2align 3
.L3:
	addq	$1, %r8
	movl	%r8d, %r9d
	shlx	%r8, %rdx, %rax
	cmpq	%rdi, %rax
	jl	.L3
.L4:
	xorl	%r10d, %r10d
	subl	$1, %r9d
	.p2align 4
	.p2align 3
.L6:
	xorl	%ecx, %ecx
	xorl	%eax, %eax
	testq	%r8, %r8
	jne	.L7
	jmp	.L36
	.p2align 5
	.p2align 4,,10
	.p2align 3
.L37:
	cmpq	$10, %rax
	je	.L18
.L7:
	movl	%r9d, %esi
	sarx	%rax, %r10, %rdx
	andl	$1, %edx
	subl	%eax, %esi
	addq	$1, %rax
	shlx	%rsi, %rdx, %rdx
	orq	%rdx, %rcx
	cmpq	%r8, %rax
	jl	.L37
.L18:
	salq	$4, %rcx
	leaq	(%r12,%rcx), %rax
	addq	$8, %rcx
.L11:
	vmovsd	(%r11), %xmm0
	addq	$1, %r10
	addq	$16, %r11
	vmovsd	%xmm0, (%rax)
	vmovsd	-8(%r11), %xmm0
	vmovsd	%xmm0, (%r12,%rcx)
	cmpq	%r10, %rdi
	jne	.L6
	cmpq	$1, %r10
	je	.L33
	movl	$2, %r11d
	.p2align 4
	.p2align 3
.L17:
	movq	%r10, %rax
	movq	%r11, %r8
	movq	%r11, %rbx
	movq	%r12, %r9
	cqto
	sarq	%r8
	leaq	0(,%r11,8), %r14
	xorl	%r13d, %r13d
	idivq	%r11
	salq	$4, %rbx
	salq	$4, %rax
.L12:
	cmpq	$1, %r11
	jg	.L14
	addq	%r11, %r13
	addq	%rbx, %r9
	cmpq	%r10, %r13
	jl	.L12
	.p2align 4
	.p2align 3
.L15:
	addq	%r11, %r11
	cmpq	%r10, %r11
	jle	.L17
.L33:
	popq	%rbx
	popq	%rbp
	popq	%r12
	popq	%r13
	popq	%r14
	ret
	.p2align 4,,10
	.p2align 3
.L38:
	addq	%r11, %r13
	addq	%rbx, %r9
	cmpq	%r13, %r10
	jle	.L15
.L14:
	movq	%rbp, %rdi
	leaq	(%r14,%r9), %rcx
	movq	%r9, %rdx
	xorl	%esi, %esi
	.p2align 4
	.p2align 3
.L13:
	vmovupd	(%rdi), %xmm1
	vmovupd	(%rcx), %xmm0
	addq	$1, %rsi
	addq	%rax, %rdi
	addq	$16, %rcx
	addq	$16, %rdx
	vpermilpd	$0, %xmm1, %xmm2
	vpermilpd	$1, %xmm0, %xmm3
	vpermilpd	$3, %xmm1, %xmm1
	vmulpd	%xmm3, %xmm1, %xmm1
	vfmaddsub132pd	%xmm2, %xmm1, %xmm0
	vmovsd	-16(%rdx), %xmm1
	vsubsd	%xmm0, %xmm1, %xmm1
	vunpckhpd	%xmm0, %xmm0, %xmm2
	vmovsd	%xmm1, -16(%rcx)
	vmovsd	-8(%rdx), %xmm1
	vsubsd	%xmm2, %xmm1, %xmm1
	vmovsd	%xmm1, -8(%rcx)
	vaddpd	-16(%rdx), %xmm0, %xmm0
	vmovupd	%xmm0, -16(%rdx)
	cmpq	%rsi, %r8
	jg	.L13
	jmp	.L38
.L36:
	movq	%r12, %rax
	movl	$8, %ecx
	jmp	.L11
.L2:
	jne	.L33
	xorl	%r8d, %r8d
	xorl	%r9d, %r9d
	jmp	.L4
	.size	fft, .-fft
	.ident	"GCC: (GNU) 14.3.1 20250617 (Red Hat 14.3.1-2)"
	.section	.note.GNU-stack,"",@progbits

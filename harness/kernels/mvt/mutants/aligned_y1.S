# mutant (held-out class "alignment"): AVX2 x1 loop with aligned loads of y_1 (vmovapd)
	.file	"aligned_y1.c"
	.text
	.p2align 4
	.globl	mvt
	.type	mvt, @function
mvt:
	movq	%rdi, %r10
	testq	%rdi, %rdi
	jle	.L23
	pushq	%rbp
	leaq	-4(%r10), %rax
	movq	%rdx, %rdi
	movq	%rsi, %r11
	movq	%rax, %rdx
	andq	$-4, %rax
	shrq	$2, %rdx
	movq	%rsp, %rbp
	salq	$5, %rdx
	pushq	%r14
	pushq	%r13
	leaq	4(%rax), %r13
	xorl	%eax, %eax
	cmpq	$3, %r10
	pushq	%r12
	cmovle	%rax, %r13
	movq	%r9, %r12
	pushq	%rbx
	movq	%rcx, %rbx
	leaq	0(,%r10,8), %rcx
	leaq	(%rsi,%rcx), %r14
	leaq	32(%rbx,%rdx), %rsi
	.p2align 4
	.p2align 3
.L7:
	movq	%r9, %rdx
	movq	%rbx, %rax
	vxorpd	%xmm0, %xmm0, %xmm0
	cmpq	$3, %r10
	jle	.L24
	.p2align 4
	.p2align 3
.L4:
#APP
# 7 "mvt/aligned_y1.c" 1
	vmovapd (%rax), %ymm1
# 0 "" 2
#NO_APP
	addq	$32, %rax
	vfmadd231pd	(%rdx), %ymm1, %ymm0
	addq	$32, %rdx
	cmpq	%rax, %rsi
	jne	.L4
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm0, %xmm1, %xmm1
	vextractf128	$0x1, %ymm0, %xmm0
	vaddsd	%xmm0, %xmm1, %xmm1
	vunpckhpd	%xmm0, %xmm0, %xmm0
	vaddsd	%xmm0, %xmm1, %xmm0
	cmpq	%r13, %r10
	jle	.L5
.L9:
	movq	%r13, %rax
.L6:
	vmovsd	(%r9,%rax,8), %xmm1
	vmulsd	(%rbx,%rax,8), %xmm1, %xmm1
	addq	$1, %rax
	vaddsd	%xmm1, %xmm0, %xmm0
	cmpq	%rax, %r10
	jne	.L6
.L5:
	vaddsd	(%r11), %xmm0, %xmm0
	addq	$8, %r11
	addq	%rcx, %r9
	vmovsd	%xmm0, -8(%r11)
	cmpq	%r14, %r11
	jne	.L7
	leaq	(%r8,%rcx), %rsi
	xorl	%r9d, %r9d
	.p2align 4
	.p2align 3
.L8:
	vmovsd	(%rdi), %xmm1
	movq	%r8, %rax
	movq	%r12, %rdx
	.p2align 5
	.p2align 4
	.p2align 3
.L10:
	vmovsd	(%rdx), %xmm0
	vmulsd	(%rax), %xmm0, %xmm0
	addq	$8, %rax
	addq	%rcx, %rdx
	vaddsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rdi)
	cmpq	%rax, %rsi
	jne	.L10
	addq	$1, %r9
	addq	$8, %rdi
	addq	$8, %r12
	cmpq	%r9, %r10
	jne	.L8
	vzeroupper
	popq	%rbx
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%rbp
	ret
	.p2align 4,,10
	.p2align 3
.L24:
	vxorpd	%xmm0, %xmm0, %xmm0
	jmp	.L9
.L23:
	ret
	.size	mvt, .-mvt
	.ident	"GCC: (GNU) 14.3.1 20250617 (Red Hat 14.3.1-2)"
	.section	.note.GNU-stack,"",@progbits

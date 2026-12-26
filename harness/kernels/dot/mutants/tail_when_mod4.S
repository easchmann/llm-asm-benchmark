# mutant (held-out class "n mod 4 = 0"): when n is a multiple of 4, the scalar tail loop runs over 4 elements
# past the end (reads beyond the arrays and adds them)
	.file	"tail_when_mod4.c"
	.text
	.p2align 4
	.globl	dot
	.type	dot, @function
dot:
	cmpq	$3, %rdi
	jle	.L7
	leaq	-4(%rdi), %rax
	xorl	%ecx, %ecx
	vxorpd	%xmm0, %xmm0, %xmm0
	andq	$-4, %rax
	addq	$4, %rax
	.p2align 5
	.p2align 4
	.p2align 3
.L3:
	vmovupd	(%rsi,%rcx,8), %ymm3
	vfmadd231pd	(%rdx,%rcx,8), %ymm3, %ymm0
	addq	$4, %rcx
	cmpq	%rax, %rcx
	jne	.L3
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm0, %xmm1, %xmm1
	vextractf128	$0x1, %ymm0, %xmm0
	vaddsd	%xmm0, %xmm1, %xmm1
	vunpckhpd	%xmm0, %xmm0, %xmm0
	vaddsd	%xmm0, %xmm1, %xmm1
	vzeroupper
.L2:
	leaq	4(%rdi), %rcx
	testb	$3, %dil
	cmove	%rcx, %rdi
	cmpq	%rax, %rdi
	jle	.L1
	.p2align 5
	.p2align 4
	.p2align 3
.L6:
	vmovsd	(%rsi,%rax,8), %xmm0
	vmulsd	(%rdx,%rax,8), %xmm0, %xmm0
	addq	$1, %rax
	vaddsd	%xmm0, %xmm1, %xmm1
	cmpq	%rax, %rdi
	jne	.L6
.L1:
	vmovapd	%xmm1, %xmm0
	ret
	.p2align 4,,10
	.p2align 3
.L7:
	vxorpd	%xmm1, %xmm1, %xmm1
	xorl	%eax, %eax
	jmp	.L2
	.size	dot, .-dot
	.ident	"GCC: (GNU) 14.3.1 20250617 (Red Hat 14.3.1-2)"
	.section	.note.GNU-stack,"",@progbits

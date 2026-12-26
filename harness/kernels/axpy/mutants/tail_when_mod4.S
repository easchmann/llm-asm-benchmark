# mutant (held-out class "n mod 4 = 0"): AVX2 loop plus scalar tail; when n is a multiple of 4 the tail runs over
# 4 elements past the end (reads and writes beyond both arrays)
	.file	"tail_when_mod4.c"
	.text
	.p2align 4
	.globl	axpy
	.type	axpy, @function
axpy:
	vbroadcastsd	%xmm0, %ymm2
	cmpq	$3, %rdi
	jle	.L7
	leaq	-4(%rdi), %rax
	xorl	%ecx, %ecx
	andq	$-4, %rax
	addq	$4, %rax
	.p2align 5
	.p2align 4
	.p2align 3
.L3:
	vmovupd	(%rsi,%rcx,8), %ymm1
	vfmadd213pd	(%rdx,%rcx,8), %ymm2, %ymm1
	vmovupd	%ymm1, (%rdx,%rcx,8)
	addq	$4, %rcx
	cmpq	%rax, %rcx
	jne	.L3
.L2:
	leaq	4(%rdi), %rcx
	testb	$3, %dil
	cmove	%rcx, %rdi
	cmpq	%rax, %rdi
	jle	.L10
	.p2align 5
	.p2align 4
	.p2align 3
.L6:
	vmovsd	(%rsi,%rax,8), %xmm1
	vfmadd213sd	(%rdx,%rax,8), %xmm0, %xmm1
	vmovsd	%xmm1, (%rdx,%rax,8)
	addq	$1, %rax
	cmpq	%rax, %rdi
	jne	.L6
.L10:
	vzeroupper
	ret
	.p2align 4,,10
	.p2align 3
.L7:
	xorl	%eax, %eax
	jmp	.L2
	.size	axpy, .-axpy
	.ident	"GCC: (GNU) 14.3.1 20250617 (Red Hat 14.3.1-2)"
	.section	.note.GNU-stack,"",@progbits

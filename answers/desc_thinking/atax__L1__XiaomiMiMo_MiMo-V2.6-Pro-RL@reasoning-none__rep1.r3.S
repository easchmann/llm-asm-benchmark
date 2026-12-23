	.file	"atax.c"
	.text
	.globl	atax
	.type	atax, @function
atax:
	.cfi_startproc
	endbr64
	pushq	%rbx
	.cfi_def_cfa_offset 16
	.cfi_offset 3, -16
	salq	$3, %rsi
	salq	$3, %rdi
	xorl	%eax, %eax
	xorl	%r10d, %r10d
.L8:
	leaq	(%rdx,%rax,1), %r8
	xorl	%ebx, %ebx
	pxor	%xmm0, %xmm0
	.p2align 4,,10
	.p2align 3
.L3:
	movsd	(%r8,%rbx,8), %xmm2
	movsd	(%rcx,%rbx,8), %xmm1
	mulsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0
	addq	$1, %rbx
	cmpq	%rbx, %rsi
	jne	.L3
	movsd	%xmm0, (%r9,%r10,8)
	xorl	%ebx, %ebx
	.p2align 4,,10
	.p2align 3
.L4:
	movsd	(%r8,%rbx,8), %xmm1
	mulsd	%xmm0, %xmm1
	addsd	(%r8,%rbx,8), %xmm1
	movsd	%xmm1, (%r8,%rbx,8)
	addq	$1, %rbx
	cmpq	%rbx, %rsi
	jne	.L4
	addq	$1, %r10
	addq	%rsi, %rax
	cmpq	%r10, %rdi
	jne	.L8
	popq	%rbx
	.cfi_def_cfa_offset 8
	ret
	.cfi_endproc
.LFE0:
	.size	atax, .-atax
	.ident	"GCC: (GNU) 11.4.0"
	.section	.note.GNU-stack,"",@progbits

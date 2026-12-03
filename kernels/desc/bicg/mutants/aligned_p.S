# mutant (held-out class "alignment"): AVX2 version that loads p with aligned loads (vmovapd), assuming
# 32-byte aligned vectors; the specification promises no alignment
	.file	"aligned_p.c"
	.text
	.p2align 4
	.globl	bicg
	.type	bicg, @function
bicg:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%r15
	movq	%r8, %r15
	pushq	%r14
	movq	%r9, %r14
	pushq	%r13
	movq	%rsi, %r13
	pushq	%r12
	movq	%rdi, %r12
	pushq	%rbx
	andq	$-32, %rsp
	subq	$32, %rsp
	movq	16(%rbp), %rbx
	movq	%rdx, 24(%rsp)
	testq	%rdi, %rdi
	jle	.L5
	leaq	0(,%rdi,8), %rdx
	xorl	%esi, %esi
	movq	%rcx, %rdi
	call	memset
	movq	%rax, %rcx
.L5:
	testq	%r13, %r13
	jle	.L15
	leaq	-4(%r12), %r10
	movq	24(%rsp), %rdx
	leaq	0(,%r12,8), %r9
	xorl	%edi, %edi
	movq	%r10, %rsi
	andq	$-4, %r10
	shrq	$2, %rsi
	addq	$1, %rsi
	salq	$5, %rsi
	.p2align 4
	.p2align 3
.L10:
	vbroadcastsd	(%rbx,%rdi,8), %ymm3
	cmpq	$3, %r12
	jle	.L11
	xorl	%eax, %eax
	vxorpd	%xmm1, %xmm1, %xmm1
	.p2align 4
	.p2align 3
.L7:
	vmovupd	(%rdx,%rax), %ymm0
	vmovapd	%ymm3, %ymm2
	vfmadd213pd	(%rcx,%rax), %ymm0, %ymm2
	vmovupd	%ymm2, (%rcx,%rax)
#APP
# 8 "bicg/aligned_p.c" 1
	vmovapd (%r14,%rax), %ymm2
# 0 "" 2
#NO_APP
	addq	$32, %rax
	vfmadd231pd	%ymm2, %ymm0, %ymm1
	cmpq	%rsi, %rax
	jne	.L7
	vunpckhpd	%xmm1, %xmm1, %xmm0
	leaq	4(%r10), %rax
	vaddsd	%xmm1, %xmm0, %xmm0
	vextractf128	$0x1, %ymm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm1, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
.L6:
	cmpq	%rax, %r12
	jle	.L8
.L9:
	vmovsd	(%rcx,%rax,8), %xmm4
	vmovsd	(%rbx,%rdi,8), %xmm1
	vfmadd132sd	(%rdx,%rax,8), %xmm4, %xmm1
	vmovsd	%xmm1, (%rcx,%rax,8)
	vmovsd	(%rdx,%rax,8), %xmm5
	vfmadd231sd	(%r14,%rax,8), %xmm5, %xmm0
	addq	$1, %rax
	cmpq	%rax, %r12
	jne	.L9
.L8:
	vmovsd	%xmm0, (%r15,%rdi,8)
	addq	$1, %rdi
	addq	%r9, %rdx
	cmpq	%rdi, %r13
	jne	.L10
	vzeroupper
.L15:
	leaq	-40(%rbp), %rsp
	popq	%rbx
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	popq	%rbp
	ret
	.p2align 4,,10
	.p2align 3
.L11:
	vxorpd	%xmm0, %xmm0, %xmm0
	xorl	%eax, %eax
	jmp	.L6
	.size	bicg, .-bicg
	.ident	"GCC: (GNU) 14.3.1 20250617 (Red Hat 14.3.1-2)"
	.section	.note.GNU-stack,"",@progbits

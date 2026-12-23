	.file	"atax.c"
	.text
	.globl	atax
	.type	atax, @function
atax:
.LFB0:
	.cfi_startproc
	endbr64
	pushq	%rbx
	.cfi_def_cfa_offset 16
	.cfi_offset 3, -16
	movslq	%esi, %rsi
	movslq	%edi, %rdi
	movq	%rsi, %r10
	salq	$3, %r10
	xorl	%r11d, %r11d
.L8:
	movq	%r11, %r8
	imulq	%r10, %r8
	addq	%rdx, %r8
	xorl	%eax, %eax
	xorsd	%xmm0, %xmm0
	.p2align 4,,10
	.p2align 3
.L3:
	movsd	(%r8,%rax,8), %xmm2
	movsd	(%rcx,%rax,8), %xmm1
	mulsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0
	addq	$1, %rax
	cmpq	%rax, %rsi
	jne	.L3
	movsd	%xmm0, (%r9,%r11,8)
	xorl	%eax, %eax
	.p2align 4,,10
	.p2align 3
.L4:
	movsd	(%r8,%rax,8), %xmm1
	mulsd	%xmm0, %xmm1
	addsd	(%r8,%rax,8), %xmm1
	movsd	%xmm1, (%r8,%rax,8)
	addq	$1, %rax
	cmpq	%rax, %rsi
	jne	.L4
	addq	$1, %r11
	cmpq	%r11, %rdi
	jne	.L8
	popq	%rbx
	.cfi_def_cfa_offset 8
	ret
	.cfi_endproc
.LFE0:
	.size	atax, .-atax
	.ident	"GCC: (GNU) 11.4.0"
	.section	.note.GNU-stack,"",@progbits

	.file	"hand_rn_trmm.c"
	.text
	.p2align 4
	.globl	tri_left_apply
	.type	tri_left_apply, @function
tri_left_apply:
	movq	%rsi, %r11
	testq	%rsi, %rsi
	jle	.L19
	pushq	%rbx
	vmovapd	%xmm0, %xmm2
	movq	%rdx, %rbx
	movq	%rcx, %rsi
	leaq	0(,%rcx,8), %r9
	xorl	%r10d, %r10d
.L3:
	testq	%rsi, %rsi
	jg	.L7
	addq	$1, %r10
	addq	%r9, %rdi
	cmpq	%r10, %r11
	jne	.L3
.L17:
	popq	%rbx
	ret
	.p2align 4,,10
	.p2align 3
.L23:
	vmulsd	%xmm2, %xmm1, %xmm1
	addq	$1, %r8
	addq	$8, %rdx
	addq	%r9, %rcx
	vmovsd	%xmm1, -8(%rdx)
	cmpq	%r8, %rsi
	jne	.L6
.L4:
	vmulsd	-8(%rdi,%rsi,8), %xmm2, %xmm0
	addq	$1, %r10
	vmovsd	%xmm0, -8(%rdi,%rsi,8)
	addq	%r9, %rdi
	cmpq	%r11, %r10
	je	.L17
.L7:
	cmpq	$1, %rsi
	je	.L4
	movq	%rbx, %rcx
	movq	%rdi, %rdx
	movl	$1, %r8d
	.p2align 4
	.p2align 3
.L6:
	vmovsd	(%rdx), %xmm1
	movq	%r8, %rax
	.p2align 5
	.p2align 4
	.p2align 3
.L5:
	vmovsd	(%rcx,%rax,8), %xmm0
	vmulsd	(%rdi,%rax,8), %xmm0, %xmm0
	addq	$1, %rax
	vaddsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rdx)
	cmpq	%rax, %rsi
	jg	.L5
	jmp	.L23
.L19:
	ret
	.size	tri_left_apply, .-tri_left_apply
	.ident	"GCC: (GNU) 14.3.1 20250617 (Red Hat 14.3.1-2)"
	.section	.note.GNU-stack,"",@progbits

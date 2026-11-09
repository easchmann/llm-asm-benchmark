	.file	"hand_spark_rkupdate.c"
	.text
	.globl	spark_rkupdate
	.type	spark_rkupdate, @function
spark_rkupdate:
	vdivsd	%xmm1, %xmm0, %xmm1
	testq	%rdi, %rdi
	jle	.L10
	pushq	%rbx
	subq	$24, %rsp
	movq	%rcx, %r11
	leaq	(%rdi,%rdi,4), %rbx
	salq	$3, %rbx
	movl	$0, %r10d
	leaq	-120(%rsp), %r9
	leaq	-72(%rsp), %r8
.L6:
	movq	%r10, %rcx
	addq	$40, %r10
	vmovsd	(%rsi), %xmm0
	vmovsd	%xmm0, -120(%rsp)
	vmulsd	8(%rsi), %xmm0, %xmm7
	vmovsd	%xmm7, -112(%rsp)
	vmulsd	16(%rsi), %xmm0, %xmm7
	vmovsd	%xmm7, -104(%rsp)
	vmulsd	24(%rsi), %xmm0, %xmm7
	vmovsd	%xmm7, -96(%rsp)
	vmulsd	32(%rsi), %xmm0, %xmm0
	vmovsd	%xmm0, -88(%rsp)
	movq	%rdx, %rdi
	vmovsd	(%rdx), %xmm0
	vmovsd	%xmm0, -72(%rsp)
	vmulsd	8(%rdx), %xmm0, %xmm7
	vmovsd	%xmm7, -64(%rsp)
	vmulsd	16(%rdx), %xmm0, %xmm7
	vmovsd	%xmm7, -56(%rsp)
	vmulsd	24(%rdx), %xmm0, %xmm7
	vmovsd	%xmm7, -48(%rsp)
	vmulsd	32(%rdx), %xmm0, %xmm0
	vmovsd	%xmm0, -40(%rsp)
	addq	%r11, %rcx
	movl	$0, %eax
.L3:
	vmovsd	40(%rcx), %xmm0
	vsubsd	(%rcx), %xmm0, %xmm0
	vmulsd	%xmm1, %xmm0, %xmm0
	vmulsd	%xmm4, %xmm0, %xmm0
	vmulsd	(%rax,%r9), %xmm2, %xmm7
	vmulsd	(%rax,%r8), %xmm3, %xmm8
	vaddsd	%xmm8, %xmm7, %xmm7
	vsubsd	%xmm0, %xmm7, %xmm7
	vmovsd	%xmm7, -24(%rsp,%rax)
	addq	$8, %rcx
	addq	$8, %rax
	cmpq	$40, %rax
	jne	.L3
	vmovsd	-24(%rsp), %xmm7
	vmaxsd	%xmm5, %xmm7, %xmm7
	vmovsd	-16(%rsp), %xmm10
	vdivsd	%xmm7, %xmm10, %xmm10
	vmovsd	-8(%rsp), %xmm9
	vdivsd	%xmm7, %xmm9, %xmm9
	vmovsd	(%rsp), %xmm8
	vdivsd	%xmm7, %xmm8, %xmm8
	vmovsd	8(%rsp), %xmm0
	vdivsd	%xmm7, %xmm0, %xmm0
	vmaxsd	%xmm0, %xmm6, %xmm11
	vmulsd	%xmm10, %xmm10, %xmm0
	vmulsd	%xmm9, %xmm9, %xmm12
	vaddsd	%xmm12, %xmm0, %xmm0
	vmulsd	%xmm8, %xmm8, %xmm12
	vaddsd	%xmm12, %xmm0, %xmm0
	vsubsd	%xmm0, %xmm11, %xmm0
	vmovsd	%xmm7, (%rdi)
	vmovsd	%xmm10, 8(%rdi)
	vmovsd	%xmm9, 16(%rdi)
	vmovsd	%xmm8, 24(%rdi)
	vmovsd	%xmm11, 32(%rdi)
	vmaxsd	%xmm0, %xmm6, %xmm0
	vmovsd	%xmm0, 40(%rdi)
	addq	$48, %rsi
	addq	$48, %rdx
	cmpq	%rbx, %r10
	jne	.L6
	addq	$24, %rsp
	popq	%rbx
	ret
.L10:
	ret
	.size	spark_rkupdate, .-spark_rkupdate
	.ident	"GCC: (GNU) 14.3.1 20250617 (Red Hat 14.3.1-2)"
	.section	.note.GNU-stack,"",@progbits

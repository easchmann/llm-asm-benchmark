	.file	"hand_spark_riemann.c"
	.text
	.globl	spark_riemann
	.type	spark_riemann, @function
spark_riemann:
	testq	%rdi, %rdi
	js	.L43
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbp
	pushq	%rbx
	subq	$144, %rsp
	vmovapd	%xmm0, %xmm10
	movq	%rdx, %rbp
	leaq	56(%rsi), %rbx
	movq	%r9, %r12
	leaq	(%rdi,%rdi,4), %rax
	leaq	40(%r9,%rax,8), %r14
	leaq	-56(%rsp), %r15
	leaq	-8(%rsp), %r13
	jmp	.L26
.L5:
	movq	$0x000000000, (%rax)
	movq	$0x000000000, 8(%rax)
	movq	$0x000000000, 16(%rax)
	movq	$0x000000000, 24(%rax)
	movq	$0x000000000, 32(%rax)
	jmp	.L25
.L47:
	movl	$0, %edx
.L18:
	vmovsd	(%rdx,%r13), %xmm0
	vmovsd	%xmm0, (%rax,%rdx)
	addq	$8, %rdx
	cmpq	$40, %rdx
	jne	.L18
	jmp	.L25
.L48:
	vmovsd	-112(%rsp), %xmm6
	vsubsd	%xmm1, %xmm6, %xmm2
	vdivsd	%xmm2, %xmm3, %xmm0
	vmulsd	%xmm1, %xmm0, %xmm15
	vmovq	%rsi, %xmm3
	vmulsd	%xmm8, %xmm3, %xmm14
	vdivsd	%xmm2, %xmm14, %xmm14
	vmovq	%r9, %xmm3
	vmulsd	%xmm8, %xmm3, %xmm3
	vdivsd	%xmm2, %xmm3, %xmm3
	vmovq	%xmm3, %rdx
	vmulsd	%xmm7, %xmm1, %xmm1
	vmulsd	%xmm9, %xmm5, %xmm5
	vsubsd	%xmm5, %xmm1, %xmm1
	vdivsd	%xmm2, %xmm1, %xmm1
	vmulsd	%xmm8, %xmm13, %xmm13
	vdivsd	%xmm2, %xmm13, %xmm13
	vaddsd	%xmm13, %xmm1, %xmm1
	vmovapd	%xmm6, %xmm2
	movq	%r13, %rsi
	leaq	-104(%rsp), %rcx
.L21:
	vmovsd	%xmm0, 88(%rsp)
	vmovsd	%xmm15, 96(%rsp)
	vmovsd	%xmm14, 104(%rsp)
	movq	%rdx, 112(%rsp)
	vmovsd	%xmm1, 120(%rsp)
	movl	$0, %edx
.L24:
	vmovsd	88(%rsp,%rdx), %xmm0
	vsubsd	(%rcx,%rdx), %xmm0, %xmm0
	vmulsd	%xmm2, %xmm0, %xmm0
	vaddsd	(%rsi,%rdx), %xmm0, %xmm0
	vmovsd	%xmm0, (%rax,%rdx)
	addq	$8, %rdx
	cmpq	$40, %rdx
	jne	.L24
.L25:
	addq	$56, %rbp
	addq	$56, %rbx
	addq	$40, %r12
	cmpq	%r12, %r14
	je	.L46
.L26:
	movq	%r12, %rax
	movq	%rbp, %rdx
	vmovsd	0(%rbp), %xmm3
	movq	%rbx, %rcx
	vmovsd	(%rbx), %xmm0
	vcomisd	%xmm3, %xmm10
	jbe	.L3
	vxorpd	%xmm6, %xmm6, %xmm6
	vcomisd	%xmm6, %xmm3
	ja	.L5
.L3:
	vcomisd	%xmm0, %xmm10
	jbe	.L6
	vxorpd	%xmm5, %xmm5, %xmm5
	vcomisd	%xmm5, %xmm0
	ja	.L5
.L6:
	vmovsd	32(%rdx), %xmm9
	vcomisd	%xmm9, %xmm10
	jbe	.L8
	vxorpd	%xmm6, %xmm6, %xmm6
	vcomisd	%xmm6, %xmm9
	ja	.L5
.L8:
	vmovsd	32(%rcx), %xmm11
	vcomisd	%xmm11, %xmm10
	jbe	.L10
	vxorpd	%xmm5, %xmm5, %xmm5
	vcomisd	%xmm5, %xmm11
	ja	.L5
.L10:
	vmovsd	8(%rdx), %xmm5
	vmovsd	8(%rcx), %xmm6
	vmulsd	40(%rdx), %xmm9, %xmm2
	vdivsd	%xmm3, %xmm2, %xmm2
	vsqrtsd	%xmm2, %xmm2, %xmm2
	vmulsd	40(%rcx), %xmm11, %xmm1
	vdivsd	%xmm0, %xmm1, %xmm1
	vsqrtsd	%xmm1, %xmm1, %xmm1
	vsubsd	%xmm2, %xmm5, %xmm7
	vsubsd	%xmm1, %xmm6, %xmm4
	vminsd	%xmm4, %xmm7, %xmm7
	vmovsd	%xmm7, -120(%rsp)
	vmovsd	%xmm7, -112(%rsp)
	vaddsd	%xmm2, %xmm5, %xmm2
	vaddsd	%xmm1, %xmm6, %xmm1
	vmaxsd	%xmm1, %xmm2, %xmm2
	movq	16(%rdx), %r8
	vmovsd	24(%rdx), %xmm12
	vmovsd	16(%rcx), %xmm8
	vmovsd	24(%rcx), %xmm14
	vmovsd	%xmm3, -104(%rsp)
	vmulsd	%xmm5, %xmm3, %xmm7
	vmovsd	%xmm7, -96(%rsp)
	vmovq	%r8, %xmm4
	vmulsd	%xmm3, %xmm4, %xmm4
	vmovq	%xmm4, %rsi
	vmovsd	%xmm4, -88(%rsp)
	vmulsd	%xmm3, %xmm12, %xmm4
	vmovq	%xmm4, %r9
	vmovsd	%xmm4, -80(%rsp)
	vmulsd	%xmm5, %xmm5, %xmm4
	vmovq	%r8, %xmm1
	vmulsd	%xmm1, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm4, %xmm1
	vmulsd	%xmm12, %xmm12, %xmm13
	vaddsd	%xmm13, %xmm1, %xmm13
	vmulsd	.LC1(%rip), %xmm3, %xmm1
	vmulsd	%xmm1, %xmm13, %xmm13
	vaddsd	48(%rdx), %xmm13, %xmm13
	vmovsd	%xmm13, -72(%rsp)
	vmovsd	%xmm0, -56(%rsp)
	vmulsd	%xmm6, %xmm0, %xmm1
	vmovsd	%xmm1, -48(%rsp)
	vmulsd	%xmm0, %xmm8, %xmm4
	vmovq	%xmm4, %rdi
	vmovsd	%xmm4, -40(%rsp)
	vmulsd	%xmm0, %xmm14, %xmm4
	vmovq	%xmm4, %rdx
	vmovsd	%xmm4, -32(%rsp)
	vmulsd	%xmm6, %xmm6, %xmm4
	vmulsd	%xmm8, %xmm8, %xmm15
	vaddsd	%xmm15, %xmm4, %xmm15
	vmulsd	%xmm14, %xmm14, %xmm4
	vaddsd	%xmm4, %xmm15, %xmm4
	vmulsd	.LC1(%rip), %xmm0, %xmm15
	vmulsd	%xmm15, %xmm4, %xmm4
	vaddsd	48(%rcx), %xmm4, %xmm4
	vmovsd	%xmm4, -24(%rsp)
	vmovsd	%xmm7, -8(%rsp)
	vmulsd	%xmm5, %xmm7, %xmm15
	vaddsd	%xmm9, %xmm15, %xmm15
	vmovsd	%xmm15, (%rsp)
	vmovq	%r8, %xmm15
	vmulsd	%xmm7, %xmm15, %xmm15
	vmovsd	%xmm15, 8(%rsp)
	vmulsd	%xmm7, %xmm12, %xmm12
	vmovsd	%xmm12, 16(%rsp)
	vaddsd	%xmm9, %xmm13, %xmm15
	vmulsd	%xmm5, %xmm15, %xmm15
	vmovsd	%xmm15, 24(%rsp)
	vmovsd	%xmm1, 40(%rsp)
	vmulsd	%xmm6, %xmm1, %xmm15
	vaddsd	%xmm11, %xmm15, %xmm15
	vmovsd	%xmm15, 48(%rsp)
	vmulsd	%xmm1, %xmm8, %xmm8
	vmovsd	%xmm8, 56(%rsp)
	vmulsd	%xmm1, %xmm14, %xmm14
	vmovsd	%xmm14, 64(%rsp)
	vaddsd	%xmm11, %xmm4, %xmm12
	vmulsd	%xmm6, %xmm12, %xmm12
	vmovsd	%xmm12, 72(%rsp)
	vmovsd	-120(%rsp), %xmm14
	vxorpd	%xmm8, %xmm8, %xmm8
	vcomisd	%xmm8, %xmm14
	jnb	.L47
	vsubsd	%xmm6, %xmm2, %xmm12
	vmovsd	-120(%rsp), %xmm14
	vsubsd	%xmm5, %xmm14, %xmm8
	vmulsd	%xmm0, %xmm12, %xmm0
	vmulsd	%xmm3, %xmm8, %xmm3
	vmulsd	%xmm12, %xmm1, %xmm1
	vmulsd	%xmm8, %xmm7, %xmm7
	vsubsd	%xmm7, %xmm1, %xmm1
	vaddsd	%xmm9, %xmm1, %xmm1
	vsubsd	%xmm11, %xmm1, %xmm1
	vsubsd	%xmm3, %xmm0, %xmm7
	vdivsd	%xmm7, %xmm1, %xmm1
	vsubsd	%xmm5, %xmm1, %xmm7
	vmulsd	%xmm3, %xmm7, %xmm7
	vaddsd	%xmm9, %xmm7, %xmm7
	vxorpd	%xmm14, %xmm14, %xmm14
	vcomisd	%xmm14, %xmm1
	jnb	.L48
	vxorpd	%xmm5, %xmm5, %xmm5
	vcomisd	%xmm5, %xmm2
	jb	.L41
	vsubsd	%xmm1, %xmm2, %xmm3
	vdivsd	%xmm3, %xmm0, %xmm0
	vmulsd	%xmm1, %xmm0, %xmm15
	vmovq	%rdi, %xmm5
	vmulsd	%xmm12, %xmm5, %xmm14
	vdivsd	%xmm3, %xmm14, %xmm14
	vmovq	%rdx, %xmm5
	vmulsd	%xmm12, %xmm5, %xmm5
	vdivsd	%xmm3, %xmm5, %xmm5
	vmovq	%xmm5, %rdx
	vmulsd	%xmm7, %xmm1, %xmm1
	vmulsd	%xmm11, %xmm6, %xmm6
	vsubsd	%xmm6, %xmm1, %xmm1
	vdivsd	%xmm3, %xmm1, %xmm1
	vmulsd	%xmm12, %xmm4, %xmm4
	vdivsd	%xmm3, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm1, %xmm1
	leaq	40(%rsp), %rsi
	movq	%r15, %rcx
	jmp	.L21
.L41:
	movl	$0, %edx
.L22:
	vmovsd	40(%rsp,%rdx), %xmm0
	vmovsd	%xmm0, (%rax,%rdx)
	addq	$8, %rdx
	cmpq	$40, %rdx
	jne	.L22
	jmp	.L25
.L46:
	addq	$144, %rsp
	popq	%rbx
	popq	%rbp
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	ret
.L43:
	ret
	.size	spark_riemann, .-spark_riemann
	.section	.rodata.cst8,"aM",@progbits,8
	.align 8
.LC1:
	.long	0
	.long	1071644672
	.ident	"GCC: (GNU) 14.3.1 20250617 (Red Hat 14.3.1-2)"
	.section	.note.GNU-stack,"",@progbits

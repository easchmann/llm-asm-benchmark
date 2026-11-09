	.file	"hand_spark_riemann.c"
	.text
	.globl	spark_riemann
	.type	spark_riemann, @function
spark_riemann:
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbp
	pushq	%rbx
	subq	$144, %rsp
	vmovsd	%xmm0, -112(%rsp)
	testq	%rdi, %rdi
	js	.L1
	movq	%r8, %r10
	movq	%rdx, %rbx
	addq	$56, %rsi
	movq	%r9, %r13
	movq	%rcx, %rbp
	leaq	8(%rcx,%rdi,8), %r15
	vxorpd	%xmm9, %xmm9, %xmm9
	leaq	-56(%rsp), %r14
	leaq	-8(%rsp), %r12
	jmp	.L35
.L5:
	movq	$0x000000000, (%rax)
	movq	$0x000000000, 8(%rax)
	movq	$0x000000000, 16(%rax)
	movq	$0x000000000, 24(%rax)
	movq	$0x000000000, 32(%rax)
.L10:
	vmulsd	40(%rcx), %xmm8, %xmm2
	vdivsd	%xmm3, %xmm2, %xmm2
	vsqrtsd	%xmm2, %xmm2, %xmm2
	vmulsd	40(%rdx), %xmm11, %xmm0
	vdivsd	%xmm1, %xmm0, %xmm0
	vsqrtsd	%xmm0, %xmm0, %xmm0
	vsubsd	%xmm2, %xmm5, %xmm12
	vsubsd	%xmm0, %xmm6, %xmm4
	vminsd	%xmm4, %xmm12, %xmm7
	vmovsd	%xmm7, -120(%rsp)
	vaddsd	%xmm2, %xmm5, %xmm2
	vaddsd	%xmm0, %xmm6, %xmm0
	vmaxsd	%xmm0, %xmm2, %xmm2
	vmovsd	8(%rcx), %xmm4
	vmovsd	16(%rcx), %xmm13
	vmovsd	24(%rcx), %xmm12
	vmovsd	8(%rdx), %xmm0
	vmovsd	16(%rdx), %xmm10
	vmovsd	24(%rdx), %xmm7
	vmovsd	%xmm3, -104(%rsp)
	vmulsd	%xmm3, %xmm4, %xmm14
	vmovsd	%xmm14, -96(%rsp)
	vmulsd	%xmm3, %xmm13, %xmm15
	vmovq	%xmm15, %r8
	vmovsd	%xmm15, -88(%rsp)
	vmulsd	%xmm3, %xmm12, %xmm15
	vmovq	%xmm15, %rdi
	vmovsd	%xmm15, -80(%rsp)
	vmulsd	%xmm4, %xmm4, %xmm4
	vmulsd	%xmm13, %xmm13, %xmm14
	vaddsd	%xmm14, %xmm4, %xmm4
	vmulsd	%xmm12, %xmm12, %xmm14
	vaddsd	%xmm14, %xmm4, %xmm14
	vmulsd	.LC1(%rip), %xmm3, %xmm4
	vmulsd	%xmm4, %xmm14, %xmm14
	vaddsd	48(%rcx), %xmm14, %xmm4
	vmovq	%xmm4, %r11
	vmovsd	%xmm4, -72(%rsp)
	vmovsd	%xmm1, -56(%rsp)
	vmulsd	%xmm1, %xmm0, %xmm4
	vmovsd	%xmm4, -48(%rsp)
	vmulsd	%xmm1, %xmm10, %xmm4
	vmovq	%xmm4, %r9
	vmovsd	%xmm4, -40(%rsp)
	vmulsd	%xmm1, %xmm7, %xmm4
	vmovq	%xmm4, %rcx
	vmovsd	%xmm4, -32(%rsp)
	vmulsd	%xmm0, %xmm0, %xmm0
	vmulsd	%xmm10, %xmm10, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0
	vmulsd	%xmm7, %xmm7, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm4
	vmulsd	.LC1(%rip), %xmm1, %xmm0
	vmulsd	%xmm0, %xmm4, %xmm4
	vaddsd	48(%rdx), %xmm4, %xmm4
	vmovsd	%xmm4, -24(%rsp)
	vmulsd	%xmm5, %xmm3, %xmm15
	vmovsd	%xmm15, -8(%rsp)
	vmulsd	%xmm5, %xmm15, %xmm0
	vaddsd	%xmm8, %xmm0, %xmm0
	vmovsd	%xmm0, (%rsp)
	vmulsd	%xmm15, %xmm13, %xmm13
	vmovsd	%xmm13, 8(%rsp)
	vmulsd	%xmm15, %xmm12, %xmm12
	vmovsd	%xmm12, 16(%rsp)
	vmovq	%r11, %xmm0
	vaddsd	%xmm8, %xmm0, %xmm0
	vmulsd	%xmm5, %xmm0, %xmm0
	vmovsd	%xmm0, 24(%rsp)
	vmulsd	%xmm6, %xmm1, %xmm14
	vmovsd	%xmm14, 40(%rsp)
	vmulsd	%xmm6, %xmm14, %xmm0
	vaddsd	%xmm11, %xmm0, %xmm0
	vmovsd	%xmm0, 48(%rsp)
	vmulsd	%xmm14, %xmm10, %xmm10
	vmovsd	%xmm10, 56(%rsp)
	vmulsd	%xmm14, %xmm7, %xmm7
	vmovsd	%xmm7, 64(%rsp)
	vaddsd	%xmm11, %xmm4, %xmm12
	vmulsd	%xmm6, %xmm12, %xmm12
	vmovsd	%xmm12, 72(%rsp)
	testq	%r10, %r10
	je	.L15
	cmpq	$0, 0(%rbp)
	jne	.L16
	cmpq	$0, 8(%rbp)
	jne	.L16
.L15:
	vmovsd	-120(%rsp), %xmm7
	vcomisd	%xmm9, %xmm7
	jnb	.L59
	vsubsd	%xmm6, %xmm2, %xmm12
	vmovsd	-120(%rsp), %xmm7
	vsubsd	%xmm5, %xmm7, %xmm13
	vmulsd	%xmm1, %xmm12, %xmm1
	vmulsd	%xmm3, %xmm13, %xmm3
	vmulsd	%xmm12, %xmm14, %xmm0
	vmulsd	%xmm13, %xmm15, %xmm15
	vsubsd	%xmm15, %xmm0, %xmm0
	vaddsd	%xmm8, %xmm0, %xmm0
	vsubsd	%xmm11, %xmm0, %xmm0
	vsubsd	%xmm3, %xmm1, %xmm15
	vdivsd	%xmm15, %xmm0, %xmm0
	vsubsd	%xmm5, %xmm0, %xmm15
	vmulsd	%xmm3, %xmm15, %xmm15
	vaddsd	%xmm8, %xmm15, %xmm15
	vcomisd	%xmm9, %xmm0
	jnb	.L60
	vcomisd	%xmm9, %xmm2
	jb	.L57
	vsubsd	%xmm0, %xmm2, %xmm3
	vdivsd	%xmm3, %xmm1, %xmm1
	vmulsd	%xmm0, %xmm1, %xmm7
	vmovq	%r9, %xmm5
	vmulsd	%xmm12, %xmm5, %xmm10
	vdivsd	%xmm3, %xmm10, %xmm10
	vmovq	%rcx, %xmm5
	vmulsd	%xmm12, %xmm5, %xmm5
	vdivsd	%xmm3, %xmm5, %xmm5
	vmovq	%xmm5, %rcx
	vmulsd	%xmm15, %xmm0, %xmm0
	vmulsd	%xmm11, %xmm6, %xmm6
	vsubsd	%xmm6, %xmm0, %xmm0
	vdivsd	%xmm3, %xmm0, %xmm0
	vmulsd	%xmm12, %xmm4, %xmm4
	vdivsd	%xmm3, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0
	leaq	40(%rsp), %rdi
	movq	%r14, %r11
.L30:
	vmovsd	%xmm1, 88(%rsp)
	vmovsd	%xmm7, 96(%rsp)
	vmovsd	%xmm10, 104(%rsp)
	movq	%rcx, 112(%rsp)
	vmovsd	%xmm0, 120(%rsp)
	movl	$0, %edx
.L33:
	vmovsd	88(%rsp,%rdx), %xmm0
	vsubsd	(%r11,%rdx), %xmm0, %xmm0
	vmulsd	%xmm2, %xmm0, %xmm0
	vaddsd	(%rdi,%rdx), %xmm0, %xmm0
	vmovsd	%xmm0, (%rax,%rdx)
	addq	$8, %rdx
	cmpq	$40, %rdx
	jne	.L33
.L34:
	addq	$56, %rbx
	addq	$56, %rsi
	addq	$40, %r13
	addq	$8, %rbp
	cmpq	%r15, %rbp
	je	.L1
.L35:
	movq	%r13, %rax
	movq	%rbx, %rcx
	vmovsd	(%rbx), %xmm3
	vmovsd	8(%rbx), %xmm5
	vmovsd	32(%rbx), %xmm8
	movq	%rsi, %rdx
	vmovsd	(%rsi), %xmm1
	vmovsd	8(%rsi), %xmm6
	vmovsd	32(%rsi), %xmm11
	vmovsd	-112(%rsp), %xmm7
	vcomisd	%xmm3, %xmm7
	jbe	.L3
	vcomisd	%xmm9, %xmm3
	ja	.L5
.L3:
	vmovsd	-112(%rsp), %xmm7
	vcomisd	%xmm1, %xmm7
	jbe	.L6
	vcomisd	%xmm9, %xmm1
	ja	.L5
.L6:
	vmovsd	-112(%rsp), %xmm7
	vcomisd	%xmm8, %xmm7
	jbe	.L8
	vcomisd	%xmm9, %xmm8
	ja	.L5
.L8:
	vmovsd	-112(%rsp), %xmm2
	vcomisd	%xmm11, %xmm2
	jbe	.L10
	vcomisd	%xmm9, %xmm11
	jbe	.L10
	jmp	.L5
.L16:
	vmovsd	-120(%rsp), %xmm6
	vcomisd	%xmm9, %xmm6
	ja	.L61
	vcomisd	%xmm2, %xmm9
	ja	.L62
	vmovsd	-120(%rsp), %xmm6
	vmulsd	%xmm6, %xmm2, %xmm4
	movl	$0, %edx
	leaq	-8(%rsp), %r8
	leaq	40(%rsp), %rdi
	leaq	-104(%rsp), %rcx
	vsubsd	%xmm6, %xmm2, %xmm3
.L24:
	vmulsd	(%rdx,%r8), %xmm2, %xmm0
	vmovsd	-120(%rsp), %xmm6
	vmulsd	(%rdx,%rdi), %xmm6, %xmm1
	vsubsd	%xmm1, %xmm0, %xmm0
	vmovsd	(%rdx,%r14), %xmm1
	vsubsd	(%rdx,%rcx), %xmm1, %xmm1
	vmulsd	%xmm4, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vdivsd	%xmm3, %xmm0, %xmm0
	vmovsd	%xmm0, (%rax,%rdx)
	addq	$8, %rdx
	cmpq	$40, %rdx
	jne	.L24
	jmp	.L34
.L61:
	movl	$0, %edx
.L19:
	vmovsd	(%rdx,%r12), %xmm0
	vmovsd	%xmm0, (%rax,%rdx)
	addq	$8, %rdx
	cmpq	$40, %rdx
	jne	.L19
	jmp	.L34
.L62:
	movl	$0, %edx
.L23:
	vmovsd	40(%rsp,%rdx), %xmm0
	vmovsd	%xmm0, (%rax,%rdx)
	addq	$8, %rdx
	cmpq	$40, %rdx
	jne	.L23
	jmp	.L34
.L59:
	movl	$0, %edx
.L27:
	vmovsd	(%rdx,%r12), %xmm0
	vmovsd	%xmm0, (%rax,%rdx)
	addq	$8, %rdx
	cmpq	$40, %rdx
	jne	.L27
	jmp	.L34
.L60:
	vmovapd	%xmm7, %xmm6
	vsubsd	%xmm0, %xmm7, %xmm2
	vdivsd	%xmm2, %xmm3, %xmm1
	vmulsd	%xmm0, %xmm1, %xmm7
	vmovq	%r8, %xmm3
	vmulsd	%xmm13, %xmm3, %xmm10
	vdivsd	%xmm2, %xmm10, %xmm10
	vmovq	%rdi, %xmm3
	vmulsd	%xmm13, %xmm3, %xmm3
	vdivsd	%xmm2, %xmm3, %xmm3
	vmovq	%xmm3, %rcx
	vmulsd	%xmm15, %xmm0, %xmm0
	vmulsd	%xmm8, %xmm5, %xmm5
	vsubsd	%xmm5, %xmm0, %xmm0
	vdivsd	%xmm2, %xmm0, %xmm0
	vmovq	%r11, %xmm5
	vmulsd	%xmm13, %xmm5, %xmm14
	vdivsd	%xmm2, %xmm14, %xmm14
	vaddsd	%xmm14, %xmm0, %xmm0
	vmovapd	%xmm6, %xmm2
	movq	%r12, %rdi
	leaq	-104(%rsp), %r11
	jmp	.L30
.L57:
	movl	$0, %edx
.L31:
	vmovsd	40(%rsp,%rdx), %xmm0
	vmovsd	%xmm0, (%rax,%rdx)
	addq	$8, %rdx
	cmpq	$40, %rdx
	jne	.L31
	jmp	.L34
.L1:
	addq	$144, %rsp
	popq	%rbx
	popq	%rbp
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	ret
	.size	spark_riemann, .-spark_riemann
	.section	.rodata.cst8,"aM",@progbits,8
	.align 8
.LC1:
	.long	0
	.long	1071644672
	.ident	"GCC: (GNU) 14.3.1 20250617 (Red Hat 14.3.1-2)"
	.section	.note.GNU-stack,"",@progbits

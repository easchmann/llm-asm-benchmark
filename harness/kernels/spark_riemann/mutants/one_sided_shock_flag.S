	.file	"hand_spark_riemann.c"
	.text
	.globl	spark_riemann
	.type	spark_riemann, @function
spark_riemann:
	testq	%rdi, %rdi
	js	.L58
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
	movq	%r9, %r13
	leaq	8(%rcx), %r12
	leaq	16(%rcx,%rdi,8), %r15
	leaq	-56(%rsp), %rdi
	leaq	-8(%rsp), %r14
	movq	%r8, %r11
	jmp	.L34
.L5:
	movq	$0x000000000, (%rax)
	movq	$0x000000000, 8(%rax)
	movq	$0x000000000, 16(%rax)
	movq	$0x000000000, 24(%rax)
	movq	$0x000000000, 32(%rax)
	jmp	.L33
.L64:
	vxorpd	%xmm0, %xmm0, %xmm0
	vmovsd	-112(%rsp), %xmm7
	vcomisd	%xmm0, %xmm7
	ja	.L61
	vxorpd	%xmm0, %xmm0, %xmm0
	vcomisd	%xmm1, %xmm0
	ja	.L62
	vmulsd	-112(%rsp), %xmm1, %xmm0
	movl	$0, %edx
	leaq	-8(%rsp), %r8
	leaq	40(%rsp), %rsi
	leaq	-104(%rsp), %rcx
	vsubsd	-120(%rsp), %xmm1, %xmm4
.L23:
	vmulsd	(%rdx,%r8), %xmm1, %xmm2
	vmovsd	-120(%rsp), %xmm7
	vmulsd	(%rdx,%rsi), %xmm7, %xmm3
	vsubsd	%xmm3, %xmm2, %xmm2
	vmovsd	(%rdx,%rdi), %xmm3
	vsubsd	(%rdx,%rcx), %xmm3, %xmm3
	vmulsd	%xmm0, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vdivsd	%xmm4, %xmm2, %xmm2
	vmovsd	%xmm2, (%rax,%rdx)
	addq	$8, %rdx
	cmpq	$40, %rdx
	jne	.L23
	jmp	.L33
.L61:
	movl	$0, %edx
.L19:
	vmovsd	(%rdx,%r14), %xmm0
	vmovsd	%xmm0, (%rax,%rdx)
	addq	$8, %rdx
	cmpq	$40, %rdx
	jne	.L19
	jmp	.L33
.L62:
	movl	$0, %edx
.L22:
	vmovsd	40(%rsp,%rdx), %xmm0
	vmovsd	%xmm0, (%rax,%rdx)
	addq	$8, %rdx
	cmpq	$40, %rdx
	jne	.L22
	jmp	.L33
.L65:
	movl	$0, %edx
.L26:
	vmovsd	(%rdx,%r14), %xmm0
	vmovsd	%xmm0, (%rax,%rdx)
	addq	$8, %rdx
	cmpq	$40, %rdx
	jne	.L26
	jmp	.L33
.L66:
	vmovsd	-120(%rsp), %xmm7
	vsubsd	%xmm0, %xmm7, %xmm1
	vdivsd	%xmm1, %xmm15, %xmm15
	vmulsd	%xmm0, %xmm15, %xmm2
	vmovq	%r8, %xmm5
	vmulsd	%xmm14, %xmm5, %xmm8
	vdivsd	%xmm1, %xmm8, %xmm8
	vmovq	%rsi, %xmm5
	vmulsd	%xmm14, %xmm5, %xmm12
	vdivsd	%xmm1, %xmm12, %xmm12
	vmulsd	%xmm3, %xmm0, %xmm0
	vmulsd	%xmm9, %xmm6, %xmm6
	vsubsd	%xmm6, %xmm0, %xmm0
	vdivsd	%xmm1, %xmm0, %xmm0
	vmulsd	%xmm14, %xmm4, %xmm4
	vdivsd	%xmm1, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0
	vmovapd	%xmm7, %xmm1
	movq	%r14, %r10
	leaq	-104(%rsp), %rcx
.L29:
	vmovsd	%xmm15, 88(%rsp)
	vmovsd	%xmm2, 96(%rsp)
	vmovsd	%xmm8, 104(%rsp)
	vmovsd	%xmm12, 112(%rsp)
	vmovsd	%xmm0, 120(%rsp)
	movl	$0, %edx
.L32:
	vmovsd	88(%rsp,%rdx), %xmm0
	vsubsd	(%rcx,%rdx), %xmm0, %xmm0
	vmulsd	%xmm1, %xmm0, %xmm0
	vaddsd	(%r10,%rdx), %xmm0, %xmm0
	vmovsd	%xmm0, (%rax,%rdx)
	addq	$8, %rdx
	cmpq	$40, %rdx
	jne	.L32
.L33:
	addq	$56, %rbp
	addq	$56, %rbx
	addq	$40, %r13
	addq	$8, %r12
	cmpq	%r15, %r12
	je	.L63
.L34:
	movq	%r13, %rax
	movq	%rbp, %rdx
	vmovsd	0(%rbp), %xmm2
	movq	%rbx, %rcx
	vmovsd	(%rbx), %xmm3
	vcomisd	%xmm2, %xmm10
	jbe	.L3
	vxorpd	%xmm7, %xmm7, %xmm7
	vcomisd	%xmm7, %xmm2
	ja	.L5
.L3:
	vcomisd	%xmm3, %xmm10
	jbe	.L6
	vxorpd	%xmm6, %xmm6, %xmm6
	vcomisd	%xmm6, %xmm3
	ja	.L5
.L6:
	vmovsd	32(%rdx), %xmm9
	vcomisd	%xmm9, %xmm10
	jbe	.L8
	vxorpd	%xmm7, %xmm7, %xmm7
	vcomisd	%xmm7, %xmm9
	ja	.L5
.L8:
	vmovsd	32(%rcx), %xmm11
	vcomisd	%xmm11, %xmm10
	jbe	.L10
	vxorpd	%xmm6, %xmm6, %xmm6
	vcomisd	%xmm6, %xmm11
	ja	.L5
.L10:
	vmovsd	8(%rdx), %xmm6
	vmovsd	8(%rcx), %xmm7
	vmulsd	40(%rdx), %xmm9, %xmm1
	vdivsd	%xmm2, %xmm1, %xmm1
	vsqrtsd	%xmm1, %xmm1, %xmm1
	vmulsd	40(%rcx), %xmm11, %xmm0
	vdivsd	%xmm3, %xmm0, %xmm0
	vsqrtsd	%xmm0, %xmm0, %xmm0
	vsubsd	%xmm1, %xmm6, %xmm5
	vsubsd	%xmm0, %xmm7, %xmm4
	vminsd	%xmm4, %xmm5, %xmm5
	vmovsd	%xmm5, -112(%rsp)
	vmovsd	%xmm5, -120(%rsp)
	vaddsd	%xmm1, %xmm6, %xmm1
	vaddsd	%xmm0, %xmm7, %xmm0
	vmaxsd	%xmm0, %xmm1, %xmm1
	movq	16(%rdx), %r10
	vmovsd	24(%rdx), %xmm13
	vmovsd	16(%rcx), %xmm14
	vmovsd	24(%rcx), %xmm12
	vmovsd	%xmm2, -104(%rsp)
	vmulsd	%xmm6, %xmm2, %xmm8
	vmovsd	%xmm8, -96(%rsp)
	vmovq	%r10, %xmm4
	vmulsd	%xmm2, %xmm4, %xmm4
	vmovq	%xmm4, %r8
	vmovsd	%xmm4, -88(%rsp)
	vmulsd	%xmm2, %xmm13, %xmm4
	vmovq	%xmm4, %rsi
	vmovsd	%xmm4, -80(%rsp)
	vmulsd	%xmm6, %xmm6, %xmm4
	vmovq	%r10, %xmm5
	vmulsd	%xmm5, %xmm5, %xmm0
	vaddsd	%xmm0, %xmm4, %xmm0
	vmulsd	%xmm13, %xmm13, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm4
	vmulsd	.LC1(%rip), %xmm2, %xmm0
	vmulsd	%xmm0, %xmm4, %xmm4
	vaddsd	48(%rdx), %xmm4, %xmm4
	vmovsd	%xmm4, -72(%rsp)
	vmovsd	%xmm3, -56(%rsp)
	vmulsd	%xmm7, %xmm3, %xmm0
	vmovsd	%xmm0, -48(%rsp)
	vmulsd	%xmm3, %xmm14, %xmm5
	vmovq	%xmm5, %r9
	vmovsd	%xmm5, -40(%rsp)
	vmulsd	%xmm3, %xmm12, %xmm5
	vmovq	%xmm5, %rdx
	vmovsd	%xmm5, -32(%rsp)
	vmulsd	%xmm7, %xmm7, %xmm5
	vmulsd	%xmm14, %xmm14, %xmm15
	vaddsd	%xmm15, %xmm5, %xmm15
	vmulsd	%xmm12, %xmm12, %xmm5
	vaddsd	%xmm5, %xmm15, %xmm5
	vmulsd	.LC1(%rip), %xmm3, %xmm15
	vmulsd	%xmm15, %xmm5, %xmm5
	vaddsd	48(%rcx), %xmm5, %xmm5
	vmovsd	%xmm5, -24(%rsp)
	vmovsd	%xmm8, -8(%rsp)
	vmulsd	%xmm6, %xmm8, %xmm15
	vaddsd	%xmm9, %xmm15, %xmm15
	vmovsd	%xmm15, (%rsp)
	vmovq	%r10, %xmm15
	vmulsd	%xmm8, %xmm15, %xmm15
	vmovsd	%xmm15, 8(%rsp)
	vmulsd	%xmm8, %xmm13, %xmm13
	vmovsd	%xmm13, 16(%rsp)
	vaddsd	%xmm9, %xmm4, %xmm15
	vmulsd	%xmm6, %xmm15, %xmm15
	vmovsd	%xmm15, 24(%rsp)
	vmovsd	%xmm0, 40(%rsp)
	vmulsd	%xmm7, %xmm0, %xmm15
	vaddsd	%xmm11, %xmm15, %xmm15
	vmovsd	%xmm15, 48(%rsp)
	vmulsd	%xmm0, %xmm14, %xmm14
	vmovsd	%xmm14, 56(%rsp)
	vmulsd	%xmm0, %xmm12, %xmm12
	vmovsd	%xmm12, 64(%rsp)
	vaddsd	%xmm11, %xmm5, %xmm13
	vmulsd	%xmm7, %xmm13, %xmm13
	vmovsd	%xmm13, 72(%rsp)
	testq	%r11, %r11
	je	.L16
	cmpq	$0, (%r12)
	jne	.L64
.L16:
	vmovsd	-120(%rsp), %xmm14
	vxorpd	%xmm12, %xmm12, %xmm12
	vcomisd	%xmm12, %xmm14
	jnb	.L65
	vsubsd	%xmm7, %xmm1, %xmm13
	vmovsd	-120(%rsp), %xmm14
	vsubsd	%xmm6, %xmm14, %xmm14
	vmulsd	%xmm3, %xmm13, %xmm12
	vmulsd	%xmm2, %xmm14, %xmm15
	vmulsd	%xmm13, %xmm0, %xmm0
	vmulsd	%xmm14, %xmm8, %xmm8
	vsubsd	%xmm8, %xmm0, %xmm0
	vaddsd	%xmm9, %xmm0, %xmm0
	vsubsd	%xmm11, %xmm0, %xmm0
	vsubsd	%xmm15, %xmm12, %xmm3
	vdivsd	%xmm3, %xmm0, %xmm0
	vsubsd	%xmm6, %xmm0, %xmm3
	vmulsd	%xmm15, %xmm3, %xmm3
	vaddsd	%xmm9, %xmm3, %xmm3
	vxorpd	%xmm2, %xmm2, %xmm2
	vcomisd	%xmm2, %xmm0
	jnb	.L66
	vxorpd	%xmm6, %xmm6, %xmm6
	vcomisd	%xmm6, %xmm1
	jb	.L56
	vsubsd	%xmm0, %xmm1, %xmm4
	vdivsd	%xmm4, %xmm12, %xmm15
	vmulsd	%xmm0, %xmm15, %xmm2
	vmovq	%r9, %xmm6
	vmulsd	%xmm13, %xmm6, %xmm8
	vdivsd	%xmm4, %xmm8, %xmm8
	vmovq	%rdx, %xmm6
	vmulsd	%xmm13, %xmm6, %xmm12
	vdivsd	%xmm4, %xmm12, %xmm12
	vmulsd	%xmm3, %xmm0, %xmm0
	vmulsd	%xmm11, %xmm7, %xmm7
	vsubsd	%xmm7, %xmm0, %xmm0
	vdivsd	%xmm4, %xmm0, %xmm0
	vmulsd	%xmm13, %xmm5, %xmm5
	vdivsd	%xmm4, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm0, %xmm0
	leaq	40(%rsp), %r10
	movq	%rdi, %rcx
	jmp	.L29
.L56:
	movl	$0, %edx
.L30:
	vmovsd	40(%rsp,%rdx), %xmm0
	vmovsd	%xmm0, (%rax,%rdx)
	addq	$8, %rdx
	cmpq	$40, %rdx
	jne	.L30
	jmp	.L33
.L63:
	addq	$144, %rsp
	popq	%rbx
	popq	%rbp
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	ret
.L58:
	ret
	.size	spark_riemann, .-spark_riemann
	.section	.rodata.cst8,"aM",@progbits,8
	.align 8
.LC1:
	.long	0
	.long	1071644672
	.ident	"GCC: (GNU) 14.3.1 20250617 (Red Hat 14.3.1-2)"
	.section	.note.GNU-stack,"",@progbits

	.file	"hand_spark_riemann.c"
	.text
	.globl	spark_riemann
	.type	spark_riemann, @function
spark_riemann:
	movq	$0, (%rsi)
	testq	%rdi, %rdi
	js	.L59
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbp
	pushq	%rbx
	subq	$144, %rsp
	vmovapd	%xmm0, %xmm11
	movq	%rdx, %rbp
	leaq	56(%rsi), %rbx
	movq	%r9, %r13
	movq	%rcx, %r12
	leaq	8(%rcx,%rdi,8), %r15
	leaq	-56(%rsp), %r9
	leaq	-8(%rsp), %r14
	movq	%r8, %r11
	jmp	.L35
.L5:
	movq	$0x000000000, (%rax)
	movq	$0x000000000, 8(%rax)
	movq	$0x000000000, 16(%rax)
	movq	$0x000000000, 24(%rax)
	movq	$0x000000000, 32(%rax)
.L34:
	addq	$56, %rbp
	addq	$56, %rbx
	addq	$40, %r13
	addq	$8, %r12
	cmpq	%r15, %r12
	je	.L62
.L35:
	movq	%r13, %rax
	movq	%rbp, %rdx
	vmovsd	0(%rbp), %xmm2
	movq	%rbx, %rcx
	vmovsd	(%rbx), %xmm3
	vcomisd	%xmm2, %xmm11
	jbe	.L3
	vxorpd	%xmm7, %xmm7, %xmm7
	vcomisd	%xmm7, %xmm2
	ja	.L5
.L3:
	vcomisd	%xmm3, %xmm11
	jbe	.L6
	vxorpd	%xmm6, %xmm6, %xmm6
	vcomisd	%xmm6, %xmm3
	ja	.L5
.L6:
	vmovsd	32(%rdx), %xmm9
	vcomisd	%xmm9, %xmm11
	jbe	.L8
	vxorpd	%xmm7, %xmm7, %xmm7
	vcomisd	%xmm7, %xmm9
	ja	.L5
.L8:
	vmovsd	32(%rcx), %xmm12
	vcomisd	%xmm12, %xmm11
	jbe	.L10
	vxorpd	%xmm6, %xmm6, %xmm6
	vcomisd	%xmm6, %xmm12
	ja	.L5
.L10:
	vmovsd	8(%rdx), %xmm6
	vmovsd	8(%rcx), %xmm7
	vmulsd	40(%rdx), %xmm9, %xmm1
	vdivsd	%xmm2, %xmm1, %xmm1
	vsqrtsd	%xmm1, %xmm1, %xmm1
	vmulsd	40(%rcx), %xmm12, %xmm0
	vdivsd	%xmm3, %xmm0, %xmm0
	vsqrtsd	%xmm0, %xmm0, %xmm0
	vsubsd	%xmm1, %xmm6, %xmm5
	vsubsd	%xmm0, %xmm7, %xmm4
	vminsd	%xmm4, %xmm5, %xmm10
	vmovsd	%xmm10, -112(%rsp)
	vaddsd	%xmm1, %xmm6, %xmm1
	vaddsd	%xmm0, %xmm7, %xmm0
	vmaxsd	%xmm0, %xmm1, %xmm1
	movq	16(%rdx), %r10
	vmovsd	24(%rdx), %xmm14
	vmovsd	16(%rcx), %xmm13
	vmovsd	24(%rcx), %xmm10
	vmovsd	%xmm2, -104(%rsp)
	vmulsd	%xmm6, %xmm2, %xmm8
	vmovsd	%xmm8, -96(%rsp)
	vmovq	%r10, %xmm4
	vmulsd	%xmm2, %xmm4, %xmm5
	vmovq	%xmm5, %rdi
	vmovsd	%xmm5, -88(%rsp)
	vmulsd	%xmm2, %xmm14, %xmm5
	vmovq	%xmm5, %rsi
	vmovsd	%xmm5, -80(%rsp)
	vmulsd	%xmm6, %xmm6, %xmm4
	vmovq	%r10, %xmm5
	vmulsd	%xmm5, %xmm5, %xmm0
	vaddsd	%xmm0, %xmm4, %xmm0
	vmulsd	%xmm14, %xmm14, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm4
	vmulsd	.LC1(%rip), %xmm2, %xmm0
	vmulsd	%xmm0, %xmm4, %xmm4
	vaddsd	48(%rdx), %xmm4, %xmm4
	vmovsd	%xmm4, -72(%rsp)
	vmovsd	%xmm3, -56(%rsp)
	vmulsd	%xmm7, %xmm3, %xmm0
	vmovsd	%xmm0, -48(%rsp)
	vmulsd	%xmm3, %xmm13, %xmm5
	vmovq	%xmm5, %r8
	vmovsd	%xmm5, -40(%rsp)
	vmulsd	%xmm3, %xmm10, %xmm5
	vmovq	%xmm5, %rdx
	vmovsd	%xmm5, -32(%rsp)
	vmulsd	%xmm7, %xmm7, %xmm5
	vmulsd	%xmm13, %xmm13, %xmm15
	vaddsd	%xmm15, %xmm5, %xmm15
	vmulsd	%xmm10, %xmm10, %xmm5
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
	vmulsd	%xmm8, %xmm14, %xmm14
	vmovsd	%xmm14, 16(%rsp)
	vaddsd	%xmm9, %xmm4, %xmm15
	vmulsd	%xmm6, %xmm15, %xmm15
	vmovsd	%xmm15, 24(%rsp)
	vmovsd	%xmm0, 40(%rsp)
	vmulsd	%xmm7, %xmm0, %xmm15
	vaddsd	%xmm12, %xmm15, %xmm15
	vmovsd	%xmm15, 48(%rsp)
	vmulsd	%xmm0, %xmm13, %xmm13
	vmovsd	%xmm13, 56(%rsp)
	vmulsd	%xmm0, %xmm10, %xmm10
	vmovsd	%xmm10, 64(%rsp)
	vaddsd	%xmm12, %xmm5, %xmm13
	vmulsd	%xmm7, %xmm13, %xmm13
	vmovsd	%xmm13, 72(%rsp)
	testq	%r11, %r11
	je	.L16
	cmpq	$0, (%r12)
	jne	.L17
	cmpq	$0, 8(%r12)
	jne	.L17
.L16:
	vmovsd	-112(%rsp), %xmm14
	vxorpd	%xmm10, %xmm10, %xmm10
	vcomisd	%xmm10, %xmm14
	jnb	.L63
	vsubsd	%xmm7, %xmm1, %xmm13
	vmovsd	-112(%rsp), %xmm14
	vsubsd	%xmm6, %xmm14, %xmm14
	vmulsd	%xmm3, %xmm13, %xmm10
	vmulsd	%xmm2, %xmm14, %xmm15
	vmulsd	%xmm13, %xmm0, %xmm0
	vmulsd	%xmm14, %xmm8, %xmm8
	vsubsd	%xmm8, %xmm0, %xmm0
	vaddsd	%xmm9, %xmm0, %xmm0
	vsubsd	%xmm12, %xmm0, %xmm0
	vsubsd	%xmm15, %xmm10, %xmm3
	vdivsd	%xmm3, %xmm0, %xmm0
	vsubsd	%xmm6, %xmm0, %xmm3
	vmulsd	%xmm15, %xmm3, %xmm3
	vaddsd	%xmm9, %xmm3, %xmm3
	vxorpd	%xmm2, %xmm2, %xmm2
	vcomisd	%xmm2, %xmm0
	jnb	.L64
	vxorpd	%xmm6, %xmm6, %xmm6
	vcomisd	%xmm6, %xmm1
	jb	.L57
	vsubsd	%xmm0, %xmm1, %xmm4
	vdivsd	%xmm4, %xmm10, %xmm15
	vmulsd	%xmm0, %xmm15, %xmm2
	vmovq	%r8, %xmm6
	vmulsd	%xmm13, %xmm6, %xmm8
	vdivsd	%xmm4, %xmm8, %xmm8
	vmovq	%rdx, %xmm6
	vmulsd	%xmm13, %xmm6, %xmm10
	vdivsd	%xmm4, %xmm10, %xmm10
	vmulsd	%xmm3, %xmm0, %xmm0
	vmulsd	%xmm12, %xmm7, %xmm7
	vsubsd	%xmm7, %xmm0, %xmm0
	vdivsd	%xmm4, %xmm0, %xmm0
	vmulsd	%xmm13, %xmm5, %xmm5
	vdivsd	%xmm4, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm0, %xmm0
	leaq	40(%rsp), %r10
	movq	%r9, %rcx
.L30:
	vmovsd	%xmm15, 88(%rsp)
	vmovsd	%xmm2, 96(%rsp)
	vmovsd	%xmm8, 104(%rsp)
	vmovsd	%xmm10, 112(%rsp)
	vmovsd	%xmm0, 120(%rsp)
	movl	$0, %edx
.L33:
	vmovsd	88(%rsp,%rdx), %xmm0
	vsubsd	(%rcx,%rdx), %xmm0, %xmm0
	vmulsd	%xmm1, %xmm0, %xmm0
	vaddsd	(%r10,%rdx), %xmm0, %xmm0
	vmovsd	%xmm0, (%rax,%rdx)
	addq	$8, %rdx
	cmpq	$40, %rdx
	jne	.L33
	jmp	.L34
.L17:
	vmovsd	-112(%rsp), %xmm6
	vxorpd	%xmm7, %xmm7, %xmm7
	vcomisd	%xmm7, %xmm6
	ja	.L65
	vxorpd	%xmm6, %xmm6, %xmm6
	vcomisd	%xmm1, %xmm6
	ja	.L66
	vmovsd	-112(%rsp), %xmm7
	vmulsd	%xmm7, %xmm1, %xmm4
	movl	$0, %edx
	leaq	-8(%rsp), %rdi
	leaq	40(%rsp), %rsi
	leaq	-104(%rsp), %rcx
	vsubsd	%xmm7, %xmm1, %xmm3
.L24:
	vmulsd	(%rdx,%rdi), %xmm1, %xmm0
	vmovsd	-112(%rsp), %xmm7
	vmulsd	(%rdx,%rsi), %xmm7, %xmm2
	vsubsd	%xmm2, %xmm0, %xmm0
	vmovsd	(%rdx,%r9), %xmm2
	vsubsd	(%rdx,%rcx), %xmm2, %xmm2
	vmulsd	%xmm4, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	vdivsd	%xmm3, %xmm0, %xmm0
	vmovsd	%xmm0, (%rax,%rdx)
	addq	$8, %rdx
	cmpq	$40, %rdx
	jne	.L24
	jmp	.L34
.L65:
	movl	$0, %edx
.L20:
	vmovsd	(%rdx,%r14), %xmm0
	vmovsd	%xmm0, (%rax,%rdx)
	addq	$8, %rdx
	cmpq	$40, %rdx
	jne	.L20
	jmp	.L34
.L66:
	movl	$0, %edx
.L23:
	vmovsd	40(%rsp,%rdx), %xmm0
	vmovsd	%xmm0, (%rax,%rdx)
	addq	$8, %rdx
	cmpq	$40, %rdx
	jne	.L23
	jmp	.L34
.L63:
	movl	$0, %edx
.L27:
	vmovsd	(%rdx,%r14), %xmm0
	vmovsd	%xmm0, (%rax,%rdx)
	addq	$8, %rdx
	cmpq	$40, %rdx
	jne	.L27
	jmp	.L34
.L64:
	vmovsd	-112(%rsp), %xmm7
	vsubsd	%xmm0, %xmm7, %xmm1
	vdivsd	%xmm1, %xmm15, %xmm15
	vmulsd	%xmm0, %xmm15, %xmm2
	vmovq	%rdi, %xmm5
	vmulsd	%xmm14, %xmm5, %xmm8
	vdivsd	%xmm1, %xmm8, %xmm8
	vmovq	%rsi, %xmm5
	vmulsd	%xmm14, %xmm5, %xmm10
	vdivsd	%xmm1, %xmm10, %xmm10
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
.L62:
	addq	$144, %rsp
	popq	%rbx
	popq	%rbp
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	ret
.L59:
	ret
	.size	spark_riemann, .-spark_riemann
	.section	.rodata.cst8,"aM",@progbits,8
	.align 8
.LC1:
	.long	0
	.long	1071644672
	.ident	"GCC: (GNU) 14.3.1 20250617 (Red Hat 14.3.1-2)"
	.section	.note.GNU-stack,"",@progbits

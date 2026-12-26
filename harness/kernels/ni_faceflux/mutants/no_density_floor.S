	.file	"hand_ni_faceflux.c"
	.text
	.globl	ni_faceflux
	.type	ni_faceflux, @function
ni_faceflux:
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbp
	pushq	%rbx
	subq	$368, %rsp
	vmovsd	%xmm0, -80(%rsp)
	cmpq	$-1, %rdi
	jl	.L1
	movq	%rdi, %r12
	movq	%rdx, %r14
	movq	%rcx, %r13
	vmovq	%xmm1, %rbp
	movq	%rsi, %rdx
	leaq	-40(%r8), %rbx
	movq	$-1, %r10
	vxorpd	%xmm14, %xmm14, %xmm14
	vmovapd	%xmm2, %xmm13
	vmovapd	%xmm3, %xmm5
	jmp	.L65
.L111:
	vmaxsd	%xmm14, %xmm0, %xmm0
	jmp	.L7
.L102:
	vmovsd	.LC0(%rip), %xmm6
	vmovsd	%xmm6, -104(%rsp)
	jmp	.L9
.L28:
	vmovsd	296(%rsp), %xmm2
	vmovsd	232(%rsp), %xmm1
	vminsd	%xmm1, %xmm2, %xmm3
	vmovsd	328(%rsp), %xmm7
	vminsd	%xmm7, %xmm3, %xmm0
	vmovsd	264(%rsp), %xmm9
	vminsd	%xmm9, %xmm0, %xmm3
	vmovsd	-80(%rsp), %xmm6
	vcomisd	%xmm3, %xmm6
	jbe	.L103
	movq	$0x000000000, (%rcx)
	movq	$0x000000000, 8(%rcx)
	movq	$0x000000000, 16(%rcx)
	movq	$0x000000000, 24(%rcx)
	movq	$0x000000000, 32(%rcx)
.L37:
	vucomisd	%xmm14, %xmm5
	jp	.L86
	jne	.L86
.L27:
	movl	$0, %eax
	.p2align 5
.L63:
	vmovsd	168(%rsp,%rax), %xmm0
	vmovsd	%xmm0, 296(%rsp,%rax)
	addq	$8, %rax
	cmpq	$56, %rax
	jne	.L63
	leaq	1(%r10), %rax
	addq	$56, %rdx
	addq	$40, %rbx
	cmpq	%r12, %r10
	je	.L1
	movq	%rax, %r10
.L65:
	movq	%rdx, %rsi
	vmovsd	200(%rdx), %xmm1
	vsubsd	88(%rdx), %xmm1, %xmm1
	vmovsd	256(%rdx), %xmm0
	vsubsd	32(%rdx), %xmm0, %xmm0
	vmovapd	%xmm1, %xmm2
	vxorpd	.LC2(%rip), %xmm1, %xmm3
	vcmpltsd	%xmm14, %xmm1, %xmm1
	vblendvpd	%xmm1, %xmm3, %xmm2, %xmm1
	vmovapd	%xmm0, %xmm2
	vxorpd	.LC2(%rip), %xmm0, %xmm3
	vcmpltsd	%xmm14, %xmm0, %xmm0
	vblendvpd	%xmm0, %xmm3, %xmm2, %xmm0
	vmaxsd	.LC3(%rip), %xmm0, %xmm0
	vdivsd	%xmm0, %xmm1, %xmm0
	vmovsd	.LC4(%rip), %xmm6
	vsubsd	%xmm0, %xmm6, %xmm0
	vdivsd	.LC5(%rip), %xmm0, %xmm0
	vmovsd	.LC0(%rip), %xmm6
	vcomisd	%xmm0, %xmm6
	ja	.L111
	vmovsd	.LC0(%rip), %xmm0
.L7:
	vmovsd	120(%rsi), %xmm2
	vcomisd	176(%rsi), %xmm2
	jbe	.L102
	vmovsd	152(%rsi), %xmm2
	vmulsd	144(%rsi), %xmm2, %xmm2
	vdivsd	%xmm2, %xmm1, %xmm1
	vmovsd	.LC6(%rip), %xmm2
	vsubsd	%xmm1, %xmm2, %xmm1
	vaddsd	%xmm1, %xmm1, %xmm1
	vmovsd	.LC0(%rip), %xmm3
	vmovapd	%xmm1, %xmm4
	vcmpltsd	%xmm3, %xmm1, %xmm1
	vblendvpd	%xmm1, %xmm4, %xmm3, %xmm2
	vmaxsd	%xmm2, %xmm0, %xmm1
	vmovapd	%xmm3, %xmm2
	vmovapd	%xmm1, %xmm3
	vcmpltsd	%xmm2, %xmm1, %xmm1
	vblendvpd	%xmm1, %xmm3, %xmm2, %xmm0
	vmovsd	%xmm0, -104(%rsp)
.L9:
	movq	%rdx, %rcx
	movl	$0, %edi
	vmovsd	.LC0(%rip), %xmm6
	vsubsd	-104(%rsp), %xmm6, %xmm6
	vmovsd	%xmm6, -96(%rsp)
	vmovq	%xmm13, %rax
	vmovsd	%xmm5, -88(%rsp)
.L20:
	vmovsd	(%rcx), %xmm1
	vmovsd	56(%rcx), %xmm0
	vmovsd	112(%rcx), %xmm13
	vmovsd	168(%rcx), %xmm6
	vmovsd	224(%rcx), %xmm12
	vmulsd	.LC7(%rip), %xmm13, %xmm4
	vaddsd	%xmm1, %xmm1, %xmm2
	vmulsd	.LC8(%rip), %xmm0, %xmm3
	vsubsd	%xmm3, %xmm2, %xmm2
	vaddsd	%xmm4, %xmm2, %xmm2
	vdivsd	.LC9(%rip), %xmm2, %xmm7
	vmovsd	%xmm7, -112(%rsp)
	vmulsd	.LC10(%rip), %xmm13, %xmm7
	vaddsd	%xmm6, %xmm6, %xmm2
	vsubsd	%xmm0, %xmm7, %xmm11
	vaddsd	%xmm2, %xmm11, %xmm11
	vdivsd	.LC9(%rip), %xmm11, %xmm11
	vaddsd	%xmm13, %xmm13, %xmm3
	vmulsd	.LC10(%rip), %xmm6, %xmm8
	vaddsd	%xmm3, %xmm8, %xmm8
	vsubsd	%xmm12, %xmm8, %xmm8
	vdivsd	.LC9(%rip), %xmm8, %xmm8
	vmulsd	.LC10(%rip), %xmm0, %xmm10
	vsubsd	%xmm1, %xmm10, %xmm10
	vaddsd	%xmm3, %xmm10, %xmm10
	vdivsd	.LC9(%rip), %xmm10, %xmm10
	vaddsd	%xmm0, %xmm0, %xmm5
	vaddsd	%xmm5, %xmm7, %xmm7
	vsubsd	%xmm6, %xmm7, %xmm7
	vdivsd	.LC9(%rip), %xmm7, %xmm7
	vmulsd	.LC8(%rip), %xmm6, %xmm9
	vsubsd	%xmm9, %xmm4, %xmm9
	vaddsd	%xmm12, %xmm12, %xmm4
	vaddsd	%xmm4, %xmm9, %xmm9
	vdivsd	.LC9(%rip), %xmm9, %xmm9
	vsubsd	%xmm5, %xmm1, %xmm5
	vaddsd	%xmm13, %xmm5, %xmm5
	vmulsd	.LC11(%rip), %xmm13, %xmm4
	vmulsd	.LC12(%rip), %xmm0, %xmm15
	vsubsd	%xmm15, %xmm1, %xmm1
	vaddsd	%xmm4, %xmm1, %xmm1
	vmulsd	%xmm5, %xmm5, %xmm5
	vmulsd	.LC13(%rip), %xmm5, %xmm5
	vmulsd	%xmm1, %xmm1, %xmm1
	vmovsd	.LC14(%rip), %xmm15
	vmulsd	%xmm15, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm5, %xmm1
	vsubsd	%xmm3, %xmm0, %xmm3
	vaddsd	%xmm6, %xmm3, %xmm3
	vsubsd	%xmm6, %xmm0, %xmm0
	vmulsd	%xmm3, %xmm3, %xmm3
	vmulsd	.LC13(%rip), %xmm3, %xmm3
	vmulsd	%xmm0, %xmm0, %xmm0
	vmulsd	%xmm15, %xmm0, %xmm0
	vaddsd	%xmm0, %xmm3, %xmm0
	vsubsd	%xmm2, %xmm13, %xmm2
	vaddsd	%xmm12, %xmm2, %xmm2
	vmulsd	.LC12(%rip), %xmm6, %xmm6
	vsubsd	%xmm6, %xmm4, %xmm4
	vaddsd	%xmm12, %xmm4, %xmm4
	vmulsd	%xmm2, %xmm2, %xmm2
	vmulsd	.LC13(%rip), %xmm2, %xmm2
	vmulsd	%xmm4, %xmm4, %xmm4
	vmulsd	%xmm15, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm3
	vsubsd	%xmm3, %xmm1, %xmm2
	vmovapd	%xmm2, %xmm4
	vxorpd	.LC2(%rip), %xmm2, %xmm5
	vcmpltsd	%xmm14, %xmm2, %xmm2
	vblendvpd	%xmm2, %xmm5, %xmm4, %xmm2
	vmovsd	.LC15(%rip), %xmm4
	vaddsd	%xmm4, %xmm1, %xmm1
	vdivsd	%xmm1, %xmm2, %xmm1
	vaddsd	.LC0(%rip), %xmm1, %xmm1
	vaddsd	%xmm4, %xmm0, %xmm0
	vdivsd	%xmm0, %xmm2, %xmm0
	vaddsd	%xmm4, %xmm3, %xmm4
	vdivsd	%xmm4, %xmm2, %xmm2
	vaddsd	.LC0(%rip), %xmm2, %xmm2
	vmovsd	.LC5(%rip), %xmm12
	vmulsd	%xmm12, %xmm1, %xmm3
	vaddsd	.LC0(%rip), %xmm0, %xmm0
	vmulsd	.LC16(%rip), %xmm0, %xmm0
	vmovsd	.LC17(%rip), %xmm4
	vmulsd	%xmm4, %xmm2, %xmm5
	vaddsd	%xmm0, %xmm3, %xmm6
	vaddsd	%xmm5, %xmm6, %xmm6
	vmulsd	%xmm4, %xmm1, %xmm4
	vmulsd	%xmm12, %xmm2, %xmm12
	vaddsd	%xmm4, %xmm0, %xmm1
	vaddsd	%xmm12, %xmm1, %xmm1
	vdivsd	%xmm1, %xmm4, %xmm4
	vmulsd	%xmm10, %xmm4, %xmm4
	vdivsd	%xmm1, %xmm0, %xmm2
	vmulsd	%xmm7, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm4, %xmm2
	vdivsd	%xmm1, %xmm12, %xmm1
	vmulsd	%xmm9, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm2, %xmm2
	vmovsd	-104(%rsp), %xmm7
	vmulsd	%xmm7, %xmm2, %xmm2
	vmulsd	-96(%rsp), %xmm13, %xmm1
	vaddsd	%xmm1, %xmm2, %xmm2
	vdivsd	%xmm6, %xmm3, %xmm3
	vmulsd	-112(%rsp), %xmm3, %xmm3
	vdivsd	%xmm6, %xmm0, %xmm0
	vmulsd	%xmm11, %xmm0, %xmm0
	vaddsd	%xmm0, %xmm3, %xmm0
	vdivsd	%xmm6, %xmm5, %xmm5
	vmulsd	%xmm8, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm0, %xmm0
	vmulsd	%xmm7, %xmm0, %xmm0
	vaddsd	%xmm0, %xmm1, %xmm1
	vsubsd	%xmm13, %xmm1, %xmm0
	vsubsd	%xmm2, %xmm13, %xmm3
	vmulsd	%xmm3, %xmm0, %xmm0
	vcmplesd	%xmm14, %xmm0, %xmm3
	vblendvpd	%xmm3, %xmm13, %xmm1, %xmm13
	vblendvpd	%xmm3, %xmm13, %xmm2, %xmm2
	vmovsd	%xmm2, 232(%rsp,%rdi)
	vmovsd	%xmm13, 168(%rsp,%rdi)
	addq	$8, %rcx
	addq	$8, %rdi
	cmpq	$56, %rdi
	jne	.L20
	vmovq	%rax, %xmm13
	vmovsd	-88(%rsp), %xmm5
	vcomisd	264(%rsp), %xmm13
	jbe	.L21
	movq	%rax, 264(%rsp)
.L21:
	vmovq	%rbp, %xmm6
	vcomisd	168(%rsp), %xmm6
	jbe	.L23
	movq	%rbp, 168(%rsp)
.L23:
	vcomisd	200(%rsp), %xmm13
	jbe	.L25
	vmovsd	%xmm13, 200(%rsp)
.L25:
	testq	%r10, %r10
	js	.L27
	movq	%rbx, %rcx
	movl	$0, %r15d
	testq	%r13, %r13
	je	.L28
	movl	$1, %r15d
	cmpq	$0, (%r14,%r10,8)
	jne	.L28
	cmpq	$0, 8(%r14,%r10,8)
	setne	%r15b
	movzbl	%r15b, %r15d
	jmp	.L28
.L103:
	vmulsd	336(%rsp), %xmm7, %xmm8
	vdivsd	%xmm2, %xmm8, %xmm8
	vsqrtsd	%xmm8, %xmm8, %xmm8
	vmulsd	272(%rsp), %xmm9, %xmm0
	vdivsd	%xmm1, %xmm0, %xmm0
	vsqrtsd	%xmm0, %xmm0, %xmm0
	vmovsd	304(%rsp), %xmm4
	vsubsd	%xmm8, %xmm4, %xmm10
	vmovsd	240(%rsp), %xmm6
	vsubsd	%xmm0, %xmm6, %xmm3
	vminsd	%xmm3, %xmm10, %xmm11
	vaddsd	%xmm4, %xmm8, %xmm8
	vaddsd	%xmm6, %xmm0, %xmm0
	vmaxsd	%xmm0, %xmm8, %xmm8
	vmovsd	%xmm2, -72(%rsp)
	vmulsd	%xmm4, %xmm2, %xmm0
	vmovsd	%xmm0, -64(%rsp)
	vmovsd	312(%rsp), %xmm0
	vmulsd	%xmm0, %xmm2, %xmm3
	vmovq	%xmm3, %r9
	vmovsd	%xmm3, -56(%rsp)
	vmovsd	320(%rsp), %xmm3
	vmulsd	%xmm3, %xmm2, %xmm15
	vmovq	%xmm15, %r11
	vmovsd	%xmm15, -48(%rsp)
	vmulsd	%xmm4, %xmm4, %xmm10
	vmulsd	%xmm0, %xmm0, %xmm0
	vaddsd	%xmm0, %xmm10, %xmm0
	vmulsd	%xmm3, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm0, %xmm0
	vmovsd	.LC18(%rip), %xmm15
	vmulsd	%xmm15, %xmm2, %xmm3
	vmulsd	%xmm3, %xmm0, %xmm0
	vaddsd	344(%rsp), %xmm0, %xmm0
	vmovsd	%xmm0, -40(%rsp)
	vmovsd	%xmm1, -24(%rsp)
	vmulsd	%xmm6, %xmm1, %xmm3
	vmovsd	%xmm3, -16(%rsp)
	vmovsd	248(%rsp), %xmm10
	vmulsd	%xmm10, %xmm1, %xmm3
	vmovq	%xmm3, %rdi
	vmovsd	%xmm3, -8(%rsp)
	vmovsd	256(%rsp), %xmm3
	vmulsd	%xmm3, %xmm1, %xmm12
	vmovq	%xmm12, %r8
	vmovsd	%xmm12, (%rsp)
	vmulsd	%xmm6, %xmm6, %xmm12
	vmulsd	%xmm10, %xmm10, %xmm10
	vaddsd	%xmm10, %xmm12, %xmm10
	vmulsd	%xmm3, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm10, %xmm3
	vmulsd	%xmm15, %xmm1, %xmm12
	vmulsd	%xmm12, %xmm3, %xmm3
	vaddsd	280(%rsp), %xmm3, %xmm3
	vmovsd	%xmm3, 8(%rsp)
	movl	$0, %eax
.L40:
	vmulsd	-72(%rsp,%rax), %xmm4, %xmm10
	vmovsd	%xmm10, 24(%rsp,%rax)
	addq	$8, %rax
	cmpq	$40, %rax
	jne	.L40
	vaddsd	32(%rsp), %xmm7, %xmm10
	vmovsd	%xmm10, 32(%rsp)
	vaddsd	%xmm0, %xmm7, %xmm10
	vmulsd	%xmm4, %xmm10, %xmm10
	vmovsd	%xmm10, 56(%rsp)
	movl	$0, %eax
.L41:
	vmulsd	-24(%rsp,%rax), %xmm6, %xmm10
	vmovsd	%xmm10, 72(%rsp,%rax)
	addq	$8, %rax
	cmpq	$40, %rax
	jne	.L41
	vaddsd	80(%rsp), %xmm9, %xmm10
	vmovsd	%xmm10, 80(%rsp)
	vaddsd	%xmm3, %xmm9, %xmm10
	vmulsd	%xmm6, %xmm10, %xmm10
	vmovsd	%xmm10, 104(%rsp)
	testl	%r15d, %r15d
	je	.L42
	movl	$0, %eax
	vcomisd	%xmm14, %xmm11
	jbe	.L104
.L45:
	vmovsd	24(%rsp,%rax), %xmm0
	vmovsd	%xmm0, (%rcx,%rax)
	addq	$8, %rax
	cmpq	$40, %rax
	jne	.L45
	jmp	.L37
.L104:
	vxorpd	%xmm0, %xmm0, %xmm0
	vcomisd	%xmm8, %xmm0
	ja	.L112
	vmulsd	%xmm8, %xmm11, %xmm3
	movl	$0, %eax
	leaq	24(%rsp), %r9
	leaq	72(%rsp), %r8
	leaq	-72(%rsp), %rdi
	vsubsd	%xmm11, %xmm8, %xmm2
.L50:
	vmulsd	(%rax,%r9), %xmm8, %xmm0
	vmulsd	(%rax,%r8), %xmm11, %xmm1
	vsubsd	%xmm1, %xmm0, %xmm0
	vmovsd	-24(%rsp,%rax), %xmm1
	vsubsd	(%rax,%rdi), %xmm1, %xmm1
	vmulsd	%xmm3, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vdivsd	%xmm2, %xmm0, %xmm0
	vmovsd	%xmm0, (%rcx,%rax)
	addq	$8, %rax
	cmpq	$40, %rax
	jne	.L50
	jmp	.L37
.L112:
	movl	$0, %eax
.L49:
	vmovsd	72(%rsp,%rax), %xmm0
	vmovsd	%xmm0, (%rcx,%rax)
	addq	$8, %rax
	cmpq	$40, %rax
	jne	.L49
	jmp	.L37
.L42:
	movl	$0, %eax
	vcomisd	%xmm14, %xmm11
	jb	.L106
.L53:
	vmovsd	24(%rsp,%rax), %xmm0
	vmovsd	%xmm0, (%rcx,%rax)
	addq	$8, %rax
	cmpq	$40, %rax
	jne	.L53
	jmp	.L37
.L106:
	vxorpd	%xmm10, %xmm10, %xmm10
	vcomisd	%xmm8, %xmm10
	ja	.L113
	vsubsd	%xmm4, %xmm11, %xmm12
	vmulsd	%xmm12, %xmm2, %xmm2
	vsubsd	%xmm6, %xmm8, %xmm15
	vmovsd	%xmm15, -104(%rsp)
	vmulsd	%xmm15, %xmm1, %xmm1
	vmulsd	%xmm1, %xmm6, %xmm10
	vmulsd	%xmm2, %xmm4, %xmm15
	vsubsd	%xmm15, %xmm10, %xmm10
	vaddsd	%xmm7, %xmm10, %xmm10
	vsubsd	%xmm9, %xmm10, %xmm10
	vsubsd	%xmm2, %xmm1, %xmm15
	vdivsd	%xmm15, %xmm10, %xmm10
	vsubsd	%xmm4, %xmm10, %xmm15
	vmulsd	%xmm2, %xmm15, %xmm15
	vaddsd	%xmm7, %xmm15, %xmm15
	vmovsd	%xmm15, -112(%rsp)
	movl	$0x000000000, %eax
	vmovq	%rax, %xmm15
	vcomisd	%xmm15, %xmm10
	jb	.L108
	vsubsd	%xmm10, %xmm11, %xmm1
	vdivsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, 120(%rsp)
	vmovq	%r9, %xmm6
	vmulsd	%xmm6, %xmm12, %xmm3
	vdivsd	%xmm1, %xmm3, %xmm3
	vmovsd	%xmm3, 136(%rsp)
	vmovq	%r11, %xmm6
	vmulsd	%xmm6, %xmm12, %xmm3
	vdivsd	%xmm1, %xmm3, %xmm3
	vmovsd	%xmm3, 144(%rsp)
	vmulsd	%xmm2, %xmm10, %xmm2
	vmovsd	%xmm2, 128(%rsp)
	vmulsd	%xmm0, %xmm12, %xmm12
	vmulsd	-112(%rsp), %xmm10, %xmm0
	vaddsd	%xmm0, %xmm12, %xmm12
	vmulsd	%xmm4, %xmm7, %xmm7
	vsubsd	%xmm7, %xmm12, %xmm0
	vdivsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, 152(%rsp)
	movl	$0, %eax
	leaq	-72(%rsp), %r8
	leaq	24(%rsp), %rdi
.L59:
	vmovsd	120(%rsp,%rax), %xmm0
	vsubsd	(%rax,%r8), %xmm0, %xmm0
	vmulsd	%xmm11, %xmm0, %xmm0
	vaddsd	(%rax,%rdi), %xmm0, %xmm0
	vmovsd	%xmm0, (%rcx,%rax)
	addq	$8, %rax
	cmpq	$40, %rax
	jne	.L59
	jmp	.L37
.L113:
	movl	$0, %eax
.L56:
	vmovsd	72(%rsp,%rax), %xmm0
	vmovsd	%xmm0, (%rcx,%rax)
	addq	$8, %rax
	cmpq	$40, %rax
	jne	.L56
	jmp	.L37
.L108:
	vsubsd	%xmm10, %xmm8, %xmm0
	vdivsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, 120(%rsp)
	vmovq	%rdi, %xmm4
	vmovsd	-104(%rsp), %xmm7
	vmulsd	%xmm7, %xmm4, %xmm2
	vdivsd	%xmm0, %xmm2, %xmm2
	vmovsd	%xmm2, 136(%rsp)
	vmovq	%r8, %xmm4
	vmulsd	%xmm7, %xmm4, %xmm2
	vdivsd	%xmm0, %xmm2, %xmm2
	vmovsd	%xmm2, 144(%rsp)
	vmulsd	%xmm1, %xmm10, %xmm1
	vmovsd	%xmm1, 128(%rsp)
	vmulsd	%xmm7, %xmm3, %xmm1
	vmulsd	-112(%rsp), %xmm10, %xmm10
	vaddsd	%xmm10, %xmm1, %xmm1
	vmulsd	%xmm6, %xmm9, %xmm9
	vsubsd	%xmm9, %xmm1, %xmm1
	vdivsd	%xmm0, %xmm1, %xmm0
	vmovsd	%xmm0, 152(%rsp)
	movl	$0, %eax
	leaq	-24(%rsp), %r8
	leaq	72(%rsp), %rdi
.L60:
	vmovsd	120(%rsp,%rax), %xmm0
	vsubsd	(%rax,%r8), %xmm0, %xmm0
	vmulsd	%xmm8, %xmm0, %xmm0
	vaddsd	(%rax,%rdi), %xmm0, %xmm0
	vmovsd	%xmm0, (%rcx,%rax)
	addq	$8, %rax
	cmpq	$40, %rax
	jne	.L60
	jmp	.L37
.L86:
	vmovsd	64(%rsi), %xmm2
	vmovsd	120(%rsi), %xmm0
	vsubsd	%xmm0, %xmm2, %xmm1
	vmaxsd	%xmm14, %xmm1, %xmm1
	vmulsd	%xmm5, %xmm1, %xmm1
	vmovsd	56(%rsi), %xmm3
	vmovsd	%xmm3, 72(%rsp)
	vmulsd	%xmm3, %xmm2, %xmm4
	vmovsd	%xmm4, 80(%rsp)
	vmovsd	72(%rsi), %xmm6
	vmulsd	%xmm6, %xmm3, %xmm4
	vmovsd	%xmm4, 88(%rsp)
	vmovsd	80(%rsi), %xmm4
	vmulsd	%xmm4, %xmm3, %xmm7
	vmovsd	%xmm7, 96(%rsp)
	vmulsd	%xmm2, %xmm2, %xmm2
	vmulsd	%xmm6, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm2, %xmm2
	vmulsd	%xmm4, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2
	vmovsd	.LC18(%rip), %xmm4
	vmulsd	%xmm4, %xmm3, %xmm3
	vmulsd	%xmm3, %xmm2, %xmm2
	vaddsd	104(%rsi), %xmm2, %xmm2
	vmovsd	%xmm2, 104(%rsp)
	vmovsd	112(%rsi), %xmm2
	vmovsd	%xmm2, 120(%rsp)
	vmulsd	%xmm2, %xmm0, %xmm3
	vmovsd	%xmm3, 128(%rsp)
	vmovsd	128(%rsi), %xmm6
	vmulsd	%xmm6, %xmm2, %xmm3
	vmovsd	%xmm3, 136(%rsp)
	vmovsd	136(%rsi), %xmm3
	vmulsd	%xmm3, %xmm2, %xmm7
	vmovsd	%xmm7, 144(%rsp)
	vmulsd	%xmm0, %xmm0, %xmm0
	vmulsd	%xmm6, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm0, %xmm0
	vmulsd	%xmm3, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm0, %xmm0
	vmulsd	%xmm4, %xmm2, %xmm2
	vmulsd	%xmm2, %xmm0, %xmm0
	vaddsd	160(%rsi), %xmm0, %xmm0
	vmovsd	%xmm0, 152(%rsp)
	movl	$0, %eax
	leaq	120(%rsp), %rsi
.L62:
	vmovsd	72(%rsp,%rax), %xmm0
	vsubsd	(%rax,%rsi), %xmm0, %xmm0
	vmulsd	%xmm1, %xmm0, %xmm0
	vaddsd	(%rcx,%rax), %xmm0, %xmm0
	vmovsd	%xmm0, (%rcx,%rax)
	addq	$8, %rax
	cmpq	$40, %rax
	jne	.L62
	jmp	.L27
.L1:
	addq	$368, %rsp
	popq	%rbx
	popq	%rbp
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	ret
	.size	ni_faceflux, .-ni_faceflux
	.section	.rodata.cst8,"aM",@progbits,8
	.align 8
.LC0:
	.long	0
	.long	1072693248
	.section	.rodata.cst16,"aM",@progbits,16
	.align 16
.LC2:
	.long	0
	.long	-2147483648
	.long	0
	.long	0
	.section	.rodata.cst8
	.align 8
.LC3:
	.long	1322828606
	.long	727809917
	.align 8
.LC4:
	.long	858993459
	.long	1072378675
	.align 8
.LC5:
	.long	-1717986918
	.long	1069128089
	.align 8
.LC6:
	.long	0
	.long	1072168960
	.align 8
.LC7:
	.long	0
	.long	1076232192
	.align 8
.LC8:
	.long	0
	.long	1075576832
	.align 8
.LC9:
	.long	0
	.long	1075314688
	.align 8
.LC10:
	.long	0
	.long	1075052544
	.align 8
.LC11:
	.long	0
	.long	1074266112
	.align 8
.LC12:
	.long	0
	.long	1074790400
	.align 8
.LC13:
	.long	1431655765
	.long	1072780629
	.align 8
.LC14:
	.long	0
	.long	1070596096
	.align 8
.LC15:
	.long	-1825755534
	.long	947209348
	.align 8
.LC16:
	.long	858993459
	.long	1071854387
	.align 8
.LC17:
	.long	858993459
	.long	1070805811
	.align 8
.LC18:
	.long	0
	.long	1071644672
	.ident	"GCC: (GNU) 14.3.1 20250617 (Red Hat 14.3.1-2)"
	.section	.note.GNU-stack,"",@progbits

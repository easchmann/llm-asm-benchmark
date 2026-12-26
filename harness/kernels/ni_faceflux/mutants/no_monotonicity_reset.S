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
	vmovq	%xmm2, %r11
	movq	%rsi, %rdx
	leaq	-40(%r8), %rbp
	movq	$-1, %r10
	vxorpd	%xmm14, %xmm14, %xmm14
	vmovapd	%xmm1, %xmm13
	vmovapd	%xmm3, %xmm1
	jmp	.L66
.L112:
	vmaxsd	%xmm14, %xmm0, %xmm0
	jmp	.L7
.L103:
	vmovsd	.LC0(%rip), %xmm3
	vmovsd	%xmm3, -104(%rsp)
	jmp	.L9
.L29:
	vmovsd	296(%rsp), %xmm3
	vmovsd	232(%rsp), %xmm2
	vminsd	%xmm2, %xmm3, %xmm4
	vmovsd	328(%rsp), %xmm7
	vminsd	%xmm7, %xmm4, %xmm0
	vmovsd	264(%rsp), %xmm9
	vminsd	%xmm9, %xmm0, %xmm4
	vmovsd	-80(%rsp), %xmm6
	vcomisd	%xmm4, %xmm6
	jbe	.L104
	movq	$0x000000000, (%rcx)
	movq	$0x000000000, 8(%rcx)
	movq	$0x000000000, 16(%rcx)
	movq	$0x000000000, 24(%rcx)
	movq	$0x000000000, 32(%rcx)
.L38:
	vucomisd	%xmm14, %xmm1
	jp	.L87
	jne	.L87
.L28:
	movl	$0, %eax
	.p2align 5
.L64:
	vmovsd	168(%rsp,%rax), %xmm0
	vmovsd	%xmm0, 296(%rsp,%rax)
	addq	$8, %rax
	cmpq	$56, %rax
	jne	.L64
	leaq	1(%r10), %rax
	addq	$56, %rdx
	addq	$40, %rbp
	cmpq	%r12, %r10
	je	.L1
	movq	%rax, %r10
.L66:
	movq	%rdx, %rsi
	vmovsd	200(%rdx), %xmm2
	vsubsd	88(%rdx), %xmm2, %xmm2
	vmovsd	256(%rdx), %xmm0
	vsubsd	32(%rdx), %xmm0, %xmm0
	vmovapd	%xmm2, %xmm3
	vxorpd	.LC2(%rip), %xmm2, %xmm4
	vcmpltsd	%xmm14, %xmm2, %xmm2
	vblendvpd	%xmm2, %xmm4, %xmm3, %xmm2
	vmovapd	%xmm0, %xmm3
	vxorpd	.LC2(%rip), %xmm0, %xmm4
	vcmpltsd	%xmm14, %xmm0, %xmm0
	vblendvpd	%xmm0, %xmm4, %xmm3, %xmm0
	vmaxsd	.LC3(%rip), %xmm0, %xmm0
	vdivsd	%xmm0, %xmm2, %xmm0
	vmovsd	.LC4(%rip), %xmm3
	vsubsd	%xmm0, %xmm3, %xmm0
	vdivsd	.LC5(%rip), %xmm0, %xmm0
	vmovsd	.LC0(%rip), %xmm3
	vcomisd	%xmm0, %xmm3
	ja	.L112
	vmovsd	.LC0(%rip), %xmm0
.L7:
	vmovsd	120(%rsi), %xmm3
	vcomisd	176(%rsi), %xmm3
	jbe	.L103
	vmovsd	152(%rsi), %xmm3
	vmulsd	144(%rsi), %xmm3, %xmm3
	vdivsd	%xmm3, %xmm2, %xmm2
	vmovsd	.LC6(%rip), %xmm3
	vsubsd	%xmm2, %xmm3, %xmm2
	vaddsd	%xmm2, %xmm2, %xmm2
	vmovsd	.LC0(%rip), %xmm4
	vmovapd	%xmm2, %xmm5
	vcmpltsd	%xmm4, %xmm2, %xmm2
	vblendvpd	%xmm2, %xmm5, %xmm4, %xmm3
	vmaxsd	%xmm3, %xmm0, %xmm2
	vmovapd	%xmm4, %xmm3
	vmovapd	%xmm2, %xmm4
	vcmpltsd	%xmm3, %xmm2, %xmm2
	vblendvpd	%xmm2, %xmm4, %xmm3, %xmm0
	vmovsd	%xmm0, -104(%rsp)
.L9:
	movq	%rdx, %rax
	movl	$0, %ecx
	vmovsd	.LC9(%rip), %xmm15
	vmovsd	.LC0(%rip), %xmm3
	vsubsd	-104(%rsp), %xmm3, %xmm3
	vmovsd	%xmm3, -96(%rsp)
	vmovq	%xmm13, %rbx
	vmovsd	%xmm1, -88(%rsp)
.L19:
	vmovsd	(%rax), %xmm1
	vmovsd	56(%rax), %xmm0
	vmovsd	112(%rax), %xmm3
	vmovsd	168(%rax), %xmm6
	vmovsd	224(%rax), %xmm11
	vmulsd	.LC7(%rip), %xmm3, %xmm5
	vaddsd	%xmm1, %xmm1, %xmm2
	vmulsd	.LC8(%rip), %xmm0, %xmm4
	vsubsd	%xmm4, %xmm2, %xmm2
	vaddsd	%xmm5, %xmm2, %xmm2
	vdivsd	%xmm15, %xmm2, %xmm7
	vmovsd	%xmm7, -120(%rsp)
	vmulsd	.LC10(%rip), %xmm3, %xmm7
	vaddsd	%xmm6, %xmm6, %xmm2
	vsubsd	%xmm0, %xmm7, %xmm4
	vaddsd	%xmm2, %xmm4, %xmm4
	vdivsd	%xmm15, %xmm4, %xmm4
	vmovsd	%xmm4, -112(%rsp)
	vaddsd	%xmm3, %xmm3, %xmm4
	vmulsd	.LC10(%rip), %xmm6, %xmm8
	vaddsd	%xmm4, %xmm8, %xmm8
	vsubsd	%xmm11, %xmm8, %xmm8
	vdivsd	%xmm15, %xmm8, %xmm8
	vmulsd	.LC10(%rip), %xmm0, %xmm10
	vsubsd	%xmm1, %xmm10, %xmm10
	vaddsd	%xmm4, %xmm10, %xmm10
	vdivsd	%xmm15, %xmm10, %xmm10
	vaddsd	%xmm0, %xmm0, %xmm12
	vaddsd	%xmm12, %xmm7, %xmm7
	vsubsd	%xmm6, %xmm7, %xmm7
	vdivsd	%xmm15, %xmm7, %xmm7
	vmulsd	.LC8(%rip), %xmm6, %xmm9
	vsubsd	%xmm9, %xmm5, %xmm9
	vaddsd	%xmm11, %xmm11, %xmm5
	vaddsd	%xmm5, %xmm9, %xmm9
	vdivsd	%xmm15, %xmm9, %xmm9
	vsubsd	%xmm12, %xmm1, %xmm12
	vaddsd	%xmm3, %xmm12, %xmm12
	vmulsd	.LC11(%rip), %xmm3, %xmm5
	vmulsd	.LC12(%rip), %xmm0, %xmm13
	vsubsd	%xmm13, %xmm1, %xmm1
	vaddsd	%xmm5, %xmm1, %xmm1
	vmulsd	%xmm12, %xmm12, %xmm12
	vmulsd	.LC13(%rip), %xmm12, %xmm12
	vmulsd	%xmm1, %xmm1, %xmm1
	vmovsd	.LC14(%rip), %xmm13
	vmulsd	%xmm13, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm12, %xmm1
	vsubsd	%xmm4, %xmm0, %xmm4
	vaddsd	%xmm6, %xmm4, %xmm4
	vsubsd	%xmm6, %xmm0, %xmm0
	vmulsd	%xmm4, %xmm4, %xmm4
	vmulsd	.LC13(%rip), %xmm4, %xmm4
	vmulsd	%xmm0, %xmm0, %xmm0
	vmulsd	%xmm13, %xmm0, %xmm0
	vaddsd	%xmm0, %xmm4, %xmm0
	vsubsd	%xmm2, %xmm3, %xmm2
	vaddsd	%xmm11, %xmm2, %xmm2
	vmulsd	.LC12(%rip), %xmm6, %xmm6
	vsubsd	%xmm6, %xmm5, %xmm5
	vaddsd	%xmm11, %xmm5, %xmm5
	vmulsd	%xmm2, %xmm2, %xmm2
	vmulsd	.LC13(%rip), %xmm2, %xmm2
	vmulsd	%xmm5, %xmm5, %xmm5
	vmulsd	%xmm13, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2
	vsubsd	%xmm2, %xmm1, %xmm4
	vmovapd	%xmm4, %xmm5
	vxorpd	.LC2(%rip), %xmm4, %xmm6
	vcmpltsd	%xmm14, %xmm4, %xmm4
	vblendvpd	%xmm4, %xmm6, %xmm5, %xmm4
	vmovsd	.LC15(%rip), %xmm5
	vaddsd	%xmm5, %xmm1, %xmm1
	vdivsd	%xmm1, %xmm4, %xmm1
	vaddsd	.LC0(%rip), %xmm1, %xmm1
	vaddsd	%xmm5, %xmm0, %xmm0
	vdivsd	%xmm0, %xmm4, %xmm0
	vaddsd	%xmm5, %xmm2, %xmm5
	vdivsd	%xmm5, %xmm4, %xmm5
	vaddsd	.LC0(%rip), %xmm5, %xmm5
	vmovsd	.LC5(%rip), %xmm12
	vmulsd	%xmm12, %xmm1, %xmm4
	vaddsd	.LC0(%rip), %xmm0, %xmm0
	vmulsd	.LC16(%rip), %xmm0, %xmm0
	vmovsd	.LC17(%rip), %xmm2
	vmulsd	%xmm2, %xmm5, %xmm6
	vaddsd	%xmm0, %xmm4, %xmm11
	vaddsd	%xmm6, %xmm11, %xmm11
	vmulsd	%xmm2, %xmm1, %xmm2
	vmulsd	%xmm12, %xmm5, %xmm12
	vaddsd	%xmm2, %xmm0, %xmm1
	vaddsd	%xmm12, %xmm1, %xmm1
	vdivsd	%xmm1, %xmm2, %xmm2
	vmulsd	%xmm10, %xmm2, %xmm2
	vdivsd	%xmm1, %xmm0, %xmm5
	vmulsd	%xmm7, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2
	vdivsd	%xmm1, %xmm12, %xmm1
	vmulsd	%xmm9, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm2, %xmm2
	vmovsd	-104(%rsp), %xmm7
	vmulsd	%xmm7, %xmm2, %xmm2
	vmulsd	-96(%rsp), %xmm3, %xmm3
	vdivsd	%xmm11, %xmm4, %xmm4
	vmulsd	-120(%rsp), %xmm4, %xmm4
	vdivsd	%xmm11, %xmm0, %xmm0
	vmulsd	-112(%rsp), %xmm0, %xmm0
	vaddsd	%xmm0, %xmm4, %xmm0
	vdivsd	%xmm11, %xmm6, %xmm6
	vmulsd	%xmm8, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm0, %xmm0
	vmulsd	%xmm7, %xmm0, %xmm0
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	%xmm2, 232(%rsp,%rcx)
	vaddsd	%xmm0, %xmm3, %xmm3
	vmovsd	%xmm3, 168(%rsp,%rcx)
	addq	$8, %rax
	addq	$8, %rcx
	cmpq	$56, %rcx
	jne	.L19
	vmovq	%rbx, %xmm13
	vmovsd	-88(%rsp), %xmm1
	vcomisd	232(%rsp), %xmm13
	jbe	.L20
	movq	%rbx, 232(%rsp)
.L20:
	vmovq	%r11, %xmm3
	vcomisd	264(%rsp), %xmm3
	jbe	.L22
	movq	%r11, 264(%rsp)
.L22:
	vcomisd	168(%rsp), %xmm13
	jbe	.L24
	vmovsd	%xmm13, 168(%rsp)
.L24:
	vmovq	%r11, %xmm3
	vcomisd	200(%rsp), %xmm3
	jbe	.L26
	movq	%r11, 200(%rsp)
.L26:
	testq	%r10, %r10
	js	.L28
	movq	%rbp, %rcx
	movl	$0, %r15d
	testq	%r13, %r13
	je	.L29
	movl	$1, %r15d
	cmpq	$0, (%r14,%r10,8)
	jne	.L29
	cmpq	$0, 8(%r14,%r10,8)
	setne	%r15b
	movzbl	%r15b, %r15d
	jmp	.L29
.L104:
	vmulsd	336(%rsp), %xmm7, %xmm8
	vdivsd	%xmm3, %xmm8, %xmm8
	vsqrtsd	%xmm8, %xmm8, %xmm8
	vmulsd	272(%rsp), %xmm9, %xmm0
	vdivsd	%xmm2, %xmm0, %xmm0
	vsqrtsd	%xmm0, %xmm0, %xmm0
	vmovsd	304(%rsp), %xmm5
	vsubsd	%xmm8, %xmm5, %xmm11
	vmovsd	240(%rsp), %xmm6
	vsubsd	%xmm0, %xmm6, %xmm4
	vminsd	%xmm4, %xmm11, %xmm10
	vaddsd	%xmm5, %xmm8, %xmm8
	vaddsd	%xmm6, %xmm0, %xmm0
	vmaxsd	%xmm0, %xmm8, %xmm8
	vmovsd	%xmm3, -72(%rsp)
	vmulsd	%xmm5, %xmm3, %xmm0
	vmovsd	%xmm0, -64(%rsp)
	vmovsd	312(%rsp), %xmm0
	vmulsd	%xmm0, %xmm3, %xmm4
	vmovq	%xmm4, %r9
	vmovsd	%xmm4, -56(%rsp)
	vmovsd	320(%rsp), %xmm4
	vmulsd	%xmm4, %xmm3, %xmm15
	vmovq	%xmm15, %rbx
	vmovsd	%xmm15, -48(%rsp)
	vmulsd	%xmm5, %xmm5, %xmm11
	vmulsd	%xmm0, %xmm0, %xmm0
	vaddsd	%xmm0, %xmm11, %xmm0
	vmulsd	%xmm4, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0
	vmovsd	.LC18(%rip), %xmm15
	vmulsd	%xmm15, %xmm3, %xmm4
	vmulsd	%xmm4, %xmm0, %xmm0
	vaddsd	344(%rsp), %xmm0, %xmm0
	vmovsd	%xmm0, -40(%rsp)
	vmovsd	%xmm2, -24(%rsp)
	vmulsd	%xmm6, %xmm2, %xmm4
	vmovsd	%xmm4, -16(%rsp)
	vmovsd	248(%rsp), %xmm11
	vmulsd	%xmm11, %xmm2, %xmm4
	vmovq	%xmm4, %rdi
	vmovsd	%xmm4, -8(%rsp)
	vmovsd	256(%rsp), %xmm4
	vmulsd	%xmm4, %xmm2, %xmm12
	vmovq	%xmm12, %r8
	vmovsd	%xmm12, (%rsp)
	vmulsd	%xmm6, %xmm6, %xmm12
	vmulsd	%xmm11, %xmm11, %xmm11
	vaddsd	%xmm11, %xmm12, %xmm11
	vmulsd	%xmm4, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm11, %xmm4
	vmulsd	%xmm15, %xmm2, %xmm12
	vmulsd	%xmm12, %xmm4, %xmm4
	vaddsd	280(%rsp), %xmm4, %xmm4
	vmovsd	%xmm4, 8(%rsp)
	movl	$0, %eax
.L41:
	vmulsd	-72(%rsp,%rax), %xmm5, %xmm11
	vmovsd	%xmm11, 24(%rsp,%rax)
	addq	$8, %rax
	cmpq	$40, %rax
	jne	.L41
	vaddsd	32(%rsp), %xmm7, %xmm11
	vmovsd	%xmm11, 32(%rsp)
	vaddsd	%xmm0, %xmm7, %xmm11
	vmulsd	%xmm5, %xmm11, %xmm11
	vmovsd	%xmm11, 56(%rsp)
	movl	$0, %eax
.L42:
	vmulsd	-24(%rsp,%rax), %xmm6, %xmm11
	vmovsd	%xmm11, 72(%rsp,%rax)
	addq	$8, %rax
	cmpq	$40, %rax
	jne	.L42
	vaddsd	80(%rsp), %xmm9, %xmm11
	vmovsd	%xmm11, 80(%rsp)
	vaddsd	%xmm4, %xmm9, %xmm11
	vmulsd	%xmm6, %xmm11, %xmm11
	vmovsd	%xmm11, 104(%rsp)
	testl	%r15d, %r15d
	je	.L43
	movl	$0, %eax
	vcomisd	%xmm14, %xmm10
	jbe	.L105
.L46:
	vmovsd	24(%rsp,%rax), %xmm0
	vmovsd	%xmm0, (%rcx,%rax)
	addq	$8, %rax
	cmpq	$40, %rax
	jne	.L46
	jmp	.L38
.L105:
	vxorpd	%xmm0, %xmm0, %xmm0
	vcomisd	%xmm8, %xmm0
	ja	.L113
	vmulsd	%xmm8, %xmm10, %xmm4
	movl	$0, %eax
	leaq	24(%rsp), %r9
	leaq	72(%rsp), %r8
	leaq	-72(%rsp), %rdi
	vsubsd	%xmm10, %xmm8, %xmm3
.L51:
	vmulsd	(%rax,%r9), %xmm8, %xmm0
	vmulsd	(%rax,%r8), %xmm10, %xmm2
	vsubsd	%xmm2, %xmm0, %xmm0
	vmovsd	-24(%rsp,%rax), %xmm2
	vsubsd	(%rax,%rdi), %xmm2, %xmm2
	vmulsd	%xmm4, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	vdivsd	%xmm3, %xmm0, %xmm0
	vmovsd	%xmm0, (%rcx,%rax)
	addq	$8, %rax
	cmpq	$40, %rax
	jne	.L51
	jmp	.L38
.L113:
	movl	$0, %eax
.L50:
	vmovsd	72(%rsp,%rax), %xmm0
	vmovsd	%xmm0, (%rcx,%rax)
	addq	$8, %rax
	cmpq	$40, %rax
	jne	.L50
	jmp	.L38
.L43:
	movl	$0, %eax
	vcomisd	%xmm14, %xmm10
	jb	.L107
.L54:
	vmovsd	24(%rsp,%rax), %xmm0
	vmovsd	%xmm0, (%rcx,%rax)
	addq	$8, %rax
	cmpq	$40, %rax
	jne	.L54
	jmp	.L38
.L107:
	vxorpd	%xmm11, %xmm11, %xmm11
	vcomisd	%xmm8, %xmm11
	ja	.L114
	vsubsd	%xmm5, %xmm10, %xmm12
	vmulsd	%xmm12, %xmm3, %xmm3
	vsubsd	%xmm6, %xmm8, %xmm15
	vmovsd	%xmm15, -112(%rsp)
	vmulsd	%xmm15, %xmm2, %xmm2
	vmulsd	%xmm2, %xmm6, %xmm11
	vmulsd	%xmm3, %xmm5, %xmm15
	vsubsd	%xmm15, %xmm11, %xmm11
	vaddsd	%xmm7, %xmm11, %xmm11
	vsubsd	%xmm9, %xmm11, %xmm11
	vsubsd	%xmm3, %xmm2, %xmm15
	vdivsd	%xmm15, %xmm11, %xmm11
	vsubsd	%xmm5, %xmm11, %xmm15
	vmulsd	%xmm3, %xmm15, %xmm15
	vaddsd	%xmm7, %xmm15, %xmm15
	vmovsd	%xmm15, -120(%rsp)
	movl	$0x000000000, %eax
	vmovq	%rax, %xmm15
	vcomisd	%xmm15, %xmm11
	jb	.L109
	vsubsd	%xmm11, %xmm10, %xmm2
	vdivsd	%xmm2, %xmm3, %xmm3
	vmovsd	%xmm3, 120(%rsp)
	vmovq	%r9, %xmm6
	vmulsd	%xmm6, %xmm12, %xmm4
	vdivsd	%xmm2, %xmm4, %xmm4
	vmovsd	%xmm4, 136(%rsp)
	vmovq	%rbx, %xmm6
	vmulsd	%xmm6, %xmm12, %xmm4
	vdivsd	%xmm2, %xmm4, %xmm4
	vmovsd	%xmm4, 144(%rsp)
	vmulsd	%xmm3, %xmm11, %xmm3
	vmovsd	%xmm3, 128(%rsp)
	vmulsd	%xmm0, %xmm12, %xmm12
	vmulsd	-120(%rsp), %xmm11, %xmm0
	vaddsd	%xmm0, %xmm12, %xmm12
	vmulsd	%xmm5, %xmm7, %xmm7
	vsubsd	%xmm7, %xmm12, %xmm0
	vdivsd	%xmm2, %xmm0, %xmm0
	vmovsd	%xmm0, 152(%rsp)
	movl	$0, %eax
	leaq	-72(%rsp), %r8
	leaq	24(%rsp), %rdi
.L60:
	vmovsd	120(%rsp,%rax), %xmm0
	vsubsd	(%rax,%r8), %xmm0, %xmm0
	vmulsd	%xmm10, %xmm0, %xmm0
	vaddsd	(%rax,%rdi), %xmm0, %xmm0
	vmovsd	%xmm0, (%rcx,%rax)
	addq	$8, %rax
	cmpq	$40, %rax
	jne	.L60
	jmp	.L38
.L114:
	movl	$0, %eax
.L57:
	vmovsd	72(%rsp,%rax), %xmm0
	vmovsd	%xmm0, (%rcx,%rax)
	addq	$8, %rax
	cmpq	$40, %rax
	jne	.L57
	jmp	.L38
.L109:
	vsubsd	%xmm11, %xmm8, %xmm0
	vdivsd	%xmm0, %xmm2, %xmm2
	vmovsd	%xmm2, 120(%rsp)
	vmovq	%rdi, %xmm3
	vmovsd	-112(%rsp), %xmm7
	vmulsd	%xmm7, %xmm3, %xmm3
	vdivsd	%xmm0, %xmm3, %xmm3
	vmovsd	%xmm3, 136(%rsp)
	vmovq	%r8, %xmm3
	vmulsd	%xmm7, %xmm3, %xmm3
	vdivsd	%xmm0, %xmm3, %xmm3
	vmovsd	%xmm3, 144(%rsp)
	vmulsd	%xmm2, %xmm11, %xmm2
	vmovsd	%xmm2, 128(%rsp)
	vmulsd	%xmm7, %xmm4, %xmm2
	vmulsd	-120(%rsp), %xmm11, %xmm11
	vaddsd	%xmm11, %xmm2, %xmm2
	vmulsd	%xmm6, %xmm9, %xmm9
	vsubsd	%xmm9, %xmm2, %xmm2
	vdivsd	%xmm0, %xmm2, %xmm0
	vmovsd	%xmm0, 152(%rsp)
	movl	$0, %eax
	leaq	-24(%rsp), %r8
	leaq	72(%rsp), %rdi
.L61:
	vmovsd	120(%rsp,%rax), %xmm0
	vsubsd	(%rax,%r8), %xmm0, %xmm0
	vmulsd	%xmm8, %xmm0, %xmm0
	vaddsd	(%rax,%rdi), %xmm0, %xmm0
	vmovsd	%xmm0, (%rcx,%rax)
	addq	$8, %rax
	cmpq	$40, %rax
	jne	.L61
	jmp	.L38
.L87:
	vmovsd	64(%rsi), %xmm3
	vmovsd	120(%rsi), %xmm0
	vsubsd	%xmm0, %xmm3, %xmm2
	vmaxsd	%xmm14, %xmm2, %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vmovsd	56(%rsi), %xmm4
	vmovsd	%xmm4, 72(%rsp)
	vmulsd	%xmm4, %xmm3, %xmm5
	vmovsd	%xmm5, 80(%rsp)
	vmovsd	72(%rsi), %xmm6
	vmulsd	%xmm6, %xmm4, %xmm5
	vmovsd	%xmm5, 88(%rsp)
	vmovsd	80(%rsi), %xmm5
	vmulsd	%xmm5, %xmm4, %xmm7
	vmovsd	%xmm7, 96(%rsp)
	vmulsd	%xmm3, %xmm3, %xmm3
	vmulsd	%xmm6, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm3, %xmm3
	vmulsd	%xmm5, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm3, %xmm3
	vmovsd	.LC18(%rip), %xmm5
	vmulsd	%xmm5, %xmm4, %xmm4
	vmulsd	%xmm4, %xmm3, %xmm3
	vaddsd	104(%rsi), %xmm3, %xmm3
	vmovsd	%xmm3, 104(%rsp)
	vmovsd	112(%rsi), %xmm3
	vmovsd	%xmm3, 120(%rsp)
	vmulsd	%xmm3, %xmm0, %xmm4
	vmovsd	%xmm4, 128(%rsp)
	vmovsd	128(%rsi), %xmm6
	vmulsd	%xmm6, %xmm3, %xmm4
	vmovsd	%xmm4, 136(%rsp)
	vmovsd	136(%rsi), %xmm4
	vmulsd	%xmm4, %xmm3, %xmm7
	vmovsd	%xmm7, 144(%rsp)
	vmulsd	%xmm0, %xmm0, %xmm0
	vmulsd	%xmm6, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm0, %xmm0
	vmulsd	%xmm4, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0
	vmulsd	%xmm5, %xmm3, %xmm3
	vmulsd	%xmm3, %xmm0, %xmm0
	vaddsd	160(%rsi), %xmm0, %xmm0
	vmovsd	%xmm0, 152(%rsp)
	movl	$0, %eax
	leaq	120(%rsp), %rsi
.L63:
	vmovsd	72(%rsp,%rax), %xmm0
	vsubsd	(%rax,%rsi), %xmm0, %xmm0
	vmulsd	%xmm2, %xmm0, %xmm0
	vaddsd	(%rcx,%rax), %xmm0, %xmm0
	vmovsd	%xmm0, (%rcx,%rax)
	addq	$8, %rax
	cmpq	$40, %rax
	jne	.L63
	jmp	.L28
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

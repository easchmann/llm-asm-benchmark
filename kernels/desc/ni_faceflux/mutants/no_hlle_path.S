	.file	"hand_ni_faceflux.c"
	.text
	.globl	ni_faceflux
	.type	ni_faceflux, @function
ni_faceflux:
	pushq	%r13
	pushq	%r12
	pushq	%rbp
	pushq	%rbx
	subq	$368, %rsp
	vmovsd	%xmm0, -80(%rsp)
	vmovsd	%xmm3, -88(%rsp)
	cmpq	$-1, %rdi
	jl	.L1
	movq	%rdi, %rbp
	vmovq	%xmm1, %r10
	vmovq	%xmm2, %r11
	movq	%rsi, %rax
	leaq	-40(%r8), %rbx
	movq	$-1, %rdi
	vxorpd	%xmm14, %xmm14, %xmm14
	jmp	.L57
.L93:
	vmaxsd	%xmm14, %xmm0, %xmm0
	jmp	.L7
.L87:
	vmovsd	.LC0(%rip), %xmm6
	vmovsd	%xmm6, -104(%rsp)
	jmp	.L9
.L88:
	vmulsd	336(%rsp), %xmm7, %xmm9
	vdivsd	%xmm2, %xmm9, %xmm9
	vsqrtsd	%xmm9, %xmm9, %xmm9
	vmulsd	272(%rsp), %xmm8, %xmm11
	vdivsd	%xmm1, %xmm11, %xmm11
	vsqrtsd	%xmm11, %xmm11, %xmm11
	vmovsd	304(%rsp), %xmm4
	vsubsd	%xmm9, %xmm4, %xmm3
	vmovsd	240(%rsp), %xmm6
	vsubsd	%xmm11, %xmm6, %xmm0
	vminsd	%xmm0, %xmm3, %xmm12
	vmovsd	%xmm2, -72(%rsp)
	vmulsd	%xmm4, %xmm2, %xmm0
	vmovsd	%xmm0, -64(%rsp)
	vmovsd	312(%rsp), %xmm0
	vmulsd	%xmm0, %xmm2, %xmm5
	vmovq	%xmm5, %r8
	vmovsd	%xmm5, -56(%rsp)
	vmovsd	320(%rsp), %xmm3
	vmulsd	%xmm3, %xmm2, %xmm5
	vmovq	%xmm5, %r9
	vmovsd	%xmm5, -48(%rsp)
	vmulsd	%xmm4, %xmm4, %xmm10
	vmulsd	%xmm0, %xmm0, %xmm0
	vaddsd	%xmm0, %xmm10, %xmm0
	vmulsd	%xmm3, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm0, %xmm0
	vmovsd	.LC18(%rip), %xmm5
	vmulsd	%xmm5, %xmm2, %xmm3
	vmulsd	%xmm3, %xmm0, %xmm0
	vaddsd	344(%rsp), %xmm0, %xmm0
	vmovsd	%xmm0, -40(%rsp)
	vmovsd	%xmm1, -24(%rsp)
	vmulsd	%xmm6, %xmm1, %xmm3
	vmovsd	%xmm3, -16(%rsp)
	vmovsd	248(%rsp), %xmm10
	vmulsd	%xmm10, %xmm1, %xmm3
	vmovq	%xmm3, %r12
	vmovsd	%xmm3, -8(%rsp)
	vmovsd	256(%rsp), %xmm3
	vmulsd	%xmm3, %xmm1, %xmm13
	vmovq	%xmm13, %r13
	vmovsd	%xmm13, (%rsp)
	vmulsd	%xmm6, %xmm6, %xmm15
	vmulsd	%xmm10, %xmm10, %xmm10
	vaddsd	%xmm10, %xmm15, %xmm10
	vmulsd	%xmm3, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm10, %xmm3
	vmulsd	%xmm5, %xmm1, %xmm5
	vmulsd	%xmm5, %xmm3, %xmm3
	vaddsd	280(%rsp), %xmm3, %xmm3
	vmovsd	%xmm3, 8(%rsp)
	movl	$0, %edx
.L41:
	vmulsd	-72(%rsp,%rdx), %xmm4, %xmm5
	vmovsd	%xmm5, 24(%rsp,%rdx)
	addq	$8, %rdx
	cmpq	$40, %rdx
	jne	.L41
	vaddsd	32(%rsp), %xmm7, %xmm10
	vmovsd	%xmm10, 32(%rsp)
	vaddsd	%xmm0, %xmm7, %xmm10
	vmulsd	%xmm4, %xmm10, %xmm10
	vmovsd	%xmm10, 56(%rsp)
	movl	$0, %edx
.L42:
	vmulsd	-24(%rsp,%rdx), %xmm6, %xmm5
	vmovsd	%xmm5, 72(%rsp,%rdx)
	addq	$8, %rdx
	cmpq	$40, %rdx
	jne	.L42
	vaddsd	80(%rsp), %xmm8, %xmm10
	vmovsd	%xmm10, 80(%rsp)
	vaddsd	%xmm3, %xmm8, %xmm10
	vmulsd	%xmm6, %xmm10, %xmm10
	vmovsd	%xmm10, 104(%rsp)
	movl	$0, %edx
	vcomisd	%xmm14, %xmm12
	jb	.L89
.L45:
	vmovsd	24(%rsp,%rdx), %xmm0
	vmovsd	%xmm0, (%rsi,%rdx)
	addq	$8, %rdx
	cmpq	$40, %rdx
	jne	.L45
.L38:
	vmovsd	-88(%rsp), %xmm7
	vucomisd	%xmm14, %xmm7
	jp	.L75
	jne	.L75
.L29:
	movl	$0, %edx
	.p2align 5
.L56:
	vmovsd	168(%rsp,%rdx), %xmm0
	vmovsd	%xmm0, 296(%rsp,%rdx)
	addq	$8, %rdx
	cmpq	$56, %rdx
	jne	.L56
	leaq	1(%rdi), %rdx
	addq	$56, %rax
	addq	$40, %rbx
	cmpq	%rdi, %rbp
	je	.L1
	movq	%rdx, %rdi
.L57:
	movq	%rax, %rcx
	vmovsd	200(%rax), %xmm1
	vsubsd	88(%rax), %xmm1, %xmm1
	vmovsd	256(%rax), %xmm0
	vsubsd	32(%rax), %xmm0, %xmm0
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
	ja	.L93
	vmovsd	.LC0(%rip), %xmm0
.L7:
	vmovsd	120(%rcx), %xmm2
	vcomisd	176(%rcx), %xmm2
	jbe	.L87
	vmovsd	152(%rcx), %xmm2
	vmulsd	144(%rcx), %xmm2, %xmm2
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
	movq	%rax, %rsi
	movl	$0, %r8d
	vmovsd	.LC9(%rip), %xmm13
	vmovsd	.LC0(%rip), %xmm6
	vsubsd	-104(%rsp), %xmm6, %xmm6
	vmovsd	%xmm6, -96(%rsp)
.L20:
	vmovsd	(%rsi), %xmm1
	vmovsd	56(%rsi), %xmm0
	vmovsd	112(%rsi), %xmm15
	vmovsd	168(%rsi), %xmm6
	vmovsd	224(%rsi), %xmm11
	vmulsd	.LC7(%rip), %xmm15, %xmm4
	vaddsd	%xmm1, %xmm1, %xmm2
	vmulsd	.LC8(%rip), %xmm0, %xmm3
	vsubsd	%xmm3, %xmm2, %xmm2
	vaddsd	%xmm4, %xmm2, %xmm2
	vdivsd	%xmm13, %xmm2, %xmm7
	vmovsd	%xmm7, -120(%rsp)
	vmulsd	.LC10(%rip), %xmm15, %xmm7
	vaddsd	%xmm6, %xmm6, %xmm2
	vsubsd	%xmm0, %xmm7, %xmm3
	vaddsd	%xmm2, %xmm3, %xmm3
	vdivsd	%xmm13, %xmm3, %xmm5
	vmovsd	%xmm5, -112(%rsp)
	vaddsd	%xmm15, %xmm15, %xmm3
	vmulsd	.LC10(%rip), %xmm6, %xmm8
	vaddsd	%xmm3, %xmm8, %xmm8
	vsubsd	%xmm11, %xmm8, %xmm8
	vdivsd	%xmm13, %xmm8, %xmm8
	vmulsd	.LC10(%rip), %xmm0, %xmm10
	vsubsd	%xmm1, %xmm10, %xmm10
	vaddsd	%xmm3, %xmm10, %xmm10
	vdivsd	%xmm13, %xmm10, %xmm10
	vaddsd	%xmm0, %xmm0, %xmm5
	vaddsd	%xmm5, %xmm7, %xmm7
	vsubsd	%xmm6, %xmm7, %xmm7
	vdivsd	%xmm13, %xmm7, %xmm7
	vmulsd	.LC8(%rip), %xmm6, %xmm9
	vsubsd	%xmm9, %xmm4, %xmm9
	vaddsd	%xmm11, %xmm11, %xmm4
	vaddsd	%xmm4, %xmm9, %xmm9
	vdivsd	%xmm13, %xmm9, %xmm9
	vsubsd	%xmm5, %xmm1, %xmm5
	vaddsd	%xmm15, %xmm5, %xmm5
	vmulsd	.LC11(%rip), %xmm15, %xmm4
	vmulsd	.LC12(%rip), %xmm0, %xmm12
	vsubsd	%xmm12, %xmm1, %xmm1
	vaddsd	%xmm4, %xmm1, %xmm1
	vmulsd	%xmm5, %xmm5, %xmm5
	vmulsd	.LC13(%rip), %xmm5, %xmm5
	vmulsd	%xmm1, %xmm1, %xmm1
	vmovsd	.LC14(%rip), %xmm12
	vmulsd	%xmm12, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm5, %xmm1
	vsubsd	%xmm3, %xmm0, %xmm3
	vaddsd	%xmm6, %xmm3, %xmm3
	vsubsd	%xmm6, %xmm0, %xmm0
	vmulsd	%xmm3, %xmm3, %xmm3
	vmulsd	.LC13(%rip), %xmm3, %xmm3
	vmulsd	%xmm0, %xmm0, %xmm0
	vmulsd	%xmm12, %xmm0, %xmm0
	vaddsd	%xmm0, %xmm3, %xmm0
	vsubsd	%xmm2, %xmm15, %xmm2
	vaddsd	%xmm11, %xmm2, %xmm2
	vmulsd	.LC12(%rip), %xmm6, %xmm6
	vsubsd	%xmm6, %xmm4, %xmm4
	vaddsd	%xmm11, %xmm4, %xmm4
	vmulsd	%xmm2, %xmm2, %xmm2
	vmulsd	.LC13(%rip), %xmm2, %xmm2
	vmulsd	%xmm4, %xmm4, %xmm4
	vmulsd	%xmm12, %xmm4, %xmm4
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
	vmovsd	.LC5(%rip), %xmm11
	vmulsd	%xmm11, %xmm1, %xmm3
	vaddsd	.LC0(%rip), %xmm0, %xmm0
	vmulsd	.LC16(%rip), %xmm0, %xmm0
	vmovsd	.LC17(%rip), %xmm4
	vmulsd	%xmm4, %xmm2, %xmm5
	vaddsd	%xmm0, %xmm3, %xmm6
	vaddsd	%xmm5, %xmm6, %xmm6
	vmulsd	%xmm4, %xmm1, %xmm4
	vmulsd	%xmm11, %xmm2, %xmm11
	vaddsd	%xmm4, %xmm0, %xmm1
	vaddsd	%xmm11, %xmm1, %xmm1
	vdivsd	%xmm1, %xmm4, %xmm4
	vmulsd	%xmm10, %xmm4, %xmm4
	vdivsd	%xmm1, %xmm0, %xmm2
	vmulsd	%xmm7, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm4, %xmm2
	vdivsd	%xmm1, %xmm11, %xmm1
	vmulsd	%xmm9, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm2, %xmm2
	vmovsd	-104(%rsp), %xmm7
	vmulsd	%xmm7, %xmm2, %xmm2
	vmulsd	-96(%rsp), %xmm15, %xmm1
	vaddsd	%xmm1, %xmm2, %xmm2
	vdivsd	%xmm6, %xmm3, %xmm3
	vmulsd	-120(%rsp), %xmm3, %xmm3
	vdivsd	%xmm6, %xmm0, %xmm0
	vmulsd	-112(%rsp), %xmm0, %xmm0
	vaddsd	%xmm0, %xmm3, %xmm0
	vdivsd	%xmm6, %xmm5, %xmm5
	vmulsd	%xmm8, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm0, %xmm0
	vmulsd	%xmm7, %xmm0, %xmm0
	vaddsd	%xmm0, %xmm1, %xmm1
	vsubsd	%xmm15, %xmm1, %xmm0
	vsubsd	%xmm2, %xmm15, %xmm3
	vmulsd	%xmm3, %xmm0, %xmm0
	vcmplesd	%xmm14, %xmm0, %xmm3
	vblendvpd	%xmm3, %xmm15, %xmm1, %xmm15
	vblendvpd	%xmm3, %xmm15, %xmm2, %xmm2
	vmovsd	%xmm2, 232(%rsp,%r8)
	vmovsd	%xmm15, 168(%rsp,%r8)
	addq	$8, %rsi
	addq	$8, %r8
	cmpq	$56, %r8
	jne	.L20
	vmovq	%r10, %xmm6
	vcomisd	232(%rsp), %xmm6
	jbe	.L21
	movq	%r10, 232(%rsp)
.L21:
	vmovq	%r11, %xmm6
	vcomisd	264(%rsp), %xmm6
	jbe	.L23
	movq	%r11, 264(%rsp)
.L23:
	vmovq	%r10, %xmm6
	vcomisd	168(%rsp), %xmm6
	jbe	.L25
	movq	%r10, 168(%rsp)
.L25:
	vmovq	%r11, %xmm6
	vcomisd	200(%rsp), %xmm6
	jbe	.L27
	movq	%r11, 200(%rsp)
.L27:
	testq	%rdi, %rdi
	js	.L29
	movq	%rbx, %rsi
	vmovsd	296(%rsp), %xmm2
	vmovsd	232(%rsp), %xmm1
	vminsd	%xmm1, %xmm2, %xmm3
	vmovsd	328(%rsp), %xmm7
	vminsd	%xmm7, %xmm3, %xmm0
	vmovsd	264(%rsp), %xmm8
	vminsd	%xmm8, %xmm0, %xmm3
	vmovsd	-80(%rsp), %xmm6
	vcomisd	%xmm3, %xmm6
	jbe	.L88
	movq	$0x000000000, (%rbx)
	movq	$0x000000000, 8(%rbx)
	movq	$0x000000000, 16(%rbx)
	movq	$0x000000000, 24(%rbx)
	movq	$0x000000000, 32(%rbx)
	jmp	.L38
.L89:
	vaddsd	%xmm4, %xmm9, %xmm9
	vaddsd	%xmm6, %xmm11, %xmm11
	vmaxsd	%xmm11, %xmm9, %xmm9
	vcomisd	%xmm9, %xmm14
	ja	.L94
	vsubsd	%xmm4, %xmm12, %xmm11
	vmulsd	%xmm11, %xmm2, %xmm2
	vsubsd	%xmm6, %xmm9, %xmm5
	vmulsd	%xmm5, %xmm1, %xmm1
	vmulsd	%xmm1, %xmm6, %xmm10
	vmulsd	%xmm2, %xmm4, %xmm15
	vsubsd	%xmm15, %xmm10, %xmm10
	vaddsd	%xmm7, %xmm10, %xmm10
	vsubsd	%xmm8, %xmm10, %xmm10
	vsubsd	%xmm2, %xmm1, %xmm15
	vdivsd	%xmm15, %xmm10, %xmm10
	vsubsd	%xmm4, %xmm10, %xmm15
	vmulsd	%xmm2, %xmm15, %xmm15
	vaddsd	%xmm7, %xmm15, %xmm15
	movl	$0x000000000, %edx
	vmovq	%rdx, %xmm13
	vcomisd	%xmm13, %xmm10
	jb	.L91
	vsubsd	%xmm10, %xmm12, %xmm1
	vdivsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, 120(%rsp)
	vmovq	%r8, %xmm6
	vmulsd	%xmm6, %xmm11, %xmm3
	vdivsd	%xmm1, %xmm3, %xmm3
	vmovsd	%xmm3, 136(%rsp)
	vmovq	%r9, %xmm6
	vmulsd	%xmm6, %xmm11, %xmm3
	vdivsd	%xmm1, %xmm3, %xmm3
	vmovsd	%xmm3, 144(%rsp)
	vmulsd	%xmm2, %xmm10, %xmm2
	vmovsd	%xmm2, 128(%rsp)
	vmulsd	%xmm0, %xmm11, %xmm11
	vmulsd	%xmm15, %xmm10, %xmm15
	vaddsd	%xmm15, %xmm11, %xmm11
	vmulsd	%xmm4, %xmm7, %xmm7
	vsubsd	%xmm7, %xmm11, %xmm0
	vdivsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, 152(%rsp)
	movl	$0, %edx
	leaq	-72(%rsp), %r9
	leaq	24(%rsp), %r8
.L52:
	vmovsd	120(%rsp,%rdx), %xmm0
	vsubsd	(%rdx,%r9), %xmm0, %xmm0
	vmulsd	%xmm12, %xmm0, %xmm0
	vaddsd	(%rdx,%r8), %xmm0, %xmm0
	vmovsd	%xmm0, (%rsi,%rdx)
	addq	$8, %rdx
	cmpq	$40, %rdx
	jne	.L52
	jmp	.L38
.L94:
	movl	$0, %edx
.L49:
	vmovsd	72(%rsp,%rdx), %xmm0
	vmovsd	%xmm0, (%rsi,%rdx)
	addq	$8, %rdx
	cmpq	$40, %rdx
	jne	.L49
	jmp	.L38
.L91:
	vsubsd	%xmm10, %xmm9, %xmm0
	vdivsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, 120(%rsp)
	vmovq	%r12, %xmm7
	vmulsd	%xmm7, %xmm5, %xmm2
	vdivsd	%xmm0, %xmm2, %xmm2
	vmovsd	%xmm2, 136(%rsp)
	vmovq	%r13, %xmm7
	vmulsd	%xmm7, %xmm5, %xmm2
	vdivsd	%xmm0, %xmm2, %xmm2
	vmovsd	%xmm2, 144(%rsp)
	vmulsd	%xmm1, %xmm10, %xmm1
	vmovsd	%xmm1, 128(%rsp)
	vmulsd	%xmm3, %xmm5, %xmm1
	vmulsd	%xmm15, %xmm10, %xmm10
	vaddsd	%xmm10, %xmm1, %xmm1
	vmulsd	%xmm6, %xmm8, %xmm8
	vsubsd	%xmm8, %xmm1, %xmm1
	vdivsd	%xmm0, %xmm1, %xmm0
	vmovsd	%xmm0, 152(%rsp)
	movl	$0, %edx
	leaq	-24(%rsp), %r9
	leaq	72(%rsp), %r8
.L53:
	vmovsd	120(%rsp,%rdx), %xmm0
	vsubsd	(%rdx,%r9), %xmm0, %xmm0
	vmulsd	%xmm9, %xmm0, %xmm0
	vaddsd	(%rdx,%r8), %xmm0, %xmm0
	vmovsd	%xmm0, (%rsi,%rdx)
	addq	$8, %rdx
	cmpq	$40, %rdx
	jne	.L53
	jmp	.L38
.L75:
	vmovsd	64(%rcx), %xmm2
	vmovsd	120(%rcx), %xmm0
	vsubsd	%xmm0, %xmm2, %xmm1
	vxorpd	%xmm3, %xmm3, %xmm3
	vmaxsd	%xmm3, %xmm1, %xmm1
	vmulsd	-88(%rsp), %xmm1, %xmm1
	vmovsd	56(%rcx), %xmm3
	vmovsd	%xmm3, 72(%rsp)
	vmulsd	%xmm3, %xmm2, %xmm4
	vmovsd	%xmm4, 80(%rsp)
	vmovsd	72(%rcx), %xmm6
	vmulsd	%xmm6, %xmm3, %xmm4
	vmovsd	%xmm4, 88(%rsp)
	vmovsd	80(%rcx), %xmm4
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
	vaddsd	104(%rcx), %xmm2, %xmm2
	vmovsd	%xmm2, 104(%rsp)
	vmovsd	112(%rcx), %xmm2
	vmovsd	%xmm2, 120(%rsp)
	vmulsd	%xmm2, %xmm0, %xmm3
	vmovsd	%xmm3, 128(%rsp)
	vmovsd	128(%rcx), %xmm6
	vmulsd	%xmm6, %xmm2, %xmm3
	vmovsd	%xmm3, 136(%rsp)
	vmovsd	136(%rcx), %xmm3
	vmulsd	%xmm3, %xmm2, %xmm7
	vmovsd	%xmm7, 144(%rsp)
	vmulsd	%xmm0, %xmm0, %xmm0
	vmulsd	%xmm6, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm0, %xmm0
	vmulsd	%xmm3, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm0, %xmm0
	vmulsd	%xmm4, %xmm2, %xmm2
	vmulsd	%xmm2, %xmm0, %xmm0
	vaddsd	160(%rcx), %xmm0, %xmm0
	vmovsd	%xmm0, 152(%rsp)
	movl	$0, %edx
	leaq	120(%rsp), %rcx
.L55:
	vmovsd	72(%rsp,%rdx), %xmm0
	vsubsd	(%rdx,%rcx), %xmm0, %xmm0
	vmulsd	%xmm1, %xmm0, %xmm0
	vaddsd	(%rsi,%rdx), %xmm0, %xmm0
	vmovsd	%xmm0, (%rsi,%rdx)
	addq	$8, %rdx
	cmpq	$40, %rdx
	jne	.L55
	jmp	.L29
.L1:
	addq	$368, %rsp
	popq	%rbx
	popq	%rbp
	popq	%r12
	popq	%r13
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

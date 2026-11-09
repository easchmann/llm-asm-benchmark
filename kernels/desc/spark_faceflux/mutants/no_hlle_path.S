	.file	"hand_spark_faceflux.c"
	.text
	.globl	spark_faceflux
	.type	spark_faceflux, @function
spark_faceflux:
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbp
	pushq	%rbx
	subq	$368, %rsp
	vmovsd	%xmm3, -80(%rsp)
	cmpq	$-1, %rdi
	jl	.L1
	movq	%rdi, %r15
	leaq	112(%rsi), %rax
	leaq	-40(%r8), %r14
	movq	$-1, %r13
	vxorpd	%xmm14, %xmm14, %xmm14
	vmovapd	%xmm0, %xmm4
	vmovapd	%xmm1, %xmm5
	vmovq	%xmm2, %r9
	jmp	.L55
.L92:
	vmaxsd	%xmm14, %xmm0, %xmm0
	jmp	.L7
.L86:
	vmovsd	.LC0(%rip), %xmm0
.L9:
	vminsd	%xmm0, %xmm13, %xmm13
	addq	$56, %rdx
	cmpq	%rax, %rdx
	je	.L91
.L15:
	movq	%rdx, %rcx
	vmovsd	256(%rdx), %xmm1
	vsubsd	144(%rdx), %xmm1, %xmm1
	vmovsd	312(%rdx), %xmm0
	vsubsd	88(%rdx), %xmm0, %xmm0
	vmovapd	%xmm1, %xmm9
	vxorpd	.LC2(%rip), %xmm1, %xmm10
	vcmpltsd	%xmm14, %xmm1, %xmm1
	vblendvpd	%xmm1, %xmm10, %xmm9, %xmm1
	vmovapd	%xmm0, %xmm9
	vxorpd	.LC2(%rip), %xmm0, %xmm10
	vcmpltsd	%xmm14, %xmm0, %xmm0
	vblendvpd	%xmm0, %xmm10, %xmm9, %xmm0
	vmaxsd	%xmm7, %xmm0, %xmm0
	vdivsd	%xmm0, %xmm1, %xmm0
	vsubsd	%xmm0, %xmm6, %xmm0
	vdivsd	%xmm3, %xmm0, %xmm0
	vcomisd	%xmm0, %xmm2
	ja	.L92
	vmovsd	.LC0(%rip), %xmm0
.L7:
	vmovsd	120(%rcx), %xmm9
	vcomisd	232(%rcx), %xmm9
	jbe	.L86
	vmovsd	208(%rcx), %xmm9
	vmulsd	200(%rcx), %xmm9, %xmm9
	vdivsd	%xmm9, %xmm1, %xmm1
	vsubsd	%xmm1, %xmm8, %xmm1
	vaddsd	%xmm1, %xmm1, %xmm1
	vmovsd	.LC0(%rip), %xmm10
	vmovapd	%xmm1, %xmm11
	vcmpltsd	%xmm10, %xmm1, %xmm1
	vblendvpd	%xmm1, %xmm11, %xmm10, %xmm9
	vmaxsd	%xmm9, %xmm0, %xmm1
	vmovapd	%xmm1, %xmm0
	jmp	.L9
.L91:
	leaq	-56(%rax), %rsi
	movl	$0, %edi
	vmovsd	.LC0(%rip), %xmm12
	vsubsd	%xmm13, %xmm12, %xmm6
	vmovsd	%xmm6, -96(%rsp)
	vmovsd	%xmm13, -104(%rsp)
	vmovsd	%xmm4, -88(%rsp)
	vmovq	%xmm5, %rbx
.L19:
	vmovsd	56(%rsi), %xmm6
	vmovsd	112(%rsi), %xmm11
	vmovsd	168(%rsi), %xmm3
	vaddsd	%xmm6, %xmm6, %xmm1
	vmovsd	(%rsi), %xmm7
	vsubsd	%xmm1, %xmm7, %xmm1
	vaddsd	%xmm11, %xmm1, %xmm1
	vmulsd	.LC7(%rip), %xmm11, %xmm2
	vmulsd	.LC8(%rip), %xmm6, %xmm0
	vsubsd	%xmm0, %xmm7, %xmm0
	vaddsd	%xmm2, %xmm0, %xmm0
	vmulsd	%xmm1, %xmm1, %xmm1
	vmulsd	.LC9(%rip), %xmm1, %xmm1
	vmulsd	%xmm0, %xmm0, %xmm0
	vmulsd	.LC10(%rip), %xmm0, %xmm0
	vaddsd	%xmm0, %xmm1, %xmm1
	vaddsd	%xmm11, %xmm11, %xmm0
	vsubsd	%xmm0, %xmm6, %xmm0
	vaddsd	%xmm3, %xmm0, %xmm0
	vsubsd	%xmm3, %xmm6, %xmm4
	vmulsd	%xmm0, %xmm0, %xmm0
	vmulsd	.LC9(%rip), %xmm0, %xmm0
	vmulsd	%xmm4, %xmm4, %xmm4
	vmulsd	.LC10(%rip), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0
	vaddsd	%xmm3, %xmm3, %xmm4
	vsubsd	%xmm4, %xmm11, %xmm4
	vaddsd	224(%rsi), %xmm4, %xmm4
	vmulsd	.LC8(%rip), %xmm3, %xmm7
	vsubsd	%xmm7, %xmm2, %xmm2
	vaddsd	224(%rsi), %xmm2, %xmm2
	vmulsd	%xmm4, %xmm4, %xmm4
	vmulsd	.LC9(%rip), %xmm4, %xmm4
	vmulsd	%xmm2, %xmm2, %xmm2
	vmulsd	.LC10(%rip), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm4, %xmm4
	vsubsd	%xmm4, %xmm1, %xmm2
	vmovapd	%xmm2, %xmm7
	vxorpd	.LC2(%rip), %xmm2, %xmm5
	vcmpltsd	%xmm14, %xmm2, %xmm2
	vblendvpd	%xmm2, %xmm5, %xmm7, %xmm2
	vaddsd	.LC11(%rip), %xmm1, %xmm1
	vdivsd	%xmm1, %xmm2, %xmm1
	vaddsd	%xmm12, %xmm1, %xmm1
	vaddsd	.LC11(%rip), %xmm0, %xmm0
	vdivsd	%xmm0, %xmm2, %xmm0
	vaddsd	.LC11(%rip), %xmm4, %xmm4
	vdivsd	%xmm4, %xmm2, %xmm2
	vaddsd	%xmm12, %xmm2, %xmm2
	vmulsd	.LC12(%rip), %xmm1, %xmm4
	vaddsd	%xmm12, %xmm0, %xmm0
	vmulsd	.LC13(%rip), %xmm0, %xmm0
	vmulsd	.LC14(%rip), %xmm2, %xmm10
	vaddsd	%xmm0, %xmm4, %xmm8
	vaddsd	%xmm10, %xmm8, %xmm8
	vdivsd	%xmm8, %xmm12, %xmm8
	vmulsd	.LC15(%rip), %xmm11, %xmm5
	vmulsd	.LC16(%rip), %xmm11, %xmm7
	vmovsd	%xmm7, -112(%rsp)
	vmovsd	.LC17(%rip), %xmm9
	vmulsd	%xmm9, %xmm11, %xmm13
	vmulsd	(%rsi), %xmm9, %xmm15
	vmulsd	.LC18(%rip), %xmm6, %xmm7
	vaddsd	%xmm7, %xmm15, %xmm15
	vmovsd	%xmm5, -120(%rsp)
	vaddsd	%xmm5, %xmm15, %xmm15
	vmulsd	%xmm8, %xmm4, %xmm4
	vmulsd	%xmm4, %xmm15, %xmm15
	vmovsd	.LC19(%rip), %xmm7
	vmulsd	%xmm7, %xmm6, %xmm4
	vaddsd	-112(%rsp), %xmm4, %xmm5
	vmulsd	%xmm9, %xmm3, %xmm4
	vaddsd	%xmm4, %xmm5, %xmm4
	vmulsd	%xmm8, %xmm0, %xmm5
	vmulsd	%xmm5, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm15, %xmm4
	vmulsd	.LC16(%rip), %xmm3, %xmm15
	vaddsd	%xmm13, %xmm15, %xmm15
	vmulsd	224(%rsi), %xmm7, %xmm5
	vaddsd	%xmm5, %xmm15, %xmm15
	vmulsd	%xmm8, %xmm10, %xmm10
	vmulsd	%xmm10, %xmm15, %xmm15
	vaddsd	%xmm15, %xmm4, %xmm4
	vmulsd	-104(%rsp), %xmm4, %xmm4
	vmulsd	-96(%rsp), %xmm11, %xmm8
	vaddsd	%xmm8, %xmm4, %xmm5
	vmulsd	.LC14(%rip), %xmm1, %xmm1
	vmulsd	.LC12(%rip), %xmm2, %xmm2
	vaddsd	%xmm1, %xmm0, %xmm10
	vaddsd	%xmm2, %xmm10, %xmm10
	vdivsd	%xmm10, %xmm12, %xmm10
	vmulsd	(%rsi), %xmm7, %xmm15
	vmulsd	.LC16(%rip), %xmm6, %xmm4
	vaddsd	%xmm4, %xmm15, %xmm15
	vaddsd	%xmm13, %xmm15, %xmm15
	vmulsd	%xmm10, %xmm1, %xmm1
	vmulsd	%xmm1, %xmm15, %xmm1
	vmulsd	%xmm9, %xmm6, %xmm6
	vaddsd	-112(%rsp), %xmm6, %xmm6
	vmulsd	%xmm7, %xmm3, %xmm7
	vaddsd	%xmm7, %xmm6, %xmm7
	vmulsd	%xmm10, %xmm0, %xmm0
	vmulsd	%xmm0, %xmm7, %xmm0
	vaddsd	%xmm0, %xmm1, %xmm0
	vmulsd	.LC18(%rip), %xmm3, %xmm3
	vaddsd	-120(%rsp), %xmm3, %xmm3
	vmulsd	224(%rsi), %xmm9, %xmm1
	vaddsd	%xmm1, %xmm3, %xmm3
	vmulsd	%xmm10, %xmm2, %xmm2
	vmulsd	%xmm2, %xmm3, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	vmulsd	-104(%rsp), %xmm0, %xmm0
	vaddsd	%xmm0, %xmm8, %xmm8
	vsubsd	%xmm11, %xmm5, %xmm0
	vsubsd	%xmm8, %xmm11, %xmm1
	vmulsd	%xmm1, %xmm0, %xmm0
	vcmplesd	%xmm14, %xmm0, %xmm1
	vblendvpd	%xmm1, %xmm11, %xmm5, %xmm11
	vblendvpd	%xmm1, %xmm11, %xmm8, %xmm8
	vmovsd	%xmm11, 168(%rsp,%rdi)
	vmovsd	%xmm8, 232(%rsp,%rdi)
	addq	$8, %rsi
	addq	$8, %rdi
	cmpq	$56, %rdi
	jne	.L19
	vmovsd	-88(%rsp), %xmm4
	vmovq	%rbx, %xmm5
	vcomisd	168(%rsp), %xmm5
	jbe	.L20
	movq	%rbx, 168(%rsp)
.L20:
	vmovq	%r9, %xmm6
	vcomisd	200(%rsp), %xmm6
	jbe	.L22
	movq	%r9, 200(%rsp)
.L22:
	vcomisd	232(%rsp), %xmm5
	jbe	.L24
	vmovsd	%xmm5, 232(%rsp)
.L24:
	vmovq	%r9, %xmm6
	vcomisd	264(%rsp), %xmm6
	jbe	.L26
	movq	%r9, 264(%rsp)
.L26:
	testq	%r13, %r13
	js	.L28
	movq	%r14, %rdx
	vmovsd	296(%rsp), %xmm15
	vcomisd	%xmm15, %xmm4
	jbe	.L29
	vcomisd	%xmm14, %xmm15
	ja	.L31
.L29:
	vmovsd	232(%rsp), %xmm0
	vcomisd	%xmm0, %xmm4
	jbe	.L32
	vcomisd	%xmm14, %xmm0
	ja	.L31
.L32:
	vmovsd	328(%rsp), %xmm10
	vcomisd	%xmm10, %xmm4
	jbe	.L34
	vcomisd	%xmm14, %xmm10
	ja	.L31
.L34:
	vmovsd	264(%rsp), %xmm9
	vcomisd	%xmm9, %xmm4
	jbe	.L36
	vcomisd	%xmm14, %xmm9
	ja	.L31
.L36:
	vmovsd	304(%rsp), %xmm3
	vmovsd	240(%rsp), %xmm7
	vmulsd	336(%rsp), %xmm10, %xmm6
	vdivsd	%xmm15, %xmm6, %xmm6
	vsqrtsd	%xmm6, %xmm6, %xmm6
	vmulsd	272(%rsp), %xmm9, %xmm8
	vdivsd	%xmm0, %xmm8, %xmm8
	vsqrtsd	%xmm8, %xmm8, %xmm8
	vsubsd	%xmm6, %xmm3, %xmm2
	vsubsd	%xmm8, %xmm7, %xmm1
	vminsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, -120(%rsp)
	vmovsd	%xmm2, -104(%rsp)
	vmovsd	256(%rsp), %xmm13
	vmovsd	%xmm15, -72(%rsp)
	vmulsd	%xmm3, %xmm15, %xmm12
	vmovsd	%xmm12, -64(%rsp)
	vmulsd	312(%rsp), %xmm15, %xmm11
	vmovq	%xmm11, %rbx
	vmovsd	%xmm11, -56(%rsp)
	vmulsd	320(%rsp), %xmm15, %xmm11
	vmovq	%xmm11, %rbp
	vmovsd	%xmm11, -48(%rsp)
	vmulsd	%xmm3, %xmm3, %xmm1
	vmovsd	312(%rsp), %xmm11
	vmulsd	%xmm11, %xmm11, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	vmovsd	320(%rsp), %xmm11
	vmulsd	%xmm11, %xmm11, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm2
	vmulsd	.LC20(%rip), %xmm15, %xmm1
	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	344(%rsp), %xmm2, %xmm11
	vmovq	%xmm11, %rdi
	vmovsd	%xmm11, -40(%rsp)
	vmovsd	%xmm0, -24(%rsp)
	vmulsd	%xmm7, %xmm0, %xmm11
	vmovsd	%xmm11, -16(%rsp)
	vmulsd	248(%rsp), %xmm0, %xmm1
	vmovq	%xmm1, %r12
	vmovsd	%xmm1, -8(%rsp)
	vmulsd	%xmm13, %xmm0, %xmm1
	vmovq	%xmm1, %rcx
	vmovsd	%xmm1, (%rsp)
	vmulsd	%xmm7, %xmm7, %xmm1
	vmovsd	248(%rsp), %xmm2
	vmulsd	%xmm2, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	vmulsd	%xmm13, %xmm13, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm2
	vmulsd	.LC20(%rip), %xmm0, %xmm1
	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	280(%rsp), %xmm2, %xmm2
	vmovsd	%xmm2, 8(%rsp)
	vmovsd	%xmm12, 24(%rsp)
	vmulsd	%xmm12, %xmm3, %xmm1
	vaddsd	%xmm10, %xmm1, %xmm1
	vmovsd	%xmm1, 32(%rsp)
	vmulsd	312(%rsp), %xmm12, %xmm1
	vmovsd	%xmm1, 40(%rsp)
	vmulsd	320(%rsp), %xmm12, %xmm1
	vmovsd	%xmm1, 48(%rsp)
	vmovq	%rdi, %xmm1
	vaddsd	%xmm1, %xmm10, %xmm1
	vmulsd	%xmm3, %xmm1, %xmm1
	vmovsd	%xmm1, 56(%rsp)
	vmovsd	%xmm11, 72(%rsp)
	vmulsd	%xmm11, %xmm7, %xmm1
	vaddsd	%xmm9, %xmm1, %xmm1
	vmovsd	%xmm1, 80(%rsp)
	vmulsd	248(%rsp), %xmm11, %xmm1
	vmovsd	%xmm1, 88(%rsp)
	vmulsd	%xmm11, %xmm13, %xmm1
	vmovsd	%xmm1, 96(%rsp)
	vaddsd	%xmm2, %xmm9, %xmm1
	vmulsd	%xmm7, %xmm1, %xmm1
	vmovsd	%xmm1, 104(%rsp)
	vmovsd	-120(%rsp), %xmm1
	vcomisd	%xmm14, %xmm1
	jnb	.L93
	vaddsd	%xmm6, %xmm3, %xmm6
	vaddsd	%xmm8, %xmm7, %xmm8
	vmaxsd	%xmm8, %xmm6, %xmm6
	vsubsd	%xmm7, %xmm6, %xmm1
	vmovsd	-120(%rsp), %xmm13
	vsubsd	%xmm3, %xmm13, %xmm8
	vmovsd	%xmm1, -112(%rsp)
	vmulsd	%xmm1, %xmm0, %xmm13
	vmulsd	%xmm8, %xmm15, %xmm1
	vmulsd	-112(%rsp), %xmm11, %xmm11
	vmulsd	%xmm8, %xmm12, %xmm12
	vsubsd	%xmm12, %xmm11, %xmm11
	vaddsd	%xmm10, %xmm11, %xmm0
	vsubsd	%xmm9, %xmm0, %xmm0
	vsubsd	%xmm1, %xmm13, %xmm12
	vdivsd	%xmm12, %xmm0, %xmm0
	vsubsd	%xmm3, %xmm0, %xmm11
	vmulsd	%xmm1, %xmm11, %xmm11
	vaddsd	%xmm10, %xmm11, %xmm11
	vcomisd	%xmm14, %xmm0
	jb	.L88
	vmovsd	-120(%rsp), %xmm13
	vsubsd	%xmm0, %xmm13, %xmm9
	vdivsd	%xmm9, %xmm1, %xmm15
	vmulsd	%xmm15, %xmm0, %xmm12
	vmovq	%rbx, %xmm6
	vmulsd	%xmm8, %xmm6, %xmm1
	vdivsd	%xmm9, %xmm1, %xmm6
	vmovq	%xmm6, %r12
	vmovq	%rbp, %xmm6
	vmulsd	%xmm8, %xmm6, %xmm1
	vdivsd	%xmm9, %xmm1, %xmm6
	vmovq	%xmm6, %rsi
	vmulsd	%xmm11, %xmm0, %xmm0
	vmulsd	%xmm10, %xmm3, %xmm3
	vsubsd	%xmm3, %xmm0, %xmm0
	vdivsd	%xmm9, %xmm0, %xmm0
	vmovq	%rdi, %xmm6
	vmulsd	%xmm8, %xmm6, %xmm1
	vdivsd	%xmm9, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	leaq	24(%rsp), %rdi
	leaq	-72(%rsp), %r8
.L47:
	vmovsd	%xmm15, 120(%rsp)
	vmovsd	%xmm12, 128(%rsp)
	movq	%r12, 136(%rsp)
	movq	%rsi, 144(%rsp)
	vmovsd	%xmm0, 152(%rsp)
	movl	$0, %esi
	vmovsd	-104(%rsp), %xmm1
.L50:
	vmovsd	120(%rsp,%rsi), %xmm0
	vsubsd	(%r8,%rsi), %xmm0, %xmm0
	vmulsd	%xmm1, %xmm0, %xmm0
	vaddsd	(%rdi,%rsi), %xmm0, %xmm0
	vmovsd	%xmm0, (%rdx,%rsi)
	addq	$8, %rsi
	cmpq	$40, %rsi
	jne	.L50
	jmp	.L51
.L31:
	movq	$0x000000000, (%rdx)
	movq	$0x000000000, 8(%rdx)
	movq	$0x000000000, 16(%rdx)
	movq	$0x000000000, 24(%rdx)
	movq	$0x000000000, 32(%rdx)
.L51:
	vmovsd	64(%rax), %xmm0
	vmovsd	8(%rax), %xmm1
	vsubsd	%xmm1, %xmm0, %xmm3
	vxorpd	.LC2(%rip), %xmm3, %xmm6
	vcmpltsd	%xmm14, %xmm3, %xmm3
	vblendvpd	%xmm3, %xmm6, %xmm14, %xmm2
	vmulsd	-80(%rsp), %xmm2, %xmm2
	vmovsd	(%rax), %xmm3
	vmovsd	16(%rax), %xmm7
	vmovsd	24(%rax), %xmm6
	vmulsd	%xmm1, %xmm1, %xmm1
	vmulsd	%xmm7, %xmm7, %xmm7
	vaddsd	%xmm7, %xmm1, %xmm1
	vmulsd	%xmm6, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm1, %xmm1
	vmovsd	.LC20(%rip), %xmm6
	vmulsd	%xmm6, %xmm3, %xmm7
	vmulsd	%xmm7, %xmm1, %xmm1
	vaddsd	48(%rax), %xmm1, %xmm1
	vmovsd	56(%rax), %xmm7
	vmovsd	72(%rax), %xmm9
	vmovsd	80(%rax), %xmm8
	vmulsd	%xmm0, %xmm0, %xmm0
	vmulsd	%xmm9, %xmm9, %xmm9
	vaddsd	%xmm9, %xmm0, %xmm0
	vmulsd	%xmm8, %xmm8, %xmm8
	vaddsd	%xmm8, %xmm0, %xmm0
	vmulsd	%xmm6, %xmm7, %xmm6
	vmulsd	%xmm6, %xmm0, %xmm0
	vaddsd	104(%rax), %xmm0, %xmm0
	vsubsd	%xmm7, %xmm3, %xmm3
	vmulsd	%xmm2, %xmm3, %xmm3
	vaddsd	(%rdx), %xmm3, %xmm3
	vmovsd	%xmm3, (%rdx)
	vmovsd	(%rax), %xmm3
	vmulsd	8(%rax), %xmm3, %xmm3
	vmovsd	56(%rax), %xmm6
	vmulsd	64(%rax), %xmm6, %xmm6
	vsubsd	%xmm6, %xmm3, %xmm3
	vmulsd	%xmm2, %xmm3, %xmm3
	vaddsd	8(%rdx), %xmm3, %xmm3
	vmovsd	%xmm3, 8(%rdx)
	vmovsd	(%rax), %xmm3
	vmulsd	16(%rax), %xmm3, %xmm3
	vmovsd	56(%rax), %xmm6
	vmulsd	72(%rax), %xmm6, %xmm6
	vsubsd	%xmm6, %xmm3, %xmm3
	vmulsd	%xmm2, %xmm3, %xmm3
	vaddsd	16(%rdx), %xmm3, %xmm3
	vmovsd	%xmm3, 16(%rdx)
	vmovsd	(%rax), %xmm3
	vmulsd	24(%rax), %xmm3, %xmm3
	vmovsd	56(%rax), %xmm6
	vmulsd	80(%rax), %xmm6, %xmm6
	vsubsd	%xmm6, %xmm3, %xmm3
	vmulsd	%xmm2, %xmm3, %xmm3
	vaddsd	24(%rdx), %xmm3, %xmm3
	vmovsd	%xmm3, 24(%rdx)
	vsubsd	%xmm0, %xmm1, %xmm1
	vmulsd	%xmm2, %xmm1, %xmm1
	vaddsd	32(%rdx), %xmm1, %xmm1
	vmovsd	%xmm1, 32(%rdx)
.L28:
	movl	$0, %edx
	.p2align 5
.L54:
	vmovsd	168(%rsp,%rdx), %xmm0
	vmovsd	%xmm0, 296(%rsp,%rdx)
	addq	$8, %rdx
	cmpq	$56, %rdx
	jne	.L54
	leaq	1(%r13), %rdx
	addq	$56, %rax
	addq	$40, %r14
	cmpq	%r15, %r13
	je	.L1
	movq	%rdx, %r13
.L55:
	leaq	-168(%rax), %rdx
	vmovsd	.LC0(%rip), %xmm13
	vmovsd	.LC3(%rip), %xmm7
	vmovsd	.LC4(%rip), %xmm6
	vmovsd	.LC5(%rip), %xmm3
	vmovapd	%xmm13, %xmm2
	vmovsd	.LC6(%rip), %xmm8
	jmp	.L15
.L93:
	movl	$0, %esi
.L44:
	vmovsd	24(%rsp,%rsi), %xmm0
	vmovsd	%xmm0, (%rdx,%rsi)
	addq	$8, %rsi
	cmpq	$40, %rsi
	jne	.L44
	jmp	.L51
.L88:
	vxorpd	%xmm1, %xmm1, %xmm1
	vcomisd	%xmm1, %xmm6
	jb	.L89
	vsubsd	%xmm0, %xmm6, %xmm1
	vdivsd	%xmm1, %xmm13, %xmm15
	vmulsd	%xmm15, %xmm0, %xmm12
	vmovq	%r12, %xmm3
	vmovsd	-112(%rsp), %xmm13
	vmulsd	%xmm13, %xmm3, %xmm3
	vdivsd	%xmm1, %xmm3, %xmm3
	vmovq	%xmm3, %r12
	vmovq	%rcx, %xmm3
	vmulsd	%xmm13, %xmm3, %xmm3
	vdivsd	%xmm1, %xmm3, %xmm3
	vmovq	%xmm3, %rsi
	vmulsd	%xmm11, %xmm0, %xmm0
	vmulsd	%xmm9, %xmm7, %xmm7
	vsubsd	%xmm7, %xmm0, %xmm0
	vdivsd	%xmm1, %xmm0, %xmm0
	vmulsd	%xmm13, %xmm2, %xmm2
	vdivsd	%xmm1, %xmm2, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm6, -104(%rsp)
	leaq	72(%rsp), %rdi
	leaq	-24(%rsp), %r8
	jmp	.L47
.L89:
	movl	$0, %esi
.L48:
	vmovsd	72(%rsp,%rsi), %xmm0
	vmovsd	%xmm0, (%rdx,%rsi)
	addq	$8, %rsi
	cmpq	$40, %rsi
	jne	.L48
	jmp	.L51
.L1:
	addq	$368, %rsp
	popq	%rbx
	popq	%rbp
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	ret
	.size	spark_faceflux, .-spark_faceflux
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
	.long	-1717986920
	.long	1069128089
	.align 8
.LC6:
	.long	0
	.long	1072168960
	.align 8
.LC7:
	.long	0
	.long	1074266112
	.align 8
.LC8:
	.long	0
	.long	1074790400
	.align 8
.LC9:
	.long	1431655765
	.long	1072780629
	.align 8
.LC10:
	.long	0
	.long	1070596096
	.align 8
.LC11:
	.long	-1825755534
	.long	947209348
	.align 8
.LC12:
	.long	-1717986918
	.long	1069128089
	.align 8
.LC13:
	.long	858993459
	.long	1071854387
	.align 8
.LC14:
	.long	858993459
	.long	1070805811
	.align 8
.LC15:
	.long	1431655765
	.long	1073567061
	.align 8
.LC16:
	.long	-1431655765
	.long	1072343722
	.align 8
.LC17:
	.long	1431655765
	.long	1070945621
	.align 8
.LC18:
	.long	-1431655765
	.long	-1074615638
	.align 8
.LC19:
	.long	1431655765
	.long	-1077586603
	.align 8
.LC20:
	.long	0
	.long	1071644672
	.ident	"GCC: (GNU) 14.3.1 20250617 (Red Hat 14.3.1-2)"
	.section	.note.GNU-stack,"",@progbits

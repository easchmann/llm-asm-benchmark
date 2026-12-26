	.file	"hand_spark_faceflux.c"
	.text
	.globl	spark_faceflux
	.type	spark_faceflux, @function
spark_faceflux:
	movq	$0, (%rsi)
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
	movq	%rdx, %r11
	movq	%rcx, %rbx
	leaq	112(%rsi), %rdx
	leaq	-40(%r8), %r14
	movq	$-1, %rbp
	vxorpd	%xmm13, %xmm13, %xmm13
	vmovapd	%xmm0, %xmm3
	vmovapd	%xmm1, %xmm4
	vmovapd	%xmm2, %xmm5
	jmp	.L65
.L113:
	vmaxsd	%xmm13, %xmm0, %xmm0
	jmp	.L7
.L104:
	vmovsd	.LC0(%rip), %xmm0
.L9:
	vminsd	%xmm0, %xmm14, %xmm14
	addq	$56, %rax
	cmpq	%rdx, %rax
	je	.L112
.L15:
	movq	%rax, %rcx
	vmovsd	256(%rax), %xmm1
	vsubsd	144(%rax), %xmm1, %xmm1
	vmovsd	312(%rax), %xmm0
	vsubsd	88(%rax), %xmm0, %xmm0
	vmovapd	%xmm1, %xmm10
	vxorpd	.LC2(%rip), %xmm1, %xmm11
	vcmpltsd	%xmm13, %xmm1, %xmm1
	vblendvpd	%xmm1, %xmm11, %xmm10, %xmm1
	vmovapd	%xmm0, %xmm10
	vxorpd	.LC2(%rip), %xmm0, %xmm11
	vcmpltsd	%xmm13, %xmm0, %xmm0
	vblendvpd	%xmm0, %xmm11, %xmm10, %xmm0
	vmaxsd	%xmm8, %xmm0, %xmm0
	vdivsd	%xmm0, %xmm1, %xmm0
	vsubsd	%xmm0, %xmm7, %xmm0
	vdivsd	%xmm6, %xmm0, %xmm0
	vcomisd	%xmm0, %xmm2
	ja	.L113
	vmovsd	.LC0(%rip), %xmm0
.L7:
	vmovsd	120(%rcx), %xmm10
	vcomisd	232(%rcx), %xmm10
	jbe	.L104
	vmovsd	208(%rcx), %xmm10
	vmulsd	200(%rcx), %xmm10, %xmm10
	vdivsd	%xmm10, %xmm1, %xmm1
	vsubsd	%xmm1, %xmm9, %xmm1
	vaddsd	%xmm1, %xmm1, %xmm1
	vmovsd	.LC0(%rip), %xmm11
	vmovapd	%xmm1, %xmm12
	vcmpltsd	%xmm11, %xmm1, %xmm1
	vblendvpd	%xmm1, %xmm12, %xmm11, %xmm10
	vmaxsd	%xmm10, %xmm0, %xmm1
	vmovapd	%xmm1, %xmm0
	jmp	.L9
.L112:
	leaq	-56(%rdx), %rcx
	movl	$0, %esi
	vmovsd	.LC0(%rip), %xmm11
	vsubsd	%xmm14, %xmm11, %xmm7
	vmovsd	%xmm7, -96(%rsp)
	vmovsd	%xmm14, -104(%rsp)
	vmovsd	%xmm3, -88(%rsp)
	vmovq	%xmm4, %rax
	vmovq	%xmm5, %rdi
.L19:
	vmovsd	56(%rcx), %xmm7
	vmovsd	112(%rcx), %xmm14
	vmovsd	168(%rcx), %xmm3
	vaddsd	%xmm7, %xmm7, %xmm1
	vmovsd	(%rcx), %xmm5
	vsubsd	%xmm1, %xmm5, %xmm1
	vaddsd	%xmm14, %xmm1, %xmm1
	vmulsd	.LC7(%rip), %xmm14, %xmm2
	vmulsd	.LC8(%rip), %xmm7, %xmm0
	vsubsd	%xmm0, %xmm5, %xmm0
	vaddsd	%xmm2, %xmm0, %xmm0
	vmulsd	%xmm1, %xmm1, %xmm1
	vmulsd	.LC9(%rip), %xmm1, %xmm1
	vmulsd	%xmm0, %xmm0, %xmm0
	vmulsd	.LC10(%rip), %xmm0, %xmm0
	vaddsd	%xmm0, %xmm1, %xmm1
	vaddsd	%xmm14, %xmm14, %xmm0
	vsubsd	%xmm0, %xmm7, %xmm0
	vaddsd	%xmm3, %xmm0, %xmm0
	vsubsd	%xmm3, %xmm7, %xmm6
	vmulsd	%xmm0, %xmm0, %xmm0
	vmulsd	.LC9(%rip), %xmm0, %xmm0
	vmulsd	%xmm6, %xmm6, %xmm6
	vmulsd	.LC10(%rip), %xmm6, %xmm6
	vaddsd	%xmm6, %xmm0, %xmm0
	vaddsd	%xmm3, %xmm3, %xmm6
	vsubsd	%xmm6, %xmm14, %xmm6
	vaddsd	224(%rcx), %xmm6, %xmm6
	vmulsd	.LC8(%rip), %xmm3, %xmm8
	vsubsd	%xmm8, %xmm2, %xmm2
	vaddsd	224(%rcx), %xmm2, %xmm2
	vmulsd	%xmm6, %xmm6, %xmm6
	vmulsd	.LC9(%rip), %xmm6, %xmm6
	vmulsd	%xmm2, %xmm2, %xmm2
	vmulsd	.LC10(%rip), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm6, %xmm6
	vsubsd	%xmm6, %xmm1, %xmm2
	vmovapd	%xmm2, %xmm8
	vxorpd	.LC2(%rip), %xmm2, %xmm4
	vcmpltsd	%xmm13, %xmm2, %xmm2
	vblendvpd	%xmm2, %xmm4, %xmm8, %xmm2
	vaddsd	.LC11(%rip), %xmm1, %xmm1
	vdivsd	%xmm1, %xmm2, %xmm1
	vaddsd	%xmm11, %xmm1, %xmm1
	vaddsd	.LC11(%rip), %xmm0, %xmm0
	vdivsd	%xmm0, %xmm2, %xmm0
	vaddsd	.LC11(%rip), %xmm6, %xmm6
	vdivsd	%xmm6, %xmm2, %xmm2
	vaddsd	%xmm11, %xmm2, %xmm2
	vmulsd	.LC12(%rip), %xmm1, %xmm8
	vaddsd	%xmm11, %xmm0, %xmm0
	vmulsd	.LC13(%rip), %xmm0, %xmm0
	vmulsd	.LC14(%rip), %xmm2, %xmm12
	vaddsd	%xmm0, %xmm8, %xmm9
	vaddsd	%xmm12, %xmm9, %xmm9
	vdivsd	%xmm9, %xmm11, %xmm9
	vmulsd	.LC15(%rip), %xmm14, %xmm5
	vmulsd	.LC16(%rip), %xmm14, %xmm4
	vmovsd	%xmm4, -112(%rsp)
	vmovsd	.LC17(%rip), %xmm10
	vmulsd	%xmm10, %xmm14, %xmm15
	vmulsd	(%rcx), %xmm10, %xmm6
	vmulsd	.LC18(%rip), %xmm7, %xmm4
	vaddsd	%xmm4, %xmm6, %xmm6
	vmovsd	%xmm5, -120(%rsp)
	vaddsd	%xmm5, %xmm6, %xmm6
	vmulsd	%xmm9, %xmm8, %xmm8
	vmulsd	%xmm8, %xmm6, %xmm4
	vmovsd	.LC19(%rip), %xmm8
	vmulsd	%xmm8, %xmm7, %xmm6
	vaddsd	-112(%rsp), %xmm6, %xmm5
	vmulsd	%xmm10, %xmm3, %xmm6
	vaddsd	%xmm6, %xmm5, %xmm6
	vmulsd	%xmm9, %xmm0, %xmm5
	vmulsd	%xmm5, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm4, %xmm6
	vmulsd	.LC16(%rip), %xmm3, %xmm4
	vaddsd	%xmm15, %xmm4, %xmm4
	vmulsd	224(%rcx), %xmm8, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmulsd	%xmm9, %xmm12, %xmm12
	vmulsd	%xmm12, %xmm4, %xmm9
	vaddsd	%xmm9, %xmm6, %xmm6
	vmulsd	-104(%rsp), %xmm6, %xmm6
	vmulsd	-96(%rsp), %xmm14, %xmm9
	vaddsd	%xmm9, %xmm6, %xmm5
	vmulsd	.LC14(%rip), %xmm1, %xmm1
	vmulsd	.LC12(%rip), %xmm2, %xmm2
	vaddsd	%xmm1, %xmm0, %xmm12
	vaddsd	%xmm2, %xmm12, %xmm12
	vdivsd	%xmm12, %xmm11, %xmm12
	vmulsd	(%rcx), %xmm8, %xmm6
	vmulsd	.LC16(%rip), %xmm7, %xmm4
	vaddsd	%xmm4, %xmm6, %xmm6
	vaddsd	%xmm15, %xmm6, %xmm15
	vmulsd	%xmm12, %xmm1, %xmm1
	vmulsd	%xmm1, %xmm15, %xmm1
	vmulsd	%xmm10, %xmm7, %xmm7
	vaddsd	-112(%rsp), %xmm7, %xmm7
	vmulsd	%xmm8, %xmm3, %xmm8
	vaddsd	%xmm8, %xmm7, %xmm8
	vmulsd	%xmm12, %xmm0, %xmm0
	vmulsd	%xmm0, %xmm8, %xmm0
	vaddsd	%xmm0, %xmm1, %xmm0
	vmulsd	.LC18(%rip), %xmm3, %xmm3
	vaddsd	-120(%rsp), %xmm3, %xmm3
	vmulsd	224(%rcx), %xmm10, %xmm1
	vaddsd	%xmm1, %xmm3, %xmm3
	vmulsd	%xmm12, %xmm2, %xmm2
	vmulsd	%xmm2, %xmm3, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	vmulsd	-104(%rsp), %xmm0, %xmm0
	vaddsd	%xmm0, %xmm9, %xmm9
	vsubsd	%xmm14, %xmm5, %xmm0
	vsubsd	%xmm9, %xmm14, %xmm1
	vmulsd	%xmm1, %xmm0, %xmm0
	vcmplesd	%xmm13, %xmm0, %xmm1
	vblendvpd	%xmm1, %xmm14, %xmm5, %xmm14
	vblendvpd	%xmm1, %xmm14, %xmm9, %xmm9
	vmovsd	%xmm14, 168(%rsp,%rsi)
	vmovsd	%xmm9, 232(%rsp,%rsi)
	addq	$8, %rcx
	addq	$8, %rsi
	cmpq	$56, %rsi
	jne	.L19
	vmovsd	-88(%rsp), %xmm3
	vmovq	%rax, %xmm4
	vmovq	%rdi, %xmm5
	vcomisd	168(%rsp), %xmm4
	jbe	.L20
	movq	%rax, 168(%rsp)
.L20:
	vcomisd	200(%rsp), %xmm5
	jbe	.L22
	vmovsd	%xmm5, 200(%rsp)
.L22:
	vcomisd	232(%rsp), %xmm4
	jbe	.L24
	vmovsd	%xmm4, 232(%rsp)
.L24:
	vcomisd	264(%rsp), %xmm5
	jbe	.L26
	vmovsd	%xmm5, 264(%rsp)
.L26:
	testq	%rbp, %rbp
	js	.L28
	movq	%r14, %rax
	movl	$0, %edi
	testq	%rbx, %rbx
	je	.L29
	movl	$1, %edi
	cmpq	$0, (%r11,%rbp,8)
	jne	.L29
	cmpq	$0, 8(%r11,%rbp,8)
	setne	%dil
	movzbl	%dil, %edi
.L29:
	vmovsd	296(%rsp), %xmm0
	vcomisd	%xmm0, %xmm3
	jbe	.L30
	vcomisd	%xmm13, %xmm0
	ja	.L32
.L30:
	vmovsd	232(%rsp), %xmm2
	vcomisd	%xmm2, %xmm3
	jbe	.L33
	vcomisd	%xmm13, %xmm2
	ja	.L32
.L33:
	vmovsd	328(%rsp), %xmm8
	vcomisd	%xmm8, %xmm3
	jbe	.L35
	vcomisd	%xmm13, %xmm8
	ja	.L32
.L35:
	vmovsd	264(%rsp), %xmm12
	vcomisd	%xmm12, %xmm3
	jbe	.L37
	vcomisd	%xmm13, %xmm12
	ja	.L32
.L37:
	vmovsd	304(%rsp), %xmm6
	vmovsd	240(%rsp), %xmm7
	vmulsd	336(%rsp), %xmm8, %xmm1
	vdivsd	%xmm0, %xmm1, %xmm1
	vsqrtsd	%xmm1, %xmm1, %xmm1
	vmulsd	272(%rsp), %xmm12, %xmm9
	vdivsd	%xmm2, %xmm9, %xmm9
	vsqrtsd	%xmm9, %xmm9, %xmm9
	vsubsd	%xmm1, %xmm6, %xmm11
	vsubsd	%xmm9, %xmm7, %xmm10
	vminsd	%xmm10, %xmm11, %xmm15
	vmovsd	%xmm15, -120(%rsp)
	vmovsd	%xmm15, -104(%rsp)
	vaddsd	%xmm1, %xmm6, %xmm1
	vaddsd	%xmm9, %xmm7, %xmm9
	vmaxsd	%xmm9, %xmm1, %xmm1
	vmovsd	%xmm1, -112(%rsp)
	vmovsd	312(%rsp), %xmm11
	vmovsd	320(%rsp), %xmm10
	vmovsd	248(%rsp), %xmm9
	vmovsd	%xmm0, -72(%rsp)
	vmulsd	%xmm6, %xmm0, %xmm1
	vmovq	%xmm1, %rcx
	vmovsd	%xmm1, -64(%rsp)
	vmulsd	%xmm11, %xmm0, %xmm1
	vmovq	%xmm1, %r9
	vmovsd	%xmm1, -56(%rsp)
	vmulsd	%xmm10, %xmm0, %xmm1
	vmovq	%xmm1, %r10
	vmovsd	%xmm1, -48(%rsp)
	vmulsd	%xmm6, %xmm6, %xmm1
	vmulsd	%xmm11, %xmm11, %xmm14
	vaddsd	%xmm14, %xmm1, %xmm14
	vmulsd	%xmm10, %xmm10, %xmm1
	vaddsd	%xmm1, %xmm14, %xmm1
	vmulsd	.LC20(%rip), %xmm0, %xmm14
	vmulsd	%xmm14, %xmm1, %xmm1
	vaddsd	344(%rsp), %xmm1, %xmm1
	vmovq	%xmm1, %r8
	vmovsd	%xmm1, -40(%rsp)
	vmovsd	%xmm2, -24(%rsp)
	vmulsd	%xmm7, %xmm2, %xmm1
	vmovsd	%xmm1, -16(%rsp)
	vmulsd	%xmm9, %xmm2, %xmm15
	vmovq	%xmm15, %r12
	vmovsd	%xmm15, -8(%rsp)
	vmulsd	256(%rsp), %xmm2, %xmm15
	vmovq	%xmm15, %r13
	vmovsd	%xmm15, (%rsp)
	vmulsd	%xmm7, %xmm7, %xmm14
	vmulsd	%xmm9, %xmm9, %xmm15
	vaddsd	%xmm15, %xmm14, %xmm15
	vmovsd	256(%rsp), %xmm14
	vmulsd	%xmm14, %xmm14, %xmm14
	vaddsd	%xmm14, %xmm15, %xmm14
	vmulsd	.LC20(%rip), %xmm2, %xmm15
	vmulsd	%xmm15, %xmm14, %xmm14
	vaddsd	280(%rsp), %xmm14, %xmm14
	vmovsd	%xmm14, 8(%rsp)
	movq	%rcx, 24(%rsp)
	vmovq	%rcx, %xmm15
	vmulsd	%xmm15, %xmm6, %xmm15
	vaddsd	%xmm8, %xmm15, %xmm15
	vmovsd	%xmm15, 32(%rsp)
	vmovq	%rcx, %xmm15
	vmulsd	%xmm15, %xmm11, %xmm11
	vmovsd	%xmm11, 40(%rsp)
	vmulsd	%xmm15, %xmm10, %xmm10
	vmovsd	%xmm10, 48(%rsp)
	vmovq	%r8, %xmm15
	vaddsd	%xmm15, %xmm8, %xmm10
	vmulsd	%xmm6, %xmm10, %xmm10
	vmovsd	%xmm10, 56(%rsp)
	vmovsd	%xmm1, 72(%rsp)
	vmulsd	%xmm1, %xmm7, %xmm10
	vaddsd	%xmm12, %xmm10, %xmm10
	vmovsd	%xmm10, 80(%rsp)
	vmulsd	%xmm1, %xmm9, %xmm9
	vmovsd	%xmm9, 88(%rsp)
	vmulsd	256(%rsp), %xmm1, %xmm9
	vmovsd	%xmm9, 96(%rsp)
	vaddsd	%xmm14, %xmm12, %xmm9
	vmulsd	%xmm7, %xmm9, %xmm9
	vmovsd	%xmm9, 104(%rsp)
	testl	%edi, %edi
	jne	.L114
	vmovsd	-120(%rsp), %xmm15
	vcomisd	%xmm13, %xmm15
	jnb	.L115
	vmovsd	-112(%rsp), %xmm15
	vsubsd	%xmm7, %xmm15, %xmm10
	vmovsd	-120(%rsp), %xmm15
	vsubsd	%xmm6, %xmm15, %xmm9
	vmulsd	%xmm10, %xmm2, %xmm11
	vmulsd	%xmm9, %xmm0, %xmm0
	vmulsd	%xmm10, %xmm1, %xmm1
	vmovq	%rcx, %xmm2
	vmulsd	%xmm9, %xmm2, %xmm2
	vsubsd	%xmm2, %xmm1, %xmm1
	vaddsd	%xmm8, %xmm1, %xmm1
	vsubsd	%xmm12, %xmm1, %xmm1
	vsubsd	%xmm0, %xmm11, %xmm2
	vdivsd	%xmm2, %xmm1, %xmm1
	vsubsd	%xmm6, %xmm1, %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vaddsd	%xmm8, %xmm2, %xmm2
	vxorpd	%xmm15, %xmm15, %xmm15
	vcomisd	%xmm15, %xmm1
	jb	.L108
	vmovsd	-120(%rsp), %xmm15
	vsubsd	%xmm1, %xmm15, %xmm12
	vdivsd	%xmm12, %xmm0, %xmm11
	vmulsd	%xmm11, %xmm1, %xmm15
	vmovq	%r9, %xmm7
	vmulsd	%xmm9, %xmm7, %xmm0
	vdivsd	%xmm12, %xmm0, %xmm7
	vmovq	%xmm7, %r12
	vmovq	%r10, %xmm7
	vmulsd	%xmm9, %xmm7, %xmm0
	vdivsd	%xmm12, %xmm0, %xmm7
	vmovq	%xmm7, %r13
	vmulsd	%xmm2, %xmm1, %xmm0
	vmulsd	%xmm8, %xmm6, %xmm6
	vsubsd	%xmm6, %xmm0, %xmm0
	vdivsd	%xmm12, %xmm0, %xmm0
	vmovq	%r8, %xmm7
	vmulsd	%xmm9, %xmm7, %xmm1
	vdivsd	%xmm12, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	leaq	24(%rsp), %rcx
	leaq	-72(%rsp), %rsi
.L56:
	vmovsd	%xmm11, 120(%rsp)
	vmovsd	%xmm15, 128(%rsp)
	movq	%r12, 136(%rsp)
	movq	%r13, 144(%rsp)
	vmovsd	%xmm0, 152(%rsp)
	movl	$0, %edi
	vmovsd	-104(%rsp), %xmm1
.L59:
	vmovsd	120(%rsp,%rdi), %xmm0
	vsubsd	(%rsi,%rdi), %xmm0, %xmm0
	vmulsd	%xmm1, %xmm0, %xmm0
	vaddsd	(%rcx,%rdi), %xmm0, %xmm0
	vmovsd	%xmm0, (%rax,%rdi)
	addq	$8, %rdi
	cmpq	$40, %rdi
	jne	.L59
	jmp	.L60
.L32:
	movq	$0x000000000, (%rax)
	movq	$0x000000000, 8(%rax)
	movq	$0x000000000, 16(%rax)
	movq	$0x000000000, 24(%rax)
	movq	$0x000000000, 32(%rax)
.L60:
	vmovsd	64(%rdx), %xmm0
	vmovsd	8(%rdx), %xmm1
	vsubsd	%xmm1, %xmm0, %xmm6
	vxorpd	.LC2(%rip), %xmm6, %xmm7
	vcmpltsd	%xmm13, %xmm6, %xmm6
	vblendvpd	%xmm6, %xmm7, %xmm13, %xmm2
	vmulsd	-80(%rsp), %xmm2, %xmm2
	vmovsd	(%rdx), %xmm6
	vmovsd	16(%rdx), %xmm8
	vmovsd	24(%rdx), %xmm7
	vmulsd	%xmm1, %xmm1, %xmm1
	vmulsd	%xmm8, %xmm8, %xmm8
	vaddsd	%xmm8, %xmm1, %xmm1
	vmulsd	%xmm7, %xmm7, %xmm7
	vaddsd	%xmm7, %xmm1, %xmm1
	vmovsd	.LC20(%rip), %xmm7
	vmulsd	%xmm7, %xmm6, %xmm8
	vmulsd	%xmm8, %xmm1, %xmm1
	vaddsd	48(%rdx), %xmm1, %xmm1
	vmovsd	56(%rdx), %xmm8
	vmovsd	72(%rdx), %xmm10
	vmovsd	80(%rdx), %xmm9
	vmulsd	%xmm0, %xmm0, %xmm0
	vmulsd	%xmm10, %xmm10, %xmm10
	vaddsd	%xmm10, %xmm0, %xmm0
	vmulsd	%xmm9, %xmm9, %xmm9
	vaddsd	%xmm9, %xmm0, %xmm0
	vmulsd	%xmm7, %xmm8, %xmm7
	vmulsd	%xmm7, %xmm0, %xmm0
	vaddsd	104(%rdx), %xmm0, %xmm0
	vsubsd	%xmm8, %xmm6, %xmm6
	vmulsd	%xmm2, %xmm6, %xmm6
	vaddsd	(%rax), %xmm6, %xmm6
	vmovsd	%xmm6, (%rax)
	vmovsd	(%rdx), %xmm6
	vmulsd	8(%rdx), %xmm6, %xmm6
	vmovsd	56(%rdx), %xmm7
	vmulsd	64(%rdx), %xmm7, %xmm7
	vsubsd	%xmm7, %xmm6, %xmm6
	vmulsd	%xmm2, %xmm6, %xmm6
	vaddsd	8(%rax), %xmm6, %xmm6
	vmovsd	%xmm6, 8(%rax)
	vmovsd	(%rdx), %xmm6
	vmulsd	16(%rdx), %xmm6, %xmm6
	vmovsd	56(%rdx), %xmm7
	vmulsd	72(%rdx), %xmm7, %xmm7
	vsubsd	%xmm7, %xmm6, %xmm6
	vmulsd	%xmm2, %xmm6, %xmm6
	vaddsd	16(%rax), %xmm6, %xmm6
	vmovsd	%xmm6, 16(%rax)
	vmovsd	(%rdx), %xmm6
	vmulsd	24(%rdx), %xmm6, %xmm6
	vmovsd	56(%rdx), %xmm7
	vmulsd	80(%rdx), %xmm7, %xmm7
	vsubsd	%xmm7, %xmm6, %xmm6
	vmulsd	%xmm2, %xmm6, %xmm6
	vaddsd	24(%rax), %xmm6, %xmm6
	vmovsd	%xmm6, 24(%rax)
	vsubsd	%xmm0, %xmm1, %xmm1
	vmulsd	%xmm2, %xmm1, %xmm1
	vaddsd	32(%rax), %xmm1, %xmm1
	vmovsd	%xmm1, 32(%rax)
.L28:
	movl	$0, %eax
	.p2align 5
.L63:
	vmovsd	168(%rsp,%rax), %xmm0
	vmovsd	%xmm0, 296(%rsp,%rax)
	addq	$8, %rax
	cmpq	$56, %rax
	jne	.L63
	leaq	1(%rbp), %rax
	addq	$56, %rdx
	addq	$40, %r14
	cmpq	%r15, %rbp
	je	.L1
	movq	%rax, %rbp
.L65:
	leaq	-168(%rdx), %rax
	vmovsd	.LC0(%rip), %xmm14
	vmovsd	.LC3(%rip), %xmm8
	vmovsd	.LC4(%rip), %xmm7
	vmovsd	.LC5(%rip), %xmm6
	vmovapd	%xmm14, %xmm2
	vmovsd	.LC6(%rip), %xmm9
	jmp	.L15
.L114:
	movl	$0, %ecx
	vxorpd	%xmm0, %xmm0, %xmm0
	vmovsd	-120(%rsp), %xmm7
	vcomisd	%xmm0, %xmm7
	jbe	.L105
.L46:
	vmovsd	24(%rsp,%rcx), %xmm0
	vmovsd	%xmm0, (%rax,%rcx)
	addq	$8, %rcx
	cmpq	$40, %rcx
	jne	.L46
	jmp	.L60
.L105:
	vxorpd	%xmm0, %xmm0, %xmm0
	vcomisd	-112(%rsp), %xmm0
	ja	.L116
	vmovsd	-104(%rsp), %xmm7
	vmovsd	-112(%rsp), %xmm8
	vmulsd	%xmm8, %xmm7, %xmm6
	movl	$0, %ecx
	leaq	24(%rsp), %r8
	leaq	72(%rsp), %rdi
	leaq	-72(%rsp), %rsi
	vsubsd	%xmm7, %xmm8, %xmm2
.L50:
	vmulsd	(%rcx,%r8), %xmm8, %xmm0
	vmulsd	(%rcx,%rdi), %xmm7, %xmm1
	vsubsd	%xmm1, %xmm0, %xmm0
	vmovsd	-24(%rsp,%rcx), %xmm1
	vsubsd	(%rcx,%rsi), %xmm1, %xmm1
	vmulsd	%xmm6, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vdivsd	%xmm2, %xmm0, %xmm0
	vmovsd	%xmm0, (%rax,%rcx)
	addq	$8, %rcx
	cmpq	$40, %rcx
	jne	.L50
	jmp	.L60
.L116:
	movl	$0, %ecx
.L49:
	vmovsd	72(%rsp,%rcx), %xmm0
	vmovsd	%xmm0, (%rax,%rcx)
	addq	$8, %rcx
	cmpq	$40, %rcx
	jne	.L49
	jmp	.L60
.L115:
	movl	$0, %ecx
.L53:
	vmovsd	24(%rsp,%rcx), %xmm0
	vmovsd	%xmm0, (%rax,%rcx)
	addq	$8, %rcx
	cmpq	$40, %rcx
	jne	.L53
	jmp	.L60
.L108:
	vxorpd	%xmm0, %xmm0, %xmm0
	vmovsd	-112(%rsp), %xmm8
	vcomisd	%xmm0, %xmm8
	jb	.L109
	vsubsd	%xmm1, %xmm8, %xmm0
	vdivsd	%xmm0, %xmm11, %xmm11
	vmulsd	%xmm11, %xmm1, %xmm15
	vmovq	%r12, %xmm6
	vmulsd	%xmm10, %xmm6, %xmm6
	vdivsd	%xmm0, %xmm6, %xmm6
	vmovq	%xmm6, %r12
	vmovq	%r13, %xmm6
	vmulsd	%xmm10, %xmm6, %xmm6
	vdivsd	%xmm0, %xmm6, %xmm6
	vmovq	%xmm6, %r13
	vmulsd	%xmm2, %xmm1, %xmm1
	vmulsd	%xmm12, %xmm7, %xmm7
	vsubsd	%xmm7, %xmm1, %xmm1
	vdivsd	%xmm0, %xmm1, %xmm1
	vmulsd	%xmm10, %xmm14, %xmm14
	vdivsd	%xmm0, %xmm14, %xmm0
	vaddsd	%xmm0, %xmm1, %xmm0
	vmovsd	%xmm8, -104(%rsp)
	leaq	72(%rsp), %rcx
	leaq	-24(%rsp), %rsi
	jmp	.L56
.L109:
	movl	$0, %ecx
.L57:
	vmovsd	72(%rsp,%rcx), %xmm0
	vmovsd	%xmm0, (%rax,%rcx)
	addq	$8, %rcx
	cmpq	$40, %rcx
	jne	.L57
	jmp	.L60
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

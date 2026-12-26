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
	movq	%rdx, %r11
	movq	%rcx, %rbx
	leaq	112(%rsi), %rdx
	leaq	-40(%r8), %r14
	movq	$-1, %rbp
	vxorpd	%xmm14, %xmm14, %xmm14
	vmovapd	%xmm1, %xmm5
	vmovapd	%xmm2, %xmm6
	jmp	.L64
.L111:
	vmaxsd	%xmm14, %xmm1, %xmm1
	jmp	.L7
.L102:
	vmovsd	.LC0(%rip), %xmm1
.L9:
	vminsd	%xmm1, %xmm13, %xmm13
	addq	$56, %rax
	cmpq	%rdx, %rax
	je	.L110
.L15:
	movq	%rax, %rcx
	vmovsd	256(%rax), %xmm2
	vsubsd	144(%rax), %xmm2, %xmm2
	vmovsd	312(%rax), %xmm1
	vsubsd	88(%rax), %xmm1, %xmm1
	vmovapd	%xmm2, %xmm10
	vxorpd	.LC2(%rip), %xmm2, %xmm11
	vcmpltsd	%xmm14, %xmm2, %xmm2
	vblendvpd	%xmm2, %xmm11, %xmm10, %xmm2
	vmovapd	%xmm1, %xmm10
	vxorpd	.LC2(%rip), %xmm1, %xmm11
	vcmpltsd	%xmm14, %xmm1, %xmm1
	vblendvpd	%xmm1, %xmm11, %xmm10, %xmm1
	vmaxsd	%xmm8, %xmm1, %xmm1
	vdivsd	%xmm1, %xmm2, %xmm1
	vsubsd	%xmm1, %xmm7, %xmm1
	vdivsd	%xmm4, %xmm1, %xmm1
	vcomisd	%xmm1, %xmm3
	ja	.L111
	vmovsd	.LC0(%rip), %xmm1
.L7:
	vmovsd	120(%rcx), %xmm10
	vcomisd	232(%rcx), %xmm10
	jbe	.L102
	vmovsd	208(%rcx), %xmm10
	vmulsd	200(%rcx), %xmm10, %xmm10
	vdivsd	%xmm10, %xmm2, %xmm2
	vsubsd	%xmm2, %xmm9, %xmm2
	vaddsd	%xmm2, %xmm2, %xmm2
	vmovsd	.LC0(%rip), %xmm11
	vmovapd	%xmm2, %xmm12
	vcmpltsd	%xmm11, %xmm2, %xmm2
	vblendvpd	%xmm2, %xmm12, %xmm11, %xmm10
	vmaxsd	%xmm10, %xmm1, %xmm2
	vmovapd	%xmm2, %xmm1
	jmp	.L9
.L110:
	leaq	-56(%rdx), %rax
	movl	$0, %ecx
	vmovsd	.LC0(%rip), %xmm12
	vsubsd	%xmm13, %xmm12, %xmm3
	vmovsd	%xmm3, -96(%rsp)
	vmovsd	%xmm13, -104(%rsp)
	vmovsd	%xmm0, -88(%rsp)
	vmovq	%xmm5, %rsi
	vmovq	%xmm6, %rdi
.L18:
	vmovsd	56(%rax), %xmm7
	vmovsd	112(%rax), %xmm3
	vmovsd	168(%rax), %xmm2
	vaddsd	%xmm7, %xmm7, %xmm4
	vmovsd	(%rax), %xmm6
	vsubsd	%xmm4, %xmm6, %xmm4
	vaddsd	%xmm3, %xmm4, %xmm4
	vmulsd	.LC7(%rip), %xmm3, %xmm1
	vmulsd	.LC8(%rip), %xmm7, %xmm0
	vsubsd	%xmm0, %xmm6, %xmm0
	vaddsd	%xmm1, %xmm0, %xmm0
	vmulsd	%xmm4, %xmm4, %xmm4
	vmulsd	.LC9(%rip), %xmm4, %xmm4
	vmulsd	%xmm0, %xmm0, %xmm0
	vmulsd	.LC10(%rip), %xmm0, %xmm0
	vaddsd	%xmm0, %xmm4, %xmm4
	vaddsd	%xmm3, %xmm3, %xmm0
	vsubsd	%xmm0, %xmm7, %xmm0
	vaddsd	%xmm2, %xmm0, %xmm0
	vsubsd	%xmm2, %xmm7, %xmm8
	vmulsd	%xmm0, %xmm0, %xmm0
	vmulsd	.LC9(%rip), %xmm0, %xmm0
	vmulsd	%xmm8, %xmm8, %xmm8
	vmulsd	.LC10(%rip), %xmm8, %xmm8
	vaddsd	%xmm8, %xmm0, %xmm0
	vaddsd	%xmm2, %xmm2, %xmm8
	vsubsd	%xmm8, %xmm3, %xmm8
	vaddsd	224(%rax), %xmm8, %xmm8
	vmulsd	.LC8(%rip), %xmm2, %xmm9
	vsubsd	%xmm9, %xmm1, %xmm1
	vaddsd	224(%rax), %xmm1, %xmm1
	vmulsd	%xmm8, %xmm8, %xmm8
	vmulsd	.LC9(%rip), %xmm8, %xmm8
	vmulsd	%xmm1, %xmm1, %xmm1
	vmulsd	.LC10(%rip), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm8, %xmm8
	vsubsd	%xmm8, %xmm4, %xmm1
	vmovapd	%xmm1, %xmm9
	vxorpd	.LC2(%rip), %xmm1, %xmm10
	vcmpltsd	%xmm14, %xmm1, %xmm1
	vblendvpd	%xmm1, %xmm10, %xmm9, %xmm1
	vaddsd	.LC11(%rip), %xmm4, %xmm4
	vdivsd	%xmm4, %xmm1, %xmm4
	vaddsd	%xmm12, %xmm4, %xmm6
	vaddsd	.LC11(%rip), %xmm0, %xmm0
	vdivsd	%xmm0, %xmm1, %xmm0
	vaddsd	.LC11(%rip), %xmm8, %xmm8
	vdivsd	%xmm8, %xmm1, %xmm1
	vaddsd	%xmm12, %xmm1, %xmm1
	vmovsd	.LC12(%rip), %xmm5
	vmovsd	%xmm6, -120(%rsp)
	vmulsd	%xmm6, %xmm5, %xmm8
	vaddsd	%xmm12, %xmm0, %xmm0
	vmulsd	.LC13(%rip), %xmm0, %xmm0
	vmulsd	.LC14(%rip), %xmm1, %xmm11
	vaddsd	%xmm0, %xmm8, %xmm9
	vaddsd	%xmm11, %xmm9, %xmm9
	vdivsd	%xmm9, %xmm12, %xmm9
	vmulsd	.LC15(%rip), %xmm3, %xmm5
	vmovapd	%xmm5, %xmm6
	vmulsd	.LC16(%rip), %xmm3, %xmm13
	vmovsd	.LC17(%rip), %xmm10
	vmulsd	%xmm10, %xmm3, %xmm15
	vmulsd	(%rax), %xmm10, %xmm4
	vmulsd	.LC18(%rip), %xmm7, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm6, -112(%rsp)
	vaddsd	%xmm6, %xmm4, %xmm4
	vmulsd	%xmm9, %xmm8, %xmm8
	vmulsd	%xmm8, %xmm4, %xmm5
	vmovsd	.LC19(%rip), %xmm8
	vmulsd	%xmm8, %xmm7, %xmm4
	vaddsd	%xmm13, %xmm4, %xmm6
	vmulsd	%xmm10, %xmm2, %xmm4
	vaddsd	%xmm4, %xmm6, %xmm4
	vmulsd	%xmm9, %xmm0, %xmm6
	vmulsd	%xmm6, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm5, %xmm4
	vmulsd	.LC16(%rip), %xmm2, %xmm5
	vaddsd	%xmm15, %xmm5, %xmm5
	vmulsd	224(%rax), %xmm8, %xmm6
	vaddsd	%xmm6, %xmm5, %xmm5
	vmulsd	%xmm9, %xmm11, %xmm11
	vmulsd	%xmm11, %xmm5, %xmm9
	vaddsd	%xmm9, %xmm4, %xmm4
	vmulsd	-104(%rsp), %xmm4, %xmm4
	vmulsd	-96(%rsp), %xmm3, %xmm3
	vmovsd	.LC14(%rip), %xmm9
	vmulsd	-120(%rsp), %xmm9, %xmm5
	vmulsd	.LC12(%rip), %xmm1, %xmm1
	vaddsd	%xmm5, %xmm0, %xmm11
	vaddsd	%xmm1, %xmm11, %xmm11
	vdivsd	%xmm11, %xmm12, %xmm11
	vmulsd	(%rax), %xmm8, %xmm9
	vmulsd	.LC16(%rip), %xmm7, %xmm6
	vaddsd	%xmm6, %xmm9, %xmm9
	vaddsd	%xmm15, %xmm9, %xmm9
	vmulsd	%xmm11, %xmm5, %xmm15
	vmulsd	%xmm15, %xmm9, %xmm15
	vmulsd	%xmm10, %xmm7, %xmm7
	vaddsd	%xmm13, %xmm7, %xmm7
	vmulsd	%xmm8, %xmm2, %xmm8
	vaddsd	%xmm8, %xmm7, %xmm8
	vmulsd	%xmm11, %xmm0, %xmm0
	vmulsd	%xmm0, %xmm8, %xmm0
	vaddsd	%xmm0, %xmm15, %xmm0
	vmulsd	.LC18(%rip), %xmm2, %xmm2
	vaddsd	-112(%rsp), %xmm2, %xmm2
	vmulsd	224(%rax), %xmm10, %xmm7
	vaddsd	%xmm7, %xmm2, %xmm2
	vmulsd	%xmm11, %xmm1, %xmm1
	vmulsd	%xmm1, %xmm2, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmulsd	-104(%rsp), %xmm0, %xmm0
	vaddsd	%xmm3, %xmm4, %xmm4
	vmovsd	%xmm4, 168(%rsp,%rcx)
	vaddsd	%xmm0, %xmm3, %xmm3
	vmovsd	%xmm3, 232(%rsp,%rcx)
	addq	$8, %rax
	addq	$8, %rcx
	cmpq	$56, %rcx
	jne	.L18
	vmovsd	-88(%rsp), %xmm0
	vmovq	%rsi, %xmm5
	vmovq	%rdi, %xmm6
	vcomisd	168(%rsp), %xmm5
	jbe	.L19
	movq	%rsi, 168(%rsp)
.L19:
	vcomisd	200(%rsp), %xmm6
	jbe	.L21
	vmovsd	%xmm6, 200(%rsp)
.L21:
	vcomisd	232(%rsp), %xmm5
	jbe	.L23
	vmovsd	%xmm5, 232(%rsp)
.L23:
	vcomisd	264(%rsp), %xmm6
	jbe	.L25
	vmovsd	%xmm6, 264(%rsp)
.L25:
	testq	%rbp, %rbp
	js	.L27
	movq	%r14, %rax
	movl	$0, %edi
	testq	%rbx, %rbx
	je	.L28
	movl	$1, %edi
	cmpq	$0, (%r11,%rbp,8)
	jne	.L28
	cmpq	$0, 8(%r11,%rbp,8)
	setne	%dil
	movzbl	%dil, %edi
.L28:
	vmovsd	296(%rsp), %xmm1
	vcomisd	%xmm1, %xmm0
	jbe	.L29
	vcomisd	%xmm14, %xmm1
	ja	.L31
.L29:
	vmovsd	232(%rsp), %xmm3
	vcomisd	%xmm3, %xmm0
	jbe	.L32
	vcomisd	%xmm14, %xmm3
	ja	.L31
.L32:
	vmovsd	328(%rsp), %xmm8
	vcomisd	%xmm8, %xmm0
	jbe	.L34
	vcomisd	%xmm14, %xmm8
	ja	.L31
.L34:
	vmovsd	264(%rsp), %xmm12
	vcomisd	%xmm12, %xmm0
	jbe	.L36
	vcomisd	%xmm14, %xmm12
	ja	.L31
.L36:
	vmovsd	304(%rsp), %xmm4
	vmovsd	240(%rsp), %xmm7
	vmulsd	336(%rsp), %xmm8, %xmm2
	vdivsd	%xmm1, %xmm2, %xmm2
	vsqrtsd	%xmm2, %xmm2, %xmm2
	vmulsd	272(%rsp), %xmm12, %xmm9
	vdivsd	%xmm3, %xmm9, %xmm9
	vsqrtsd	%xmm9, %xmm9, %xmm9
	vsubsd	%xmm2, %xmm4, %xmm11
	vsubsd	%xmm9, %xmm7, %xmm10
	vminsd	%xmm10, %xmm11, %xmm13
	vmovsd	%xmm13, -120(%rsp)
	vmovsd	%xmm13, -104(%rsp)
	vaddsd	%xmm2, %xmm4, %xmm2
	vaddsd	%xmm9, %xmm7, %xmm9
	vmaxsd	%xmm9, %xmm2, %xmm2
	vmovsd	%xmm2, -112(%rsp)
	vmovsd	312(%rsp), %xmm11
	vmovsd	320(%rsp), %xmm10
	vmovsd	248(%rsp), %xmm9
	vmovsd	%xmm1, -72(%rsp)
	vmulsd	%xmm4, %xmm1, %xmm2
	vmovq	%xmm2, %rcx
	vmovsd	%xmm2, -64(%rsp)
	vmulsd	%xmm11, %xmm1, %xmm2
	vmovq	%xmm2, %r9
	vmovsd	%xmm2, -56(%rsp)
	vmulsd	%xmm10, %xmm1, %xmm2
	vmovq	%xmm2, %r10
	vmovsd	%xmm2, -48(%rsp)
	vmulsd	%xmm4, %xmm4, %xmm2
	vmulsd	%xmm11, %xmm11, %xmm13
	vaddsd	%xmm13, %xmm2, %xmm13
	vmulsd	%xmm10, %xmm10, %xmm2
	vaddsd	%xmm2, %xmm13, %xmm2
	vmulsd	.LC20(%rip), %xmm1, %xmm13
	vmulsd	%xmm13, %xmm2, %xmm2
	vaddsd	344(%rsp), %xmm2, %xmm2
	vmovq	%xmm2, %r8
	vmovsd	%xmm2, -40(%rsp)
	vmovsd	%xmm3, -24(%rsp)
	vmulsd	%xmm7, %xmm3, %xmm2
	vmovsd	%xmm2, -16(%rsp)
	vmulsd	%xmm9, %xmm3, %xmm13
	vmovq	%xmm13, %r12
	vmovsd	%xmm13, -8(%rsp)
	vmulsd	256(%rsp), %xmm3, %xmm13
	vmovq	%xmm13, %r13
	vmovsd	%xmm13, (%rsp)
	vmulsd	%xmm7, %xmm7, %xmm13
	vmulsd	%xmm9, %xmm9, %xmm15
	vaddsd	%xmm15, %xmm13, %xmm15
	vmovsd	256(%rsp), %xmm13
	vmulsd	%xmm13, %xmm13, %xmm13
	vaddsd	%xmm13, %xmm15, %xmm13
	vmulsd	.LC20(%rip), %xmm3, %xmm15
	vmulsd	%xmm15, %xmm13, %xmm13
	vaddsd	280(%rsp), %xmm13, %xmm13
	vmovsd	%xmm13, 8(%rsp)
	movq	%rcx, 24(%rsp)
	vmovq	%rcx, %xmm15
	vmulsd	%xmm15, %xmm4, %xmm15
	vaddsd	%xmm8, %xmm15, %xmm15
	vmovsd	%xmm15, 32(%rsp)
	vmovq	%rcx, %xmm15
	vmulsd	%xmm15, %xmm11, %xmm11
	vmovsd	%xmm11, 40(%rsp)
	vmulsd	%xmm15, %xmm10, %xmm10
	vmovsd	%xmm10, 48(%rsp)
	vmovq	%r8, %xmm15
	vaddsd	%xmm15, %xmm8, %xmm10
	vmulsd	%xmm4, %xmm10, %xmm10
	vmovsd	%xmm10, 56(%rsp)
	vmovsd	%xmm2, 72(%rsp)
	vmulsd	%xmm2, %xmm7, %xmm10
	vaddsd	%xmm12, %xmm10, %xmm10
	vmovsd	%xmm10, 80(%rsp)
	vmulsd	%xmm2, %xmm9, %xmm9
	vmovsd	%xmm9, 88(%rsp)
	vmulsd	256(%rsp), %xmm2, %xmm9
	vmovsd	%xmm9, 96(%rsp)
	vaddsd	%xmm13, %xmm12, %xmm9
	vmulsd	%xmm7, %xmm9, %xmm9
	vmovsd	%xmm9, 104(%rsp)
	testl	%edi, %edi
	jne	.L112
	vmovsd	-120(%rsp), %xmm15
	vcomisd	%xmm14, %xmm15
	jnb	.L113
	vmovsd	-112(%rsp), %xmm15
	vsubsd	%xmm7, %xmm15, %xmm10
	vmovsd	-120(%rsp), %xmm15
	vsubsd	%xmm4, %xmm15, %xmm9
	vmulsd	%xmm10, %xmm3, %xmm11
	vmulsd	%xmm9, %xmm1, %xmm1
	vmulsd	%xmm10, %xmm2, %xmm2
	vmovq	%rcx, %xmm3
	vmulsd	%xmm9, %xmm3, %xmm3
	vsubsd	%xmm3, %xmm2, %xmm2
	vaddsd	%xmm8, %xmm2, %xmm2
	vsubsd	%xmm12, %xmm2, %xmm2
	vsubsd	%xmm1, %xmm11, %xmm3
	vdivsd	%xmm3, %xmm2, %xmm2
	vsubsd	%xmm4, %xmm2, %xmm3
	vmulsd	%xmm1, %xmm3, %xmm3
	vaddsd	%xmm8, %xmm3, %xmm3
	vxorpd	%xmm15, %xmm15, %xmm15
	vcomisd	%xmm15, %xmm2
	jb	.L106
	vmovsd	-120(%rsp), %xmm15
	vsubsd	%xmm2, %xmm15, %xmm12
	vdivsd	%xmm12, %xmm1, %xmm11
	vmulsd	%xmm11, %xmm2, %xmm15
	vmovq	%r9, %xmm7
	vmulsd	%xmm9, %xmm7, %xmm1
	vdivsd	%xmm12, %xmm1, %xmm7
	vmovq	%xmm7, %r12
	vmovq	%r10, %xmm7
	vmulsd	%xmm9, %xmm7, %xmm1
	vdivsd	%xmm12, %xmm1, %xmm7
	vmovq	%xmm7, %r13
	vmulsd	%xmm3, %xmm2, %xmm1
	vmulsd	%xmm8, %xmm4, %xmm4
	vsubsd	%xmm4, %xmm1, %xmm1
	vdivsd	%xmm12, %xmm1, %xmm1
	vmovq	%r8, %xmm3
	vmulsd	%xmm9, %xmm3, %xmm2
	vdivsd	%xmm12, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	leaq	24(%rsp), %rcx
	leaq	-72(%rsp), %rsi
.L55:
	vmovsd	%xmm11, 120(%rsp)
	vmovsd	%xmm15, 128(%rsp)
	movq	%r12, 136(%rsp)
	movq	%r13, 144(%rsp)
	vmovsd	%xmm1, 152(%rsp)
	movl	$0, %edi
	vmovsd	-104(%rsp), %xmm2
.L58:
	vmovsd	120(%rsp,%rdi), %xmm1
	vsubsd	(%rsi,%rdi), %xmm1, %xmm1
	vmulsd	%xmm2, %xmm1, %xmm1
	vaddsd	(%rcx,%rdi), %xmm1, %xmm1
	vmovsd	%xmm1, (%rax,%rdi)
	addq	$8, %rdi
	cmpq	$40, %rdi
	jne	.L58
	jmp	.L59
.L31:
	movq	$0x000000000, (%rax)
	movq	$0x000000000, 8(%rax)
	movq	$0x000000000, 16(%rax)
	movq	$0x000000000, 24(%rax)
	movq	$0x000000000, 32(%rax)
.L59:
	vmovsd	64(%rdx), %xmm1
	vmovsd	8(%rdx), %xmm2
	vsubsd	%xmm2, %xmm1, %xmm4
	vxorpd	.LC2(%rip), %xmm4, %xmm7
	vcmpltsd	%xmm14, %xmm4, %xmm4
	vblendvpd	%xmm4, %xmm7, %xmm14, %xmm3
	vmulsd	-80(%rsp), %xmm3, %xmm3
	vmovsd	(%rdx), %xmm4
	vmovsd	16(%rdx), %xmm8
	vmovsd	24(%rdx), %xmm7
	vmulsd	%xmm2, %xmm2, %xmm2
	vmulsd	%xmm8, %xmm8, %xmm8
	vaddsd	%xmm8, %xmm2, %xmm2
	vmulsd	%xmm7, %xmm7, %xmm7
	vaddsd	%xmm7, %xmm2, %xmm2
	vmovsd	.LC20(%rip), %xmm7
	vmulsd	%xmm7, %xmm4, %xmm8
	vmulsd	%xmm8, %xmm2, %xmm2
	vaddsd	48(%rdx), %xmm2, %xmm2
	vmovsd	56(%rdx), %xmm8
	vmovsd	72(%rdx), %xmm10
	vmovsd	80(%rdx), %xmm9
	vmulsd	%xmm1, %xmm1, %xmm1
	vmulsd	%xmm10, %xmm10, %xmm10
	vaddsd	%xmm10, %xmm1, %xmm1
	vmulsd	%xmm9, %xmm9, %xmm9
	vaddsd	%xmm9, %xmm1, %xmm1
	vmulsd	%xmm7, %xmm8, %xmm7
	vmulsd	%xmm7, %xmm1, %xmm1
	vaddsd	104(%rdx), %xmm1, %xmm1
	vsubsd	%xmm8, %xmm4, %xmm4
	vmulsd	%xmm3, %xmm4, %xmm4
	vaddsd	(%rax), %xmm4, %xmm4
	vmovsd	%xmm4, (%rax)
	vmovsd	(%rdx), %xmm4
	vmulsd	8(%rdx), %xmm4, %xmm4
	vmovsd	56(%rdx), %xmm7
	vmulsd	64(%rdx), %xmm7, %xmm7
	vsubsd	%xmm7, %xmm4, %xmm4
	vmulsd	%xmm3, %xmm4, %xmm4
	vaddsd	8(%rax), %xmm4, %xmm4
	vmovsd	%xmm4, 8(%rax)
	vmovsd	(%rdx), %xmm4
	vmulsd	16(%rdx), %xmm4, %xmm4
	vmovsd	56(%rdx), %xmm7
	vmulsd	72(%rdx), %xmm7, %xmm7
	vsubsd	%xmm7, %xmm4, %xmm4
	vmulsd	%xmm3, %xmm4, %xmm4
	vaddsd	16(%rax), %xmm4, %xmm4
	vmovsd	%xmm4, 16(%rax)
	vmovsd	(%rdx), %xmm4
	vmulsd	24(%rdx), %xmm4, %xmm4
	vmovsd	56(%rdx), %xmm7
	vmulsd	80(%rdx), %xmm7, %xmm7
	vsubsd	%xmm7, %xmm4, %xmm4
	vmulsd	%xmm3, %xmm4, %xmm4
	vaddsd	24(%rax), %xmm4, %xmm4
	vmovsd	%xmm4, 24(%rax)
	vsubsd	%xmm1, %xmm2, %xmm2
	vmulsd	%xmm3, %xmm2, %xmm2
	vaddsd	32(%rax), %xmm2, %xmm2
	vmovsd	%xmm2, 32(%rax)
.L27:
	movl	$0, %eax
	.p2align 5
.L62:
	vmovsd	168(%rsp,%rax), %xmm1
	vmovsd	%xmm1, 296(%rsp,%rax)
	addq	$8, %rax
	cmpq	$56, %rax
	jne	.L62
	leaq	1(%rbp), %rax
	addq	$56, %rdx
	addq	$40, %r14
	cmpq	%r15, %rbp
	je	.L1
	movq	%rax, %rbp
.L64:
	leaq	-168(%rdx), %rax
	vmovsd	.LC0(%rip), %xmm13
	vmovsd	.LC3(%rip), %xmm8
	vmovsd	.LC4(%rip), %xmm7
	vmovsd	.LC5(%rip), %xmm4
	vmovapd	%xmm13, %xmm3
	vmovsd	.LC6(%rip), %xmm9
	jmp	.L15
.L112:
	movl	$0, %ecx
	vxorpd	%xmm1, %xmm1, %xmm1
	vmovsd	-120(%rsp), %xmm3
	vcomisd	%xmm1, %xmm3
	jbe	.L103
.L45:
	vmovsd	24(%rsp,%rcx), %xmm1
	vmovsd	%xmm1, (%rax,%rcx)
	addq	$8, %rcx
	cmpq	$40, %rcx
	jne	.L45
	jmp	.L59
.L103:
	vxorpd	%xmm1, %xmm1, %xmm1
	vcomisd	-112(%rsp), %xmm1
	ja	.L114
	vmovsd	-104(%rsp), %xmm7
	vmovsd	-112(%rsp), %xmm8
	vmulsd	%xmm8, %xmm7, %xmm4
	movl	$0, %ecx
	leaq	24(%rsp), %r8
	leaq	72(%rsp), %rdi
	leaq	-72(%rsp), %rsi
	vsubsd	%xmm7, %xmm8, %xmm3
.L49:
	vmulsd	(%rcx,%r8), %xmm8, %xmm1
	vmulsd	(%rcx,%rdi), %xmm7, %xmm2
	vsubsd	%xmm2, %xmm1, %xmm1
	vmovsd	-24(%rsp,%rcx), %xmm2
	vsubsd	(%rcx,%rsi), %xmm2, %xmm2
	vmulsd	%xmm4, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	vdivsd	%xmm3, %xmm1, %xmm1
	vmovsd	%xmm1, (%rax,%rcx)
	addq	$8, %rcx
	cmpq	$40, %rcx
	jne	.L49
	jmp	.L59
.L114:
	movl	$0, %ecx
.L48:
	vmovsd	72(%rsp,%rcx), %xmm1
	vmovsd	%xmm1, (%rax,%rcx)
	addq	$8, %rcx
	cmpq	$40, %rcx
	jne	.L48
	jmp	.L59
.L113:
	movl	$0, %ecx
.L52:
	vmovsd	24(%rsp,%rcx), %xmm1
	vmovsd	%xmm1, (%rax,%rcx)
	addq	$8, %rcx
	cmpq	$40, %rcx
	jne	.L52
	jmp	.L59
.L106:
	vxorpd	%xmm1, %xmm1, %xmm1
	vmovsd	-112(%rsp), %xmm9
	vcomisd	%xmm1, %xmm9
	jb	.L107
	vsubsd	%xmm2, %xmm9, %xmm1
	vdivsd	%xmm1, %xmm11, %xmm11
	vmulsd	%xmm11, %xmm2, %xmm15
	vmovq	%r12, %xmm4
	vmulsd	%xmm10, %xmm4, %xmm4
	vdivsd	%xmm1, %xmm4, %xmm4
	vmovq	%xmm4, %r12
	vmovq	%r13, %xmm4
	vmulsd	%xmm10, %xmm4, %xmm4
	vdivsd	%xmm1, %xmm4, %xmm4
	vmovq	%xmm4, %r13
	vmulsd	%xmm3, %xmm2, %xmm2
	vmulsd	%xmm12, %xmm7, %xmm7
	vsubsd	%xmm7, %xmm2, %xmm2
	vdivsd	%xmm1, %xmm2, %xmm2
	vmulsd	%xmm10, %xmm13, %xmm13
	vdivsd	%xmm1, %xmm13, %xmm1
	vaddsd	%xmm1, %xmm2, %xmm1
	vmovsd	%xmm9, -104(%rsp)
	leaq	72(%rsp), %rcx
	leaq	-24(%rsp), %rsi
	jmp	.L55
.L107:
	movl	$0, %ecx
.L56:
	vmovsd	72(%rsp,%rcx), %xmm1
	vmovsd	%xmm1, (%rax,%rcx)
	addq	$8, %rcx
	cmpq	$40, %rcx
	jne	.L56
	jmp	.L59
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

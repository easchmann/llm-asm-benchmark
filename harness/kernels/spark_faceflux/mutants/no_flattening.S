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
	vmovsd	%xmm3, -88(%rsp)
	cmpq	$-1, %rdi
	jl	.L1
	movq	%rdx, %r11
	movq	%rcx, %rbx
	leaq	-40(%r8), %r14
	leaq	56(%rsi), %rdx
	leaq	1(%rdi), %r15
	movq	$-1, %rbp
	vxorpd	%xmm12, %xmm12, %xmm12
	vmovapd	%xmm0, %xmm4
	vmovapd	%xmm1, %xmm6
	vmovapd	%xmm2, %xmm7
	jmp	.L3
.L20:
	movq	$0x000000000, (%rax)
	movq	$0x000000000, 8(%rax)
	movq	$0x000000000, 16(%rax)
	movq	$0x000000000, 24(%rax)
	movq	$0x000000000, 32(%rax)
.L48:
	vmovsd	120(%rdx), %xmm0
	vmovsd	64(%rdx), %xmm1
	vsubsd	%xmm1, %xmm0, %xmm3
	vxorpd	.LC5(%rip), %xmm3, %xmm5
	vcmpltsd	%xmm12, %xmm3, %xmm3
	vblendvpd	%xmm3, %xmm5, %xmm12, %xmm2
	vmulsd	-88(%rsp), %xmm2, %xmm2
	vmovsd	56(%rdx), %xmm3
	vmovsd	72(%rdx), %xmm8
	vmovsd	80(%rdx), %xmm5
	vmulsd	%xmm1, %xmm1, %xmm1
	vmulsd	%xmm8, %xmm8, %xmm8
	vaddsd	%xmm8, %xmm1, %xmm1
	vmulsd	%xmm5, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm1, %xmm1
	vmovsd	.LC16(%rip), %xmm5
	vmulsd	%xmm5, %xmm3, %xmm8
	vmulsd	%xmm8, %xmm1, %xmm1
	vaddsd	104(%rdx), %xmm1, %xmm1
	vmovsd	112(%rdx), %xmm8
	vmovsd	128(%rdx), %xmm10
	vmovsd	136(%rdx), %xmm9
	vmulsd	%xmm0, %xmm0, %xmm0
	vmulsd	%xmm10, %xmm10, %xmm10
	vaddsd	%xmm10, %xmm0, %xmm0
	vmulsd	%xmm9, %xmm9, %xmm9
	vaddsd	%xmm9, %xmm0, %xmm0
	vmulsd	%xmm5, %xmm8, %xmm5
	vmulsd	%xmm5, %xmm0, %xmm0
	vaddsd	160(%rdx), %xmm0, %xmm0
	vsubsd	%xmm8, %xmm3, %xmm3
	vmulsd	%xmm2, %xmm3, %xmm3
	vaddsd	(%rax), %xmm3, %xmm3
	vmovsd	%xmm3, (%rax)
	vmovsd	56(%rdx), %xmm3
	vmulsd	64(%rdx), %xmm3, %xmm3
	vmovsd	112(%rdx), %xmm5
	vmulsd	120(%rdx), %xmm5, %xmm5
	vsubsd	%xmm5, %xmm3, %xmm3
	vmulsd	%xmm2, %xmm3, %xmm3
	vaddsd	8(%rax), %xmm3, %xmm3
	vmovsd	%xmm3, 8(%rax)
	vmovsd	56(%rdx), %xmm3
	vmulsd	72(%rdx), %xmm3, %xmm3
	vmovsd	112(%rdx), %xmm5
	vmulsd	128(%rdx), %xmm5, %xmm5
	vsubsd	%xmm5, %xmm3, %xmm3
	vmulsd	%xmm2, %xmm3, %xmm3
	vaddsd	16(%rax), %xmm3, %xmm3
	vmovsd	%xmm3, 16(%rax)
	vmovsd	56(%rdx), %xmm3
	vmulsd	80(%rdx), %xmm3, %xmm3
	vmovsd	112(%rdx), %xmm5
	vmulsd	136(%rdx), %xmm5, %xmm5
	vsubsd	%xmm5, %xmm3, %xmm3
	vmulsd	%xmm2, %xmm3, %xmm3
	vaddsd	24(%rax), %xmm3, %xmm3
	vmovsd	%xmm3, 24(%rax)
	vsubsd	%xmm0, %xmm1, %xmm1
	vmulsd	%xmm2, %xmm1, %xmm1
	vaddsd	32(%rax), %xmm1, %xmm1
	vmovsd	%xmm1, 32(%rax)
.L16:
	movl	$0, %eax
	.p2align 5
.L51:
	vmovsd	168(%rsp,%rax), %xmm0
	vmovsd	%xmm0, 296(%rsp,%rax)
	addq	$8, %rax
	cmpq	$56, %rax
	jne	.L51
	addq	$1, %rbp
	addq	$40, %r14
	addq	$56, %rdx
	cmpq	%r15, %rbp
	je	.L1
.L3:
	movq	%rdx, %rcx
	movl	$0, %esi
	vmovsd	.LC7(%rip), %xmm11
	vmovsd	%xmm4, -96(%rsp)
	vmovq	%xmm6, %rax
	vmovq	%xmm7, %rdi
.L7:
	vmovsd	56(%rcx), %xmm4
	vmovsd	112(%rcx), %xmm15
	vmovsd	168(%rcx), %xmm3
	vaddsd	%xmm4, %xmm4, %xmm1
	vmovsd	(%rcx), %xmm6
	vsubsd	%xmm1, %xmm6, %xmm1
	vaddsd	%xmm15, %xmm1, %xmm1
	vmulsd	.LC1(%rip), %xmm15, %xmm2
	vmulsd	.LC2(%rip), %xmm4, %xmm0
	vsubsd	%xmm0, %xmm6, %xmm0
	vaddsd	%xmm2, %xmm0, %xmm0
	vmulsd	%xmm1, %xmm1, %xmm1
	vmulsd	.LC3(%rip), %xmm1, %xmm1
	vmulsd	%xmm0, %xmm0, %xmm0
	vmulsd	.LC4(%rip), %xmm0, %xmm0
	vaddsd	%xmm0, %xmm1, %xmm1
	vaddsd	%xmm15, %xmm15, %xmm0
	vsubsd	%xmm0, %xmm4, %xmm0
	vaddsd	%xmm3, %xmm0, %xmm0
	vsubsd	%xmm3, %xmm4, %xmm5
	vmulsd	%xmm0, %xmm0, %xmm0
	vmulsd	.LC3(%rip), %xmm0, %xmm0
	vmulsd	%xmm5, %xmm5, %xmm5
	vmulsd	.LC4(%rip), %xmm5, %xmm5
	vaddsd	%xmm5, %xmm0, %xmm0
	vaddsd	%xmm3, %xmm3, %xmm5
	vsubsd	%xmm5, %xmm15, %xmm5
	vaddsd	224(%rcx), %xmm5, %xmm5
	vmulsd	.LC2(%rip), %xmm3, %xmm6
	vsubsd	%xmm6, %xmm2, %xmm2
	vaddsd	224(%rcx), %xmm2, %xmm2
	vmulsd	%xmm5, %xmm5, %xmm5
	vmulsd	.LC3(%rip), %xmm5, %xmm5
	vmulsd	%xmm2, %xmm2, %xmm2
	vmulsd	.LC4(%rip), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm5, %xmm5
	vsubsd	%xmm5, %xmm1, %xmm2
	vmovapd	%xmm2, %xmm6
	vxorpd	.LC5(%rip), %xmm2, %xmm7
	vcmpltsd	%xmm12, %xmm2, %xmm2
	vblendvpd	%xmm2, %xmm7, %xmm6, %xmm2
	vaddsd	.LC6(%rip), %xmm1, %xmm1
	vdivsd	%xmm1, %xmm2, %xmm1
	vaddsd	%xmm11, %xmm1, %xmm1
	vaddsd	.LC6(%rip), %xmm0, %xmm0
	vdivsd	%xmm0, %xmm2, %xmm0
	vaddsd	.LC6(%rip), %xmm5, %xmm5
	vdivsd	%xmm5, %xmm2, %xmm2
	vaddsd	%xmm11, %xmm2, %xmm2
	vmulsd	.LC8(%rip), %xmm1, %xmm8
	vaddsd	%xmm11, %xmm0, %xmm0
	vmulsd	.LC9(%rip), %xmm0, %xmm0
	vmulsd	.LC10(%rip), %xmm2, %xmm14
	vaddsd	%xmm0, %xmm8, %xmm10
	vaddsd	%xmm14, %xmm10, %xmm10
	vdivsd	%xmm10, %xmm11, %xmm10
	vmulsd	.LC11(%rip), %xmm15, %xmm7
	vmulsd	.LC12(%rip), %xmm15, %xmm6
	vmovsd	%xmm6, -104(%rsp)
	vmovsd	.LC13(%rip), %xmm13
	vmulsd	%xmm13, %xmm15, %xmm6
	vmulsd	(%rcx), %xmm13, %xmm5
	vmulsd	.LC14(%rip), %xmm4, %xmm9
	vaddsd	%xmm9, %xmm5, %xmm5
	vmovsd	%xmm7, -112(%rsp)
	vaddsd	%xmm7, %xmm5, %xmm5
	vmulsd	%xmm10, %xmm8, %xmm8
	vmulsd	%xmm8, %xmm5, %xmm5
	vmovsd	.LC15(%rip), %xmm8
	vmulsd	%xmm8, %xmm4, %xmm9
	vaddsd	-104(%rsp), %xmm9, %xmm7
	vmulsd	%xmm13, %xmm3, %xmm9
	vaddsd	%xmm9, %xmm7, %xmm9
	vmulsd	%xmm10, %xmm0, %xmm7
	vmulsd	%xmm7, %xmm9, %xmm9
	vaddsd	%xmm9, %xmm5, %xmm9
	vmulsd	.LC12(%rip), %xmm3, %xmm5
	vaddsd	%xmm6, %xmm5, %xmm5
	vmulsd	224(%rcx), %xmm8, %xmm7
	vaddsd	%xmm7, %xmm5, %xmm5
	vmulsd	%xmm10, %xmm14, %xmm14
	vmulsd	%xmm14, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm9, %xmm5
	vmulsd	%xmm12, %xmm15, %xmm9
	vaddsd	%xmm9, %xmm5, %xmm7
	vmulsd	.LC10(%rip), %xmm1, %xmm1
	vmulsd	.LC8(%rip), %xmm2, %xmm2
	vaddsd	%xmm1, %xmm0, %xmm10
	vaddsd	%xmm2, %xmm10, %xmm10
	vdivsd	%xmm10, %xmm11, %xmm10
	vmulsd	(%rcx), %xmm8, %xmm14
	vmulsd	.LC12(%rip), %xmm4, %xmm5
	vaddsd	%xmm5, %xmm14, %xmm14
	vaddsd	%xmm6, %xmm14, %xmm14
	vmulsd	%xmm10, %xmm1, %xmm1
	vmulsd	%xmm1, %xmm14, %xmm1
	vmulsd	%xmm13, %xmm4, %xmm4
	vaddsd	-104(%rsp), %xmm4, %xmm4
	vmulsd	%xmm8, %xmm3, %xmm8
	vaddsd	%xmm8, %xmm4, %xmm8
	vmulsd	%xmm10, %xmm0, %xmm0
	vmulsd	%xmm0, %xmm8, %xmm0
	vaddsd	%xmm0, %xmm1, %xmm0
	vmulsd	.LC14(%rip), %xmm3, %xmm3
	vaddsd	-112(%rsp), %xmm3, %xmm3
	vmulsd	224(%rcx), %xmm13, %xmm1
	vaddsd	%xmm1, %xmm3, %xmm3
	vmulsd	%xmm10, %xmm2, %xmm2
	vmulsd	%xmm2, %xmm3, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	vaddsd	%xmm0, %xmm9, %xmm9
	vsubsd	%xmm15, %xmm7, %xmm0
	vsubsd	%xmm9, %xmm15, %xmm1
	vmulsd	%xmm1, %xmm0, %xmm0
	vcmplesd	%xmm12, %xmm0, %xmm1
	vblendvpd	%xmm1, %xmm15, %xmm7, %xmm15
	vblendvpd	%xmm1, %xmm15, %xmm9, %xmm9
	vmovsd	%xmm15, 168(%rsp,%rsi)
	vmovsd	%xmm9, 232(%rsp,%rsi)
	addq	$8, %rcx
	addq	$8, %rsi
	cmpq	$56, %rsi
	jne	.L7
	vmovsd	-96(%rsp), %xmm4
	vmovq	%rax, %xmm6
	vmovq	%rdi, %xmm7
	vcomisd	168(%rsp), %xmm6
	jbe	.L8
	movq	%rax, 168(%rsp)
.L8:
	vcomisd	200(%rsp), %xmm7
	jbe	.L10
	vmovsd	%xmm7, 200(%rsp)
.L10:
	vcomisd	232(%rsp), %xmm6
	jbe	.L12
	vmovsd	%xmm6, 232(%rsp)
.L12:
	vcomisd	264(%rsp), %xmm7
	jbe	.L14
	vmovsd	%xmm7, 264(%rsp)
.L14:
	testq	%rbp, %rbp
	js	.L16
	movq	%r14, %rax
	movl	$0, %esi
	testq	%rbx, %rbx
	je	.L17
	movl	$1, %esi
	cmpq	$0, (%r11,%rbp,8)
	jne	.L17
	cmpq	$0, 8(%r11,%rbp,8)
	setne	%sil
	movzbl	%sil, %esi
.L17:
	vmovsd	296(%rsp), %xmm0
	vcomisd	%xmm0, %xmm4
	jbe	.L18
	vcomisd	%xmm12, %xmm0
	ja	.L20
.L18:
	vmovsd	232(%rsp), %xmm2
	vcomisd	%xmm2, %xmm4
	jbe	.L21
	vcomisd	%xmm12, %xmm2
	ja	.L20
.L21:
	vmovsd	328(%rsp), %xmm5
	vcomisd	%xmm5, %xmm4
	jbe	.L23
	vcomisd	%xmm12, %xmm5
	ja	.L20
.L23:
	vmovsd	264(%rsp), %xmm15
	vcomisd	%xmm15, %xmm4
	jbe	.L25
	vcomisd	%xmm12, %xmm15
	ja	.L20
.L25:
	vmovsd	304(%rsp), %xmm9
	vmovsd	240(%rsp), %xmm10
	vmulsd	336(%rsp), %xmm5, %xmm1
	vdivsd	%xmm0, %xmm1, %xmm1
	vsqrtsd	%xmm1, %xmm1, %xmm1
	vmulsd	272(%rsp), %xmm15, %xmm3
	vdivsd	%xmm2, %xmm3, %xmm3
	vsqrtsd	%xmm3, %xmm3, %xmm3
	vsubsd	%xmm1, %xmm9, %xmm11
	vsubsd	%xmm3, %xmm10, %xmm8
	vminsd	%xmm8, %xmm11, %xmm11
	vmovsd	%xmm11, -112(%rsp)
	vmovsd	%xmm11, -96(%rsp)
	vaddsd	%xmm1, %xmm9, %xmm1
	vaddsd	%xmm3, %xmm10, %xmm3
	vmaxsd	%xmm3, %xmm1, %xmm3
	vmovsd	%xmm3, -104(%rsp)
	vmovsd	312(%rsp), %xmm13
	vmovsd	320(%rsp), %xmm11
	vmovsd	%xmm0, -72(%rsp)
	vmulsd	%xmm9, %xmm0, %xmm3
	vmovq	%xmm3, %rcx
	vmovsd	%xmm3, -64(%rsp)
	vmulsd	%xmm13, %xmm0, %xmm3
	vmovq	%xmm3, %r9
	vmovsd	%xmm3, -56(%rsp)
	vmulsd	%xmm11, %xmm0, %xmm3
	vmovq	%xmm3, %r10
	vmovsd	%xmm3, -48(%rsp)
	vmulsd	%xmm9, %xmm9, %xmm1
	vmulsd	%xmm13, %xmm13, %xmm3
	vaddsd	%xmm3, %xmm1, %xmm3
	vmulsd	%xmm11, %xmm11, %xmm1
	vaddsd	%xmm1, %xmm3, %xmm3
	vmulsd	.LC16(%rip), %xmm0, %xmm1
	vmulsd	%xmm1, %xmm3, %xmm3
	vaddsd	344(%rsp), %xmm3, %xmm3
	vmovsd	%xmm3, -40(%rsp)
	vmovsd	%xmm2, -24(%rsp)
	vmulsd	%xmm10, %xmm2, %xmm1
	vmovsd	%xmm1, -16(%rsp)
	vmulsd	248(%rsp), %xmm2, %xmm14
	vmovq	%xmm14, %r12
	vmovsd	%xmm14, -8(%rsp)
	vmulsd	256(%rsp), %xmm2, %xmm14
	vmovq	%xmm14, %r8
	vmovsd	%xmm14, (%rsp)
	vmulsd	%xmm10, %xmm10, %xmm8
	vmovsd	248(%rsp), %xmm14
	vmulsd	%xmm14, %xmm14, %xmm14
	vaddsd	%xmm14, %xmm8, %xmm14
	vmovsd	256(%rsp), %xmm8
	vmulsd	%xmm8, %xmm8, %xmm8
	vaddsd	%xmm8, %xmm14, %xmm8
	vmulsd	.LC16(%rip), %xmm2, %xmm14
	vmulsd	%xmm14, %xmm8, %xmm8
	vaddsd	280(%rsp), %xmm8, %xmm8
	vmovsd	%xmm8, 8(%rsp)
	movq	%rcx, 24(%rsp)
	vmovq	%rcx, %xmm14
	vmulsd	%xmm14, %xmm9, %xmm14
	vaddsd	%xmm5, %xmm14, %xmm14
	vmovsd	%xmm14, 32(%rsp)
	vmovq	%rcx, %xmm14
	vmulsd	%xmm14, %xmm13, %xmm13
	vmovsd	%xmm13, 40(%rsp)
	vmulsd	%xmm14, %xmm11, %xmm11
	vmovsd	%xmm11, 48(%rsp)
	vaddsd	%xmm3, %xmm5, %xmm11
	vmulsd	%xmm9, %xmm11, %xmm11
	vmovsd	%xmm11, 56(%rsp)
	vmovsd	%xmm1, 72(%rsp)
	vmulsd	%xmm1, %xmm10, %xmm11
	vaddsd	%xmm15, %xmm11, %xmm11
	vmovsd	%xmm11, 80(%rsp)
	vmulsd	248(%rsp), %xmm1, %xmm11
	vmovsd	%xmm11, 88(%rsp)
	vmulsd	256(%rsp), %xmm1, %xmm11
	vmovsd	%xmm11, 96(%rsp)
	vaddsd	%xmm8, %xmm15, %xmm11
	vmulsd	%xmm10, %xmm11, %xmm11
	vmovsd	%xmm11, 104(%rsp)
	testl	%esi, %esi
	jne	.L89
	vmovsd	-112(%rsp), %xmm13
	vcomisd	%xmm12, %xmm13
	jnb	.L90
	vmovsd	-104(%rsp), %xmm13
	vsubsd	%xmm10, %xmm13, %xmm13
	vmovsd	-112(%rsp), %xmm11
	vsubsd	%xmm9, %xmm11, %xmm11
	vmulsd	%xmm13, %xmm2, %xmm2
	vmulsd	%xmm11, %xmm0, %xmm0
	vmulsd	%xmm13, %xmm1, %xmm1
	vmulsd	%xmm11, %xmm14, %xmm14
	vsubsd	%xmm14, %xmm1, %xmm1
	vaddsd	%xmm5, %xmm1, %xmm1
	vsubsd	%xmm15, %xmm1, %xmm1
	vsubsd	%xmm0, %xmm2, %xmm14
	vdivsd	%xmm14, %xmm1, %xmm1
	vsubsd	%xmm9, %xmm1, %xmm14
	vmulsd	%xmm0, %xmm14, %xmm14
	vaddsd	%xmm5, %xmm14, %xmm14
	vmovsd	%xmm14, -80(%rsp)
	movl	$0x000000000, %ecx
	vmovq	%rcx, %xmm14
	vcomisd	%xmm14, %xmm1
	jb	.L85
	vmovsd	-112(%rsp), %xmm2
	vsubsd	%xmm1, %xmm2, %xmm8
	vdivsd	%xmm8, %xmm0, %xmm2
	vmulsd	%xmm2, %xmm1, %xmm0
	vmovq	%xmm0, %rdi
	vmovq	%r9, %xmm0
	vmulsd	%xmm11, %xmm0, %xmm0
	vdivsd	%xmm8, %xmm0, %xmm0
	vmovq	%xmm0, %r12
	vmovq	%r10, %xmm0
	vmulsd	%xmm11, %xmm0, %xmm0
	vdivsd	%xmm8, %xmm0, %xmm0
	vmovq	%xmm0, %r8
	vmulsd	-80(%rsp), %xmm1, %xmm0
	vmulsd	%xmm5, %xmm9, %xmm9
	vsubsd	%xmm9, %xmm0, %xmm0
	vdivsd	%xmm8, %xmm0, %xmm0
	vmulsd	%xmm11, %xmm3, %xmm1
	vdivsd	%xmm8, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	leaq	24(%rsp), %rcx
	leaq	-72(%rsp), %rsi
.L44:
	vmovsd	%xmm2, 120(%rsp)
	movq	%rdi, 128(%rsp)
	movq	%r12, 136(%rsp)
	movq	%r8, 144(%rsp)
	vmovsd	%xmm0, 152(%rsp)
	movl	$0, %edi
	vmovsd	-96(%rsp), %xmm1
.L47:
	vmovsd	120(%rsp,%rdi), %xmm0
	vsubsd	(%rsi,%rdi), %xmm0, %xmm0
	vmulsd	%xmm1, %xmm0, %xmm0
	vaddsd	(%rcx,%rdi), %xmm0, %xmm0
	vmovsd	%xmm0, (%rax,%rdi)
	addq	$8, %rdi
	cmpq	$40, %rdi
	jne	.L47
	jmp	.L48
.L89:
	movl	$0, %ecx
	vxorpd	%xmm0, %xmm0, %xmm0
	vmovsd	-112(%rsp), %xmm3
	vcomisd	%xmm0, %xmm3
	jbe	.L82
.L34:
	vmovsd	24(%rsp,%rcx), %xmm0
	vmovsd	%xmm0, (%rax,%rcx)
	addq	$8, %rcx
	cmpq	$40, %rcx
	jne	.L34
	jmp	.L48
.L82:
	vxorpd	%xmm0, %xmm0, %xmm0
	vcomisd	-104(%rsp), %xmm0
	ja	.L91
	vmovsd	-96(%rsp), %xmm5
	vmovsd	-104(%rsp), %xmm8
	vmulsd	%xmm8, %xmm5, %xmm3
	movl	$0, %ecx
	leaq	24(%rsp), %r8
	leaq	72(%rsp), %rdi
	leaq	-72(%rsp), %rsi
	vsubsd	%xmm5, %xmm8, %xmm2
.L38:
	vmulsd	(%rcx,%r8), %xmm8, %xmm0
	vmulsd	(%rcx,%rdi), %xmm5, %xmm1
	vsubsd	%xmm1, %xmm0, %xmm0
	vmovsd	-24(%rsp,%rcx), %xmm1
	vsubsd	(%rcx,%rsi), %xmm1, %xmm1
	vmulsd	%xmm3, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vdivsd	%xmm2, %xmm0, %xmm0
	vmovsd	%xmm0, (%rax,%rcx)
	addq	$8, %rcx
	cmpq	$40, %rcx
	jne	.L38
	jmp	.L48
.L91:
	movl	$0, %ecx
.L37:
	vmovsd	72(%rsp,%rcx), %xmm0
	vmovsd	%xmm0, (%rax,%rcx)
	addq	$8, %rcx
	cmpq	$40, %rcx
	jne	.L37
	jmp	.L48
.L90:
	movl	$0, %ecx
.L41:
	vmovsd	24(%rsp,%rcx), %xmm0
	vmovsd	%xmm0, (%rax,%rcx)
	addq	$8, %rcx
	cmpq	$40, %rcx
	jne	.L41
	jmp	.L48
.L85:
	vxorpd	%xmm0, %xmm0, %xmm0
	vmovsd	-104(%rsp), %xmm5
	vcomisd	%xmm0, %xmm5
	jb	.L86
	vsubsd	%xmm1, %xmm5, %xmm0
	vdivsd	%xmm0, %xmm2, %xmm2
	vmulsd	%xmm2, %xmm1, %xmm3
	vmovq	%xmm3, %rdi
	vmovq	%r12, %xmm3
	vmulsd	%xmm13, %xmm3, %xmm3
	vdivsd	%xmm0, %xmm3, %xmm3
	vmovq	%xmm3, %r12
	vmovq	%r8, %xmm3
	vmulsd	%xmm13, %xmm3, %xmm3
	vdivsd	%xmm0, %xmm3, %xmm3
	vmovq	%xmm3, %r8
	vmulsd	-80(%rsp), %xmm1, %xmm1
	vmulsd	%xmm15, %xmm10, %xmm10
	vsubsd	%xmm10, %xmm1, %xmm1
	vdivsd	%xmm0, %xmm1, %xmm1
	vmulsd	%xmm13, %xmm8, %xmm8
	vdivsd	%xmm0, %xmm8, %xmm0
	vaddsd	%xmm0, %xmm1, %xmm0
	vmovsd	%xmm5, -96(%rsp)
	leaq	72(%rsp), %rcx
	leaq	-24(%rsp), %rsi
	jmp	.L44
.L86:
	movl	$0, %ecx
.L45:
	vmovsd	72(%rsp,%rcx), %xmm0
	vmovsd	%xmm0, (%rax,%rcx)
	addq	$8, %rcx
	cmpq	$40, %rcx
	jne	.L45
	jmp	.L48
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
.LC1:
	.long	0
	.long	1074266112
	.align 8
.LC2:
	.long	0
	.long	1074790400
	.align 8
.LC3:
	.long	1431655765
	.long	1072780629
	.align 8
.LC4:
	.long	0
	.long	1070596096
	.section	.rodata.cst16,"aM",@progbits,16
	.align 16
.LC5:
	.long	0
	.long	-2147483648
	.long	0
	.long	0
	.section	.rodata.cst8
	.align 8
.LC6:
	.long	-1825755534
	.long	947209348
	.align 8
.LC7:
	.long	0
	.long	1072693248
	.align 8
.LC8:
	.long	-1717986918
	.long	1069128089
	.align 8
.LC9:
	.long	858993459
	.long	1071854387
	.align 8
.LC10:
	.long	858993459
	.long	1070805811
	.align 8
.LC11:
	.long	1431655765
	.long	1073567061
	.align 8
.LC12:
	.long	-1431655765
	.long	1072343722
	.align 8
.LC13:
	.long	1431655765
	.long	1070945621
	.align 8
.LC14:
	.long	-1431655765
	.long	-1074615638
	.align 8
.LC15:
	.long	1431655765
	.long	-1077586603
	.align 8
.LC16:
	.long	0
	.long	1071644672
	.ident	"GCC: (GNU) 14.3.1 20250617 (Red Hat 14.3.1-2)"
	.section	.note.GNU-stack,"",@progbits

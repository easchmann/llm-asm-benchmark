	.text
	.p2align 4
	.globl heat3d
	.type heat3d, @function
heat3d:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	leaq	(%rdi,%rdi), %rdi
	leaq	0(,%rsi,8), %r15
	vmovupd	.L125(%rip), %ymm15
.Lphase:
	movq	%r15, %r10
	imulq	%rsi, %r10
	leaq	(%r15,%r10), %r11
	leaq	(%rdx,%r11), %rax
	leaq	(%rcx,%r11), %r13
	leaq	(%rdx,%r15), %rbx
	leaq	(%rdx,%r10), %r12
	leaq	(%rax,%r10), %rbp
	leaq	(%rax,%r15), %r14
	leaq	-2(%rsi), %r8
.Li:
	leaq	-2(%rsi), %r9
.Lj:
	movq	$1, %r10
	leaq	-2(%rsi), %r11
	andq	$-4, %r11
	incq	%r11
.Lvloop:
	cmpq	%r11, %r10
	jae	.Lvdone
	vmovupd	(%rax,%r10,8), %ymm0
	vaddpd	%ymm0, %ymm0, %ymm1
	vmovupd	(%rbp,%r10,8), %ymm2
	vsubpd	%ymm1, %ymm2, %ymm2
	vmovupd	(%rbx,%r10,8), %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	vmulpd	%ymm15, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vmovupd	(%r14,%r10,8), %ymm2
	vsubpd	%ymm1, %ymm2, %ymm2
	vmovupd	(%r12,%r10,8), %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	vmulpd	%ymm15, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vmovupd	8(%rax,%r10,8), %ymm2
	vsubpd	%ymm1, %ymm2, %ymm2
	vmovupd	-8(%rax,%r10,8), %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	vmulpd	%ymm15, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vmovupd	%ymm0, (%r13,%r10,8)
	addq	$4, %r10
	jmp	.Lvloop
.Lvdone:
	leaq	-2(%rsi), %r11
	andq	$3, %r11
	testq	%r11, %r11
	jz	.Ladvance
.Lsloop:
	vmovsd	(%rax,%r10,8), %xmm0
	vaddsd	%xmm0, %xmm0, %xmm1
	vmovsd	(%rbp,%r10,8), %xmm2
	vsubsd	%xmm1, %xmm2, %xmm2
	vmovsd	(%rbx,%r10,8), %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vmulsd	%xmm15, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	vmovsd	(%r14,%r10,8), %xmm2
	vsubsd	%xmm1, %xmm2, %xmm2
	vmovsd	(%r12,%r10,8), %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vmulsd	%xmm15, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	vmovsd	8(%rax,%r10,8), %xmm2
	vsubsd	%xmm1, %xmm2, %xmm2
	vmovsd	-8(%rax,%r10,8), %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vmulsd	%xmm15, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	vmovsd	%xmm0, (%r13,%r10,8)
	incq	%r10
	decq	%r11
	jnz	.Lsloop
.Ladvance:
	addq	%r15, %rax
	addq	%r15, %rbx
	addq	%r15, %rbp
	addq	%r15, %r12
	addq	%r15, %r14
	addq	%r15, %r13
	decq	%r9
	jnz	.Lj
	leaq	(%rax,%r15,2), %rax
	leaq	(%rbx,%r15,2), %rbx
	leaq	(%rbp,%r15,2), %rbp
	leaq	(%r12,%r15,2), %r12
	leaq	(%r14,%r15,2), %r14
	leaq	(%r13,%r15,2), %r13
	decq	%r8
	jnz	.Li
	xchg	%rdx, %rcx
	decq	%rdi
	jnz	.Lphase
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size heat3d, .-heat3d

	.section .rodata
	.align 32
.L125:
	.double 0.125, 0.125, 0.125, 0.125

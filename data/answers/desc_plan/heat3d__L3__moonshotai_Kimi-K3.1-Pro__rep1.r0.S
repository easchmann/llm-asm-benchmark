	.text
	.globl	heat3d
	.type	heat3d, @function

	.macro	HEAT_PASS
	leaq	(%r12,%r15), %rax
	leaq	8(%rax,%r14), %rax
	leaq	(%r13,%r15), %rdx
	leaq	8(%rdx,%r14), %rdx
	movq	%rbp, %r8

.Lpass_planes\@:
	movq	%rbp, %r9

.Lpass_rows\@:
	movq	%rax, %rcx
	movq	%rdx, %r10
	movq	%rbp, %r11

.Lpass_vector\@:
	cmpq	$4, %r11
	jb	.Lpass_tail\@

	vmovupd	(%rcx), %ymm0

	vmovupd	(%rcx,%rdi), %ymm1
	vmovupd	(%rcx,%r15), %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	vsubpd	%ymm0, %ymm1, %ymm1
	vsubpd	%ymm0, %ymm1, %ymm1

	vmovupd	(%rcx,%rsi), %ymm2
	vmovupd	(%rcx,%r14), %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2
	vsubpd	%ymm0, %ymm2, %ymm2
	vsubpd	%ymm0, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1

	vmovupd	-8(%rcx), %ymm2
	vmovupd	8(%rcx), %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2
	vsubpd	%ymm0, %ymm2, %ymm2
	vsubpd	%ymm0, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1

	vmulpd	%ymm3, %ymm1, %ymm1
	vaddpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%r10)

	addq	$32, %rcx
	addq	$32, %r10
	subq	$4, %r11
	jmp	.Lpass_vector\@

.Lpass_tail\@:
	testq	%r11, %r11
	je	.Lpass_row_done\@

.Lpass_scalar\@:
	vmovsd	(%rcx), %xmm0

	vmovsd	(%rcx,%rdi), %xmm1
	vmovsd	(%rcx,%r15), %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	vsubsd	%xmm0, %xmm1, %xmm1
	vsubsd	%xmm0, %xmm1, %xmm1

	vmovsd	(%rcx,%rsi), %xmm2
	vmovsd	(%rcx,%r14), %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2
	vsubsd	%xmm0, %xmm2, %xmm2
	vsubsd	%xmm0, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1

	vmovsd	-8(%rcx), %xmm2
	vmovsd	8(%rcx), %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2
	vsubsd	%xmm0, %xmm2, %xmm2
	vsubsd	%xmm0, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1

	vmulsd	%xmm3, %xmm1, %xmm1
	vaddsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%r10)

	addq	$8, %rcx
	addq	$8, %r10
	decq	%r11
	jnz	.Lpass_scalar\@

.Lpass_row_done\@:
	addq	%r14, %rax
	addq	%r14, %rdx
	decq	%r9
	jnz	.Lpass_rows\@

	leaq	(%rax,%r14,2), %rax
	leaq	(%rdx,%r14,2), %rdx
	decq	%r8
	jnz	.Lpass_planes\@
	.endm

heat3d:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %rbx
	leaq	-2(%rsi), %rbp
	movq	%rdx, %r12
	movq	%rcx, %r13

	leaq	0(,%rsi,8), %r14
	movq	%r14, %r15
	imulq	%rsi, %r15
	movq	%r14, %rsi
	negq	%rsi
	movq	%r15, %rdi
	negq	%rdi

	vbroadcastsd	.LC0(%rip), %ymm3

.Ltime_loop:
	HEAT_PASS
	xchgq	%r12, %r13
	HEAT_PASS
	xchgq	%r12, %r13

	decq	%rbx
	jnz	.Ltime_loop

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	heat3d, .-heat3d

	.section	.rodata
	.p2align	3
.LC0:
	.double	0.125

	.section	.note.GNU-stack,"",@progbits

	.text
	.globl	heat3d
	.p2align	4, 0x90
	.type	heat3d, @function
heat3d:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	testq	%rdi, %rdi
	jle	.Lreturn

	movq	%rdi, %r13
	movq	%rsi, %rbx
	movq	%rdx, %r14
	movq	%rcx, %r12

	movq	%rbx, %rax
	shlq	$3, %rax
	movq	%rax, %r11
	imulq	%rbx, %rax
	movq	%rax, %rbp

	movq	%rbx, %rdx
	subq	$2, %rdx

	vbroadcastsd	.LC_eighth(%rip), %ymm15

.Ltsteps_loop:
	movq	$1, %r8
.Li_loop:
	movq	%rbx, %rax
	imulq	%r8, %rax
	addq	$1, %rax
	imulq	%rbx, %rax
	addq	$1, %rax

	leaq	(%r14,%rax,8), %rsi
	leaq	(%r12,%rax,8), %rdi

	movq	$1, %r9
.Lj_loop:
	movq	%rdx, %r10

.Lk_vec:
	cmpq	$4, %r10
	jl	.Lk_tail2

	vmovupd	(%rsi), %ymm0
	vmovupd	8(%rsi), %ymm1
	vmovupd	-8(%rsi), %ymm2
	vmovupd	(%rsi,%r11), %ymm3
	movq	%r11, %rax
	negq	%rax
	vmovupd	(%rsi,%rax), %ymm4
	vmovupd	(%rsi,%rbp), %ymm5
	movq	%rbp, %rax
	negq	%rax
	vmovupd	(%rsi,%rax), %ymm6

	vsubpd	%ymm0, %ymm5, %ymm8
	vsubpd	%ymm0, %ymm8, %ymm8
	vaddpd	%ymm6, %ymm8, %ymm8

	vsubpd	%ymm0, %ymm3, %ymm9
	vsubpd	%ymm0, %ymm9, %ymm9
	vaddpd	%ymm4, %ymm9, %ymm9

	vsubpd	%ymm0, %ymm1, %ymm10
	vsubpd	%ymm0, %ymm10, %ymm10
	vaddpd	%ymm2, %ymm10, %ymm10

	vaddpd	%ymm9, %ymm8, %ymm11
	vaddpd	%ymm10, %ymm11, %ymm11
	vmulpd	%ymm15, %ymm11, %ymm11
	vaddpd	%ymm0, %ymm11, %ymm12
	vmovupd	%ymm12, (%rdi)

	addq	$32, %rsi
	addq	$32, %rdi
	subq	$4, %r10
	jmp	.Lk_vec

.Lk_tail2:
	cmpq	$2, %r10
	jl	.Lk_tail1

	vmovupd	(%rsi), %xmm0
	vmovupd	8(%rsi), %xmm1
	vmovupd	-8(%rsi), %xmm2
	vmovupd	(%rsi,%r11), %xmm3
	movq	%r11, %rax
	negq	%rax
	vmovupd	(%rsi,%rax), %xmm4
	vmovupd	(%rsi,%rbp), %xmm5
	movq	%rbp, %rax
	negq	%rax
	vmovupd	(%rsi,%rax), %xmm6

	vsubpd	%xmm0, %xmm5, %xmm8
	vsubpd	%xmm0, %xmm8, %xmm8
	vaddpd	%xmm6, %xmm8, %xmm8

	vsubpd	%xmm0, %xmm3, %xmm9
	vsubpd	%xmm0, %xmm9, %xmm9
	vaddpd	%xmm4, %xmm9, %xmm9

	vsubpd	%xmm0, %xmm1, %xmm10
	vsubpd	%xmm0, %xmm10, %xmm10
	vaddpd	%xmm2, %xmm10, %xmm10

	vaddpd	%xmm9, %xmm8, %xmm11
	vaddpd	%xmm10, %xmm11, %xmm11
	vmulpd	%xmm15, %xmm11, %xmm11
	vaddpd	%xmm0, %xmm11, %xmm12
	vmovupd	%xmm12, (%rdi)

	addq	$16, %rsi
	addq	$16, %rdi
	subq	$2, %r10

.Lk_tail1:
	cmpq	$1, %r10
	jl	.Lk_done

	vmovsd	(%rsi), %xmm0
	vmovsd	8(%rsi), %xmm1
	vmovsd	-8(%rsi), %xmm2
	vmovsd	(%rsi,%r11), %xmm3
	movq	%r11, %rax
	negq	%rax
	vmovsd	(%rsi,%rax), %xmm4
	vmovsd	(%rsi,%rbp), %xmm5
	movq	%rbp, %rax
	negq	%rax
	vmovsd	(%rsi,%rax), %xmm6

	vsubsd	%xmm0, %xmm5, %xmm8
	vsubsd	%xmm0, %xmm8, %xmm8
	vaddsd	%xmm6, %xmm8, %xmm8

	vsubsd	%xmm0, %xmm3, %xmm9
	vsubsd	%xmm0, %xmm9, %xmm9
	vaddsd	%xmm4, %xmm9, %xmm9

	vsubsd	%xmm0, %xmm1, %xmm10
	vsubsd	%xmm0, %xmm10, %xmm10
	vaddsd	%xmm2, %xmm10, %xmm10

	vaddsd	%xmm10, %xmm8, %xmm11
	vaddsd	%xmm9, %xmm11, %xmm11
	vmulsd	%xmm15, %xmm11, %xmm11
	vaddsd	%xmm0, %xmm11, %xmm12
	vmovsd	%xmm12, (%rdi)

.Lk_done:
	addq	%r11, %rsi
	addq	%r11, %rdi

	inc	%r9
	cmp	%rdx, %r9
	jle	.Lj_loop

	inc	%r8
	cmp	%rdx, %r8
	jle	.Li_loop

	movq	%r14, %rax
	movq	%r12, %r14
	movq	%rax, %r12

	dec	%r13
	jg	.Ltsteps_loop

.Lreturn:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.section	.rodata
	.p2align	3
.LC_eighth:
	.double	0.125

	.section	.note.GNU-stack,"",@progbits

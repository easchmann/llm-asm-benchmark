	.section .rodata
	.p2align 3
.LC_eighth:
	.double 0.125
.LC_six:
	.double 6.0

	.macro STENCIL_PASS
	leaq	-1(%r14), %rdi
	movq	$1, %rax
.Lpass_i_test\@:
	cmpq	%rdi, %rax
	jge	.Lpass_done\@
	movq	$1, %rcx
.Lpass_j_test\@:
	cmpq	%rdi, %rcx
	jge	.Lpass_next_i\@

	# Form the byte offset of (i,j,1), then the source and
	# destination pointers for the beginning of this row.
	movq	%rax, %rdx
	imulq	%rbx, %rdx
	movq	%rcx, %r10
	imulq	%rbp, %r10
	addq	%r10, %rdx
	leaq	8(%r8,%rdx), %r10
	leaq	8(%r9,%rdx), %r11
	leaq	-2(%r14), %rsi

.Lpass_vector\@:
	cmpq	$4, %rsi
	jl	.Lpass_tail\@

	# ymm0 = four center values, ymm1 = sum of six neighbors.
	vmovupd	(%r10), %ymm0
	vmovupd	-8(%r10), %ymm1
	vmovupd	8(%r10), %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1

	movq	%r10, %rdx
	subq	%rbp, %rdx
	vmovupd	(%rdx), %ymm2
	leaq	(%r10,%rbp), %rdx
	vmovupd	(%rdx), %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1

	movq	%r10, %rdx
	subq	%rbx, %rdx
	vmovupd	(%rdx), %ymm2
	leaq	(%r10,%rbx), %rdx
	vmovupd	(%rdx), %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1

	# center + 0.125 * (neighbor_sum - 6*center)
	vmulpd	%ymm15, %ymm0, %ymm2
	vsubpd	%ymm2, %ymm1, %ymm1
	vmulpd	%ymm14, %ymm1, %ymm1
	vaddpd	%ymm0, %ymm1, %ymm0
	vmovupd	%ymm0, (%r11)

	addq	$32, %r10
	addq	$32, %r11
	subq	$4, %rsi
	jmp	.Lpass_vector\@

.Lpass_tail\@:
	testq	%rsi, %rsi
	jle	.Lpass_next_j\@

.Lpass_scalar\@:
	vmovsd	(%r10), %xmm0
	vmovsd	-8(%r10), %xmm1
	vmovsd	8(%r10), %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1

	movq	%r10, %rdx
	subq	%rbp, %rdx
	vmovsd	(%rdx), %xmm2
	leaq	(%r10,%rbp), %rdx
	vmovsd	(%rdx), %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1

	movq	%r10, %rdx
	subq	%rbx, %rdx
	vmovsd	(%rdx), %xmm2
	leaq	(%r10,%rbx), %rdx
	vmovsd	(%rdx), %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1

	vmulsd	%xmm15, %xmm0, %xmm2
	vsubsd	%xmm2, %xmm1, %xmm1
	vmulsd	%xmm14, %xmm1, %xmm1
	vaddsd	%xmm0, %xmm1, %xmm0
	vmovsd	%xmm0, (%r11)

	addq	$8, %r10
	addq	$8, %r11
	decq	%rsi
	jne	.Lpass_scalar\@

.Lpass_next_j\@:
	incq	%rcx
	jmp	.Lpass_j_test\@

.Lpass_next_i\@:
	incq	%rax
	jmp	.Lpass_i_test\@

.Lpass_done\@:
	.endm

	.text
	.p2align 4
	.globl heat3d
	.type heat3d, @function
heat3d:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdx, %r12		# original A
	movq	%rcx, %r13		# original B
	movq	%rsi, %r14		# n
	movq	%rdi, %r15		# remaining time steps

	cmpq	$3, %r14
	jl	.Lheat3d_done
	testq	%r15, %r15
	jle	.Lheat3d_done

	leaq	(,%r14,8), %rbp		# row stride: 8*n
	movq	%rbp, %rbx
	imulq	%r14, %rbx		# plane stride: 8*n*n

	vbroadcastsd	.LC_eighth(%rip), %ymm14
	vbroadcastsd	.LC_six(%rip), %ymm15

.Ltime_loop:
	# First pass: A -> B.
	movq	%r12, %r8
	movq	%r13, %r9
	STENCIL_PASS

	# Second pass: B -> A.
	movq	%r13, %r8
	movq	%r12, %r9
	STENCIL_PASS

	decq	%r15
	jne	.Ltime_loop

.Lheat3d_done:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size heat3d, .-heat3d

	.section .note.GNU-stack,"",@progbits

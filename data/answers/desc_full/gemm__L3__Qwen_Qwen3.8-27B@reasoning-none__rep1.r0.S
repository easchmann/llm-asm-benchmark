	.text
	.globl gemm
	.type gemm, @function

gemm:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		# ni
	movq	%rsi, %r13		# nj
	movq	%rdx, %r14		# nk
	movq	%rcx, %rbp		# C
	movq	%r8,  %rbx		# A
	movq	%r9,  %r15		# B

	# Precompute B stride: nj * 8
	movq	%r13, %r11
	salq	$3, %r11		# r11 = nj * 8

	movq	$0, %rax		# i = 0
.Louter:
	cmpq	%r12, %rax
	jge	.Ldone

	movq	$0, %rcx		# j = 0
.Lmid:
	cmpq	%r13, %rcx
	jge	.Lnext_i

	# &A[i][0]
	movq	%rax, %rdx
	imulq	%r14, %rdx, %rdx
	salq	$3, %rdx
	addq	%rbx, %rdx		# rdx = &A[i][0]

	# &B[0][j]
	movq	%rcx, %rsi
	salq	$3, %rsi
	addq	%r15, %rsi		# rsi = &B[0][j]

	# &C[i][j]
	movq	%rax, %r8
	imulq	%r13, %r8, %r8
	addq	%rcx, %r8
	salq	$3, %r8
	addq	%rbp, %r8		# r8 = &C[i][j]

	pxor	%xmm2, %xmm2		# sum = 0

	movq	$0, %r9		# k = 0
.Linner:
	cmpq	%r14, %r9
	jge	.Linner_done

	movsd	(%rdx), %xmm3
	movsd	(%rsi), %xmm4
	mulsd	%xmm4, %xmm3
	addsd	%xmm3, %xmm2

	addq	$8, %rdx
	addq	%r11, %rsi		# advance B ptr by nj*8

	incq	%r9
	jmp	.Linner

.Linner_done:
	movsd	(%r8), %xmm4
	mulsd	%xmm1, %xmm4		# beta * C[i][j]
	mulsd	%xmm0, %xmm2		# alpha * sum
	addsd	%xmm4, %xmm2
	movsd	%xmm2, (%r8)

.Lnext_j:
	addq	$1, %rcx
	jmp	.Lmid

.Lnext_i:
	addq	$1, %rax
	jmp	.Louter

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size gemm, .-gemm

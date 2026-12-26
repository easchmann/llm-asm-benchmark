	.text
	.globl	gesummv
	.type	gesummv, @function
gesummv:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Save arguments in callee-saved registers.
	movq	%rdi, %rbx              # n
	movq	%rsi, %r12              # current A row
	movq	%rdx, %r13              # current B row
	movq	%rcx, %rbp              # current tmp element
	movq	%r8,  %r14              # x base
	movq	%r9,  %r15              # current y element

	leaq	0(,%rdi,8), %r10        # row size in bytes: 8*n
	movq	%r10, %r11
	andq	$-32, %r11              # vectorized byte bound: 32*floor(n/4)

	xorl	%edi, %edi              # outer row index

.Lrow:
	vxorpd	%ymm2, %ymm2, %ymm2     # A dot-product accumulator
	vxorpd	%ymm3, %ymm3, %ymm3     # B dot-product accumulator
	xorl	%eax, %eax              # inner byte offset

.Lvector_test:
	cmpq	%r11, %rax
	jae	.Lreduce

	vmovupd	(%r14,%rax), %ymm4      # x[j..j+3]
	vmovupd	(%r12,%rax), %ymm5      # A[i][j..j+3]
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2

	vmovupd	(%r13,%rax), %ymm6      # B[i][j..j+3]
	vmulpd	%ymm4, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm3, %ymm3

	addq	$32, %rax
	jmp	.Lvector_test

.Lreduce:
	# Reduce the four A lanes to XMM2's low double.
	vextractf128	$1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	vunpckhpd	%xmm2, %xmm2, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2

	# Reduce the four B lanes to XMM3's low double.
	vextractf128	$1, %ymm3, %xmm5
	vaddpd	%xmm5, %xmm3, %xmm3
	vunpckhpd	%xmm3, %xmm3, %xmm5
	vaddsd	%xmm5, %xmm3, %xmm3

.Ltail_test:
	cmpq	%r10, %rax
	jae	.Lrow_finish

	vmovsd	(%r14,%rax), %xmm4      # x[j]
	vmovsd	(%r12,%rax), %xmm5      # A[i][j]
	vmulsd	%xmm4, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2

	vmovsd	(%r13,%rax), %xmm6      # B[i][j]
	vmulsd	%xmm4, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm3, %xmm3

	addq	$8, %rax
	jmp	.Ltail_test

.Lrow_finish:
	vmovsd	%xmm2, 0(%rbp)          # tmp[i] = A dot product

	vmulsd	%xmm0, %xmm2, %xmm4     # alpha * tmp[i]
	vmulsd	%xmm1, %xmm3, %xmm5     # beta * B dot product
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, 0(%r15)          # y[i]

	addq	%r10, %r12              # next A row
	addq	%r10, %r13              # next B row
	addq	$8, %rbp
	addq	$8, %r15

	incq	%rdi
	cmpq	%rbx, %rdi
	jb	.Lrow

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	gesummv, .-gesummv

	.section	.note.GNU-stack,"",@progbits

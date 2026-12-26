	.text
	.globl	spmv
	.type	spmv, @function
spmv:
	# Load the stack-passed y argument before adjusting the stack.
	movq	8(%rsp), %r10

	# Preserve callee-saved registers.
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %rbp		# rows remaining
	movq	%rdx, %r12		# current rowptr[i]
	movq	%rcx, %r13		# col base
	movq	%r8,  %r14		# val base
	movq	%r9,  %r15		# x base
	movq	%r10, %rbx		# current y element

	testq	%rbp, %rbp
	jz	.Ldone

.Lrow_loop:
	movq	0(%r12), %rax		# start = rowptr[i]
	movq	8(%r12), %rdx		# end = rowptr[i+1]
	subq	%rax, %rdx		# nonzero count

	leaq	(%r13,%rax,8), %rsi	# current col pointer
	leaq	(%r14,%rax,8), %rdi	# current val pointer

	vpxor	%ymm0, %ymm0, %ymm0	# four-lane accumulator

.Lvector_test:
	cmpq	$4, %rdx
	jb	.Lreduce

	vmovdqu	(%rsi), %ymm1		# four 64-bit column indices
	vpcmpeqd %ymm2, %ymm2, %ymm2	# fresh all-ones gather mask
	vgatherqpd %ymm2, (%r15,%ymm1,8), %ymm3
	vmovupd	(%rdi), %ymm4
	vmulpd	%ymm4, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm0, %ymm0

	addq	$32, %rsi
	addq	$32, %rdi
	subq	$4, %rdx
	jmp	.Lvector_test

.Lreduce:
	# Add the high and low 128-bit halves, then the two scalar lanes.
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

.Lscalar_test:
	testq	%rdx, %rdx
	jz	.Lstore

	movq	(%rsi), %rax		# scalar 64-bit column index
	vmovsd	(%rdi), %xmm1
	vmulsd	(%r15,%rax,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	addq	$8, %rsi
	addq	$8, %rdi
	decq	%rdx
	jmp	.Lscalar_test

.Lstore:
	vmovsd	%xmm0, (%rbx)
	addq	$8, %r12
	addq	$8, %rbx
	decq	%rbp
	jnz	.Lrow_loop

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	spmv, .-spmv
	.section	.note.GNU-stack,"",@progbits

	.text
	.globl	spmv
	.type	spmv, @function

spmv:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# The six pushes move the stack-argument offset from 8 to 56.
	movq	56(%rsp), %rbx		# y
	movq	%rdi, %rbp		# nrows
	movq	%rdx, %r12		# rowptr
	movq	%rcx, %r13		# col
	movq	%r8,  %r14		# val
	movq	%r9,  %r15		# x

	xorl	%edi, %edi		# i = 0

.Lrow_loop:
	movq	(%r12,%rdi,8), %rsi	# p = rowptr[i]
	movq	8(%r12,%rdi,8), %rdx
	subq	%rsi, %rdx		# remaining = rowptr[i+1] - p

	vxorpd	%ymm0, %ymm0, %ymm0	# vector accumulator = 0

	cmpq	$4, %rdx
	jb	.Lreduce

	.p2align 4
.Lvector_loop:
	vmovdqu	(%r13,%rsi,8), %ymm2	# four 64-bit column indices
	vmovupd	(%r14,%rsi,8), %ymm1	# four matrix values

	vpcmpeqd %ymm4, %ymm4, %ymm4	# refresh all-ones gather mask
	vgatherqpd %ymm4, (%r15,%ymm2,8), %ymm3

	vmulpd	%ymm3, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0

	addq	$4, %rsi
	subq	$4, %rdx
	cmpq	$4, %rdx
	jae	.Lvector_loop

.Lreduce:
	# xmm0 = {lane0 + lane2, lane1 + lane3}, then sum those two.
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	testq	%rdx, %rdx
	jz	.Lstore_row

	.p2align 4
.Lscalar_loop:
	movq	(%r13,%rsi,8), %rcx
	vmovsd	(%r14,%rsi,8), %xmm1
	vmulsd	(%r15,%rcx,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	incq	%rsi
	decq	%rdx
	jnz	.Lscalar_loop

.Lstore_row:
	vmovsd	%xmm0, (%rbx,%rdi,8)
	incq	%rdi
	cmpq	%rbp, %rdi
	jb	.Lrow_loop

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	spmv, .-spmv
	.section	.note.GNU-stack,"",@progbits

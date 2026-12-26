	.text
	.globl	spmv
	.type	spmv, @function
spmv:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		# nrows
	movq	%rdx, %rbp		# current rowptr[i]
	movq	%rcx, %r13		# col
	movq	%r8,  %r14		# val
	movq	%r9,  %r15		# x
	movq	56(%rsp), %rbx		# y

	xorl	%edi, %edi		# i = 0
	testq	%r12, %r12
	jle	.Lspmv_done

.Lspmv_row:
	movq	0(%rbp), %rsi		# k = rowptr[i]
	movq	8(%rbp), %rdx		# end = rowptr[i+1]
	vxorpd	%ymm0, %ymm0, %ymm0	# four partial sums = 0

	# vector_end = start + ((end - start) & -4)
	movq	%rdx, %r10
	subq	%rsi, %r10
	andq	$-4, %r10
	addq	%rsi, %r10

	cmpq	%r10, %rsi
	jae	.Lspmv_reduce

.Lspmv_vector:
	vmovupd	(%r14,%rsi,8), %ymm1	# val[k .. k+3]
	vmovdqu	(%r13,%rsi,8), %ymm2	# col[k .. k+3]

	vpcmpeqd %ymm4, %ymm4, %ymm4	# all-ones gather mask
	vxorpd	%ymm3, %ymm3, %ymm3
	vgatherqpd %ymm4, (%r15,%ymm2,8), %ymm3

	vmulpd	%ymm3, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0

	addq	$4, %rsi
	cmpq	%r10, %rsi
	jb	.Lspmv_vector

.Lspmv_reduce:
	# Reduce the four partial sums to the low double of xmm0.
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	cmpq	%rdx, %rsi
	jae	.Lspmv_store

.Lspmv_tail:
	movq	(%r13,%rsi,8), %rax	# column index
	vmovsd	(%r14,%rsi,8), %xmm1
	vmulsd	(%r15,%rax,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	incq	%rsi
	cmpq	%rdx, %rsi
	jb	.Lspmv_tail

.Lspmv_store:
	vmovsd	%xmm0, (%rbx,%rdi,8)

	addq	$8, %rbp
	incq	%rdi
	cmpq	%r12, %rdi
	jb	.Lspmv_row

.Lspmv_done:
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

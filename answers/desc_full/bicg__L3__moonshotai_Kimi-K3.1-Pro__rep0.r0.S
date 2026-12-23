	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	# Arguments:
	#   rdi = m, rsi = n, rdx = A, rcx = s
	#   r8 = q, r9 = p, 8(%rsp) = r
	movq	8(%rsp), %r10

	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		# r12 = m
	movq	%rsi, %r13		# r13 = number of rows remaining
	movq	%rdx, %r14		# r14 = current row of A
	movq	%rcx, %r15		# r15 = s
	movq	%r8,  %rbx		# rbx = current element of q
	movq	%r9,  %rbp		# rbp = p

	# Number of columns handled by the four-wide vector loops.
	movq	%r12, %r11
	andq	$-4, %r11

	# Initialize all of s to zero.
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%eax, %eax

.Lzero_vector:
	cmpq	%r11, %rax
	jae	.Lzero_tail
	vmovupd	%ymm0, (%r15,%rax,8)
	addq	$4, %rax
	jmp	.Lzero_vector

.Lzero_tail:
	cmpq	%r12, %rax
	jae	.Lrow_start
	vmovsd	%xmm0, (%r15,%rax,8)
	incq	%rax
	jmp	.Lzero_tail

	# Process one matrix row at a time.  Each A element is used both
	# to accumulate s[j] += r[i] * A[i,j] and q[i] += A[i,j] * p[j].
.Lrow_start:
	vxorpd	%ymm3, %ymm3, %ymm3	# Four partial sums for q[i]
	vbroadcastsd (%r10), %ymm2	# r[i]
	xorl	%eax, %eax		# j = 0

.Lcolumn_vector:
	cmpq	%r11, %rax
	jae	.Lreduce_q

	vmovupd	(%r14,%rax,8), %ymm0	# Four A elements

	vmulpd	%ymm2, %ymm0, %ymm1
	vaddpd	(%r15,%rax,8), %ymm1, %ymm1
	vmovupd	%ymm1, (%r15,%rax,8)

	vmulpd	(%rbp,%rax,8), %ymm0, %ymm0
	vaddpd	%ymm0, %ymm3, %ymm3

	addq	$4, %rax
	jmp	.Lcolumn_vector

.Lreduce_q:
	# Reduce the four vector partial sums to one scalar.
	vextractf128 $1, %ymm3, %xmm0
	vaddpd	%xmm0, %xmm3, %xmm3
	vpermilpd $1, %xmm3, %xmm0
	vaddsd	%xmm0, %xmm3, %xmm3

.Lcolumn_tail:
	cmpq	%r12, %rax
	jae	.Lrow_done

	vmovsd	(%r14,%rax,8), %xmm0

	vmulsd	%xmm2, %xmm0, %xmm1
	vaddsd	(%r15,%rax,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%r15,%rax,8)

	vmulsd	(%rbp,%rax,8), %xmm0, %xmm0
	vaddsd	%xmm0, %xmm3, %xmm3

	incq	%rax
	jmp	.Lcolumn_tail

.Lrow_done:
	vmovsd	%xmm3, (%rbx)
	addq	$8, %rbx		# Advance q
	addq	$8, %r10		# Advance r
	leaq	(%r14,%r12,8), %r14	# Advance A by one row

	decq	%r13
	jne	.Lrow_start

	vzeroupper

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	bicg, .-bicg
	.section .note.GNU-stack,"",@progbits

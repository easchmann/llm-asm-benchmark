	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	# Fetch the seventh argument before changing the stack pointer.
	movq	8(%rsp), %r10

	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Fixed pointers and loop limits.
	movq	%rsi, %r13		# remaining rows = n
	movq	%rcx, %r14		# s
	movq	%r9, %r15		# p
	movq	%r8, %rbx		# current q element
	movq	%r10, %rbp		# current r element

	movq	%rdi, %r12
	shlq	$3, %r12		# row stride B = 8*m

	movq	%rdi, %rsi
	andq	$3, %rsi		# scalar tail length T = m % 4
	andq	$-4, %rdi
	shlq	$3, %rdi		# vectorized row size V = 8*(m & ~3)

	# Initialize all m elements of s to zero.
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%eax, %eax

.Lzero_vectors:
	cmpq	%rdi, %rax
	jae	.Lzero_tail_setup
	vmovupd	%ymm0, (%r14,%rax)
	addq	$32, %rax
	jmp	.Lzero_vectors

.Lzero_tail_setup:
	movq	%rsi, %rcx
	testq	%rcx, %rcx
	jz	.Lrow_loop

.Lzero_tail:
	vmovsd	%xmm0, (%r14,%rax)
	addq	$8, %rax
	decq	%rcx
	jnz	.Lzero_tail

	# Process one row of A per iteration.
.Lrow_loop:
	vxorpd	%ymm0, %ymm0, %ymm0	# packed q dot-product accumulator
	vbroadcastsd	(%rbp), %ymm3	# four copies of r[i]
	xorl	%eax, %eax		# byte offset within this row

.Lcolumn_vectors:
	cmpq	%rdi, %rax
	jae	.Lreduce_q

	vmovupd	(%rdx,%rax), %ymm1	# A[i,j..j+3]
	vmovupd	(%r15,%rax), %ymm2	# p[j..j+3]
	vmulpd	%ymm2, %ymm1, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	# Reuse the loaded A values for s[j] += A[i,j] * r[i].
	vmulpd	%ymm3, %ymm1, %ymm1
	vmovupd	(%r14,%rax), %ymm2
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%r14,%rax)

	addq	$32, %rax
	jmp	.Lcolumn_vectors

.Lreduce_q:
	# Reduce four packed partial sums to one scalar in xmm0.
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vpermilpd	$1, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	movq	%rsi, %rcx
	testq	%rcx, %rcx
	jz	.Lstore_q

.Lcolumn_tail:
	vmovsd	(%rdx,%rax), %xmm1	# A[i,j]

	vmulsd	(%r15,%rax), %xmm1, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0	# q sum += A[i,j] * p[j]

	vmulsd	%xmm3, %xmm1, %xmm1
	vaddsd	(%r14,%rax), %xmm1, %xmm1
	vmovsd	%xmm1, (%r14,%rax)	# s[j] += A[i,j] * r[i]

	addq	$8, %rax
	decq	%rcx
	jnz	.Lcolumn_tail

.Lstore_q:
	vmovsd	%xmm0, (%rbx)

	addq	%r12, %rdx		# next row of A
	addq	$8, %rbp		# next r element
	addq	$8, %rbx		# next q element
	decq	%r13
	jnz	.Lrow_loop

	vzeroupper

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	bicg, .-bicg
	.section	.note.GNU-stack,"",@progbits

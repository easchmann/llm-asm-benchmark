	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	# Arguments:
	#   rdi = m, rsi = n, rdx = A, rcx = s
	#   r8 = q, r9 = p, 8(%rsp) = r
	movq	%rdi, %r11		# Keep m in r11.
	movq	8(%rsp), %r10		# r10 points to the current r element.

	# rdi = m rounded down to a multiple of four.
	movq	%r11, %rdi
	andq	$-4, %rdi

	# Initialize all of s to zero.
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%eax, %eax		# rax = column index
.Lzero_vectors:
	cmpq	%rdi, %rax
	jae	.Lzero_tail
	vmovupd	%ymm0, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Lzero_vectors

.Lzero_tail:
	cmpq	%r11, %rax
	jae	.Lrow_loop
	vmovsd	%xmm0, (%rcx,%rax,8)
	incq	%rax
	jmp	.Lzero_tail

	# Each iteration handles one matrix row.  It computes q[i] and
	# performs s[j] += A[i,j] * r[i] for every column j.
	.p2align 4
.Lrow_loop:
	vxorpd	%ymm0, %ymm0, %ymm0	# Vector accumulator for q[i].
	vbroadcastsd	(%r10), %ymm3	# Broadcast r[i].
	xorl	%eax, %eax

	testq	%rdi, %rdi
	je	.Lreduce_q

	.p2align 4
.Lvector_loop:
	vmovupd	(%rdx), %ymm1		# Four A elements.
	vmovupd	(%r9,%rax,8), %ymm2	# Four p elements.

	# Accumulate four products belonging to q[i].
	vmulpd	%ymm2, %ymm1, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	# Update four elements of s.
	vmovupd	(%rcx,%rax,8), %ymm2
	vmulpd	%ymm3, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%rcx,%rax,8)

	addq	$32, %rdx		# Advance within the A row.
	addq	$4, %rax
	cmpq	%rdi, %rax
	jb	.Lvector_loop

.Lreduce_q:
	# Horizontal sum of ymm0; its low scalar becomes the q accumulator.
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	# Handle the remaining zero to three columns.
.Lscalar_test:
	cmpq	%r11, %rax
	jae	.Lstore_q

	vmovsd	(%rdx), %xmm1		# A[i,j]
	vmovsd	(%r9,%rax,8), %xmm2	# p[j]
	vmulsd	%xmm2, %xmm1, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0	# q[i] += A[i,j] * p[j]

	vmovsd	(%rcx,%rax,8), %xmm2
	vmulsd	%xmm3, %xmm1, %xmm1	# xmm3 also contains r[i] in its low lane
	vaddsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%rcx,%rax,8)

	addq	$8, %rdx
	incq	%rax
	jmp	.Lscalar_test

.Lstore_q:
	vmovsd	%xmm0, (%r8)
	addq	$8, %r8
	addq	$8, %r10

	# rdx already points to the next row of A.
	decq	%rsi
	jne	.Lrow_loop

	vzeroupper
	ret
	.size	bicg, .-bicg

	.section	.note.GNU-stack,"",@progbits

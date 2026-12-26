	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	# The seventh argument, r, is passed on the stack.
	movq	8(%rsp), %r11

	# r10 = m rounded down to a multiple of four.
	movq	%rdi, %r10
	andq	$-4, %r10

	# Initialize s[0:m] to zero.
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%eax, %eax
.Lzero_vectors:
	cmpq	%r10, %rax
	jae	.Lzero_tail
	vmovupd	%ymm0, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Lzero_vectors

.Lzero_tail:
	cmpq	%rdi, %rax
	jae	.Lzero_done
	vmovsd	%xmm0, (%rcx,%rax,8)
	incq	%rax
	jmp	.Lzero_tail

.Lzero_done:
	# rdx points at the current row of A, r11 at the current r element,
	# and r8 at the current q element.  rsi is the remaining row count.
.Lrow_loop:
	vxorpd	%ymm0, %ymm0, %ymm0       # Vector accumulator for q[i].
	vbroadcastsd (%r11), %ymm1        # Four copies of r[i].
	xorl	%eax, %eax                # j = 0.

.Lcolumn_vectors:
	cmpq	%r10, %rax
	jae	.Lreduce_q

	# Load four adjacent elements of the current row.
	vmovupd	(%rdx), %ymm2

	# Accumulate four partial products for q[i].
	vmulpd	(%r9,%rax,8), %ymm2, %ymm3
	vaddpd	%ymm3, %ymm0, %ymm0

	# s[j:j+4] += A[i,j:j+4] * r[i].
	vmulpd	%ymm2, %ymm1, %ymm3
	vaddpd	(%rcx,%rax,8), %ymm3, %ymm3
	vmovupd	%ymm3, (%rcx,%rax,8)

	addq	$32, %rdx
	addq	$4, %rax
	jmp	.Lcolumn_vectors

.Lreduce_q:
	# Reduce the four q accumulators to the low scalar of xmm0.
	vextractf128 $1, %ymm0, %xmm2
	vaddpd	%xmm2, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0

.Lcolumn_tail:
	cmpq	%rdi, %rax
	jae	.Lstore_q

	vmovsd	(%rdx), %xmm2

	# q[i] += A[i,j] * p[j].
	vmulsd	(%r9,%rax,8), %xmm2, %xmm3
	vaddsd	%xmm3, %xmm0, %xmm0

	# s[j] += A[i,j] * r[i].
	vmulsd	%xmm1, %xmm2, %xmm3
	vaddsd	(%rcx,%rax,8), %xmm3, %xmm3
	vmovsd	%xmm3, (%rcx,%rax,8)

	addq	$8, %rdx
	incq	%rax
	jmp	.Lcolumn_tail

.Lstore_q:
	vmovsd	%xmm0, (%r8)
	addq	$8, %r8
	addq	$8, %r11
	decq	%rsi
	jne	.Lrow_loop

	vzeroupper
	ret
	.size	bicg, .-bicg

	.section	.note.GNU-stack,"",@progbits

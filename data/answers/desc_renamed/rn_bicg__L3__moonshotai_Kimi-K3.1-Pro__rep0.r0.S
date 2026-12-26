	.text
	.globl	fwd_bwd_apply
	.type	fwd_bwd_apply, @function

fwd_bwd_apply:
	# Arguments:
	#   rdi = w, rsi = g, rdx = M, rcx = cols
	#   r8  = h, r9  = z, 8(%rsp) = rows
	movq	8(%rsp), %r10

	# Initialize g[0..rows-1] to zero.
	xorl	%eax, %eax
	vxorpd	%ymm0, %ymm0, %ymm0
	movq	%r10, %r11
	shrq	$2, %r11
	testq	%r11, %r11
	jz	.Lzero_tail_setup

.Lzero_vectors:
	vmovupd	%ymm0, (%rsi,%rax)
	addq	$32, %rax
	decq	%r11
	jnz	.Lzero_vectors

.Lzero_tail_setup:
	movq	%r10, %r11
	andq	$3, %r11
	testq	%r11, %r11
	jz	.Lcolumn_loop

.Lzero_tail:
	vmovsd	%xmm0, (%rsi,%rax)
	addq	$8, %rax
	decq	%r11
	jnz	.Lzero_tail

	# Process one matrix column at a time.  rdx points to its first element,
	# while rax is the byte offset of the current row within that column.
.Lcolumn_loop:
	vxorpd	%ymm0, %ymm0, %ymm0       # Four partial sums for h[j].
	vbroadcastsd	(%rdi), %ymm1       # w[j] in every lane.
	xorl	%eax, %eax
	movq	%r10, %r11
	shrq	$2, %r11
	testq	%r11, %r11
	jz	.Lreduce_dot

.Lrow_vectors:
	vmovupd	(%rdx,%rax), %ymm2        # Four elements of M's column.

	vmovupd	(%r9,%rax), %ymm3
	vmulpd	%ymm2, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm0, %ymm0       # Accumulate M^T * z.

	vmovupd	(%rsi,%rax), %ymm4
	vmulpd	%ymm2, %ymm1, %ymm2
	vaddpd	%ymm2, %ymm4, %ymm4
	vmovupd	%ymm4, (%rsi,%rax)        # Accumulate M * w.

	addq	$32, %rax
	decq	%r11
	jnz	.Lrow_vectors

.Lreduce_dot:
	# Reduce the four vector partial sums to the low scalar of xmm0.
	vextractf128	$1, %ymm0, %xmm2
	vaddpd	%xmm2, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0

	# Handle the remaining zero to three rows.
	movq	%r10, %r11
	andq	$3, %r11
	testq	%r11, %r11
	jz	.Lstore_h

.Lrow_tail:
	vmovsd	(%rdx,%rax), %xmm2

	vmovsd	(%r9,%rax), %xmm3
	vmulsd	%xmm2, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm0, %xmm0

	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	(%rsi,%rax), %xmm2, %xmm2
	vmovsd	%xmm2, (%rsi,%rax)

	addq	$8, %rax
	decq	%r11
	jnz	.Lrow_tail

.Lstore_h:
	vmovsd	%xmm0, (%r8)

	# rax == rows * 8, so it also advances M to the next column.
	addq	%rax, %rdx
	addq	$8, %rdi
	addq	$8, %r8
	decq	%rcx
	jnz	.Lcolumn_loop

	vzeroupper
	ret

	.size	fwd_bwd_apply, .-fwd_bwd_apply
	.section	.note.GNU-stack,"",@progbits

	.text
	.globl	mvt
	.type	mvt, @function
mvt:
	# Arguments:
	#   rdi = n, rsi = x1, rdx = x2
	#   rcx = y_1, r8 = y_2, r9 = A

	movq	%r9, %r11		# r11 = current row of A
	movq	%rdi, %r9
	andq	$-4, %r9		# r9 = n rounded down to a multiple of 4
	xorl	%r10d, %r10d		# r10 = i

.Lmvt_row:
	vxorpd	%ymm0, %ymm0, %ymm0	# Vector dot-product accumulator
	vbroadcastsd	(%r8,%r10,8), %ymm4	# y_2[i] in all four lanes
	xorl	%eax, %eax		# rax = j

.Lmvt_vector_loop:
	cmpq	%r9, %rax
	jae	.Lmvt_reduce

	# Load four adjacent elements of row i.
	vmovupd	(%r11,%rax,8), %ymm2

	# Accumulate A[i,j] * y_1[j] for x1[i].
	vmovupd	(%rcx,%rax,8), %ymm3
	vmulpd	%ymm2, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm0, %ymm0

	# x2[j] += A[i,j] * y_2[i].
	vmovupd	(%rdx,%rax,8), %ymm3
	vmulpd	%ymm4, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm3, %ymm3
	vmovupd	%ymm3, (%rdx,%rax,8)

	addq	$4, %rax
	jmp	.Lmvt_vector_loop

.Lmvt_reduce:
	# Horizontally sum the four double-precision lanes of ymm0.
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

.Lmvt_tail:
	cmpq	%rdi, %rax
	jae	.Lmvt_row_done

	vmovsd	(%r11,%rax,8), %xmm1	# A[i,j]

	# Add this row's contribution to the dot product.
	vmulsd	(%rcx,%rax,8), %xmm1, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0

	# Handle a remaining column of the transpose multiplication.
	vmulsd	(%r8,%r10,8), %xmm1, %xmm1
	vaddsd	(%rdx,%rax,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%rdx,%rax,8)

	incq	%rax
	jmp	.Lmvt_tail

.Lmvt_row_done:
	# Add the completed matrix-vector product element to x1[i].
	vaddsd	(%rsi,%r10,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%rsi,%r10,8)

	incq	%r10
	leaq	(%r11,%rdi,8), %r11	# Advance A by one row
	cmpq	%rdi, %r10
	jne	.Lmvt_row

	vzeroupper
	ret
	.size	mvt, .-mvt

	.section	.note.GNU-stack,"",@progbits

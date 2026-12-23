	.text
	.globl	mvt
	.type	mvt, @function

# void mvt(long n, double *x1, double *x2,
#          const double *y_1, const double *y_2, const double *A)
#
# System V AMD64 arguments:
#   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
#
# Register allocation:
#   rbx = row stride of A in bytes (8*n)          (callee-saved)
#   r12 = vector end = n & -4 (elements)          (callee-saved)
#   r13 = current row pointer into A              (callee-saved)
#   rax = i (row index)
#   r10 = j (inner element index)
#   ymm0/xmm0 = dot-product accumulator (loop 1)
#   ymm1, ymm2/xmm1, xmm2 = load/arithmetic temporaries
#   ymm3/xmm3 = broadcast y_2[i] (loop 2)

mvt:
	pushq	%rbx
	pushq	%r12
	pushq	%r13

	movq	%rdi, %rbx
	shlq	$3, %rbx			# rbx = 8*n, row stride in bytes
	movq	%rdi, %r12
	andq	$-4, %r12			# r12 = n & -4, full 4-wide vector count

	# -----------------------------------------------------------
	# Pass 1: x1[i] += dot(A[i][:], y_1)   for i = 0 .. n-1
	# -----------------------------------------------------------
	movq	%r9, %r13			# row pointer = A
	xorl	%eax, %eax			# i = 0
.L1_outer:
	cmpq	%rdi, %rax
	jge	.L1_done

	vxorpd	%ymm0, %ymm0, %ymm0		# accumulator = 0

	xorl	%r10d, %r10d			# j = 0
.L1_vec:
	cmpq	%r12, %r10
	jge	.L1_vec_done
	vmovupd	(%r13,%r10,8), %ymm1		# A[i][j..j+3]
	vmovupd	(%rcx,%r10,8), %ymm2		# y_1[j..j+3]
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %r10
	jmp	.L1_vec
.L1_vec_done:

	# horizontal reduction of ymm0 to a scalar in xmm0
	vextractf128	$1, %ymm0, %xmm1	# xmm1 = high 128 bits
	vaddpd	%xmm1, %xmm0, %xmm0		# xmm0 = lo + hi (2 lanes)
	vunpckhpd	%xmm0, %xmm0, %xmm1	# xmm1[0] = xmm0[1]
	vaddsd	%xmm1, %xmm0, %xmm0		# xmm0[0] = total

	# scalar tail: j continues from n & -4 up to n-1
.L1_tail:
	cmpq	%rdi, %r10
	jge	.L1_tail_done
	vmovsd	(%r13,%r10,8), %xmm1		# A[i][j]
	vmulsd	(%rcx,%r10,8), %xmm1, %xmm1	# * y_1[j]
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%r10
	jmp	.L1_tail
.L1_tail_done:

	# x1[i] += dot
	vmovsd	(%rsi,%rax,8), %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%rsi,%rax,8)

	addq	%rbx, %r13			# advance to next row of A
	incq	%rax
	jmp	.L1_outer
.L1_done:

	# -----------------------------------------------------------
	# Pass 2: x2[j] += A[i][j] * y_2[i] over all i, j
	#         (row-wise accumulation of A^T * y_2, unit stride)
	# -----------------------------------------------------------
	movq	%r9, %r13			# row pointer = A
	xorl	%eax, %eax			# i = 0
.L2_outer:
	cmpq	%rdi, %rax
	jge	.L2_done

	vbroadcastsd	(%r8,%rax,8), %ymm3	# ymm3 = {y_2[i] x 4}

	xorl	%r10d, %r10d			# j = 0
.L2_vec:
	cmpq	%r12, %r10
	jge	.L2_vec_done
	vmovupd	(%r13,%r10,8), %ymm1		# A[i][j..j+3]
	vmulpd	%ymm3, %ymm1, %ymm1		# * y_2[i]
	vmovupd	(%rdx,%r10,8), %ymm2		# x2[j..j+3]
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%rdx,%r10,8)		# store back
	addq	$4, %r10
	jmp	.L2_vec
.L2_vec_done:

	# scalar tail: j continues from n & -4 up to n-1
.L2_tail:
	cmpq	%rdi, %r10
	jge	.L2_tail_done
	vmovsd	(%r13,%r10,8), %xmm1		# A[i][j]
	vmulsd	%xmm3, %xmm1, %xmm1		# * y_2[i] (low lane of ymm3)
	vmovsd	(%rdx,%r10,8), %xmm2		# x2[j]
	vaddsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%rdx,%r10,8)
	incq	%r10
	jmp	.L2_tail
.L2_tail_done:

	addq	%rbx, %r13			# advance to next row of A
	incq	%rax
	jmp	.L2_outer
.L2_done:

	vzeroupper
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	mvt, .-mvt

	.section	.note.GNU-stack,"",@progbits

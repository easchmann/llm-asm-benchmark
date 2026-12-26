	.text
	.globl mm2
	.type mm2, @function

# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# Computes: D = beta*D + alpha*(A*B)*C
# Uses tmp (ni x nj) as scratch space for A*B.
# All matrices row-major. No overlap between arrays.

mm2:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r10
	pushq	%r11
	movq	%rsp, %rbp
	subq	$64, %rsp

	# Save dimensions and scalars
	movq	%rdi, -8(%rbp)		# ni
	movq	%rsi, -16(%rbp)		# nj
	movq	%rdx, -24(%rbp)		# nk
	movq	%rcx, -32(%rbp)		# nl
	movsd	%xmm4, -40(%rbp)		# alpha
	movsd	%xmm5, -48(%rbp)		# beta

	# Load pointers (original stack args at [rbp+8], [rbp+16], etc.)
	movq	8(%rbp), %r14		# tmp
	movq	16(%rbp), %r15		# A
	movq	24(%rbp), %r10		# B
	movq	32(%rbp), %r11		# C
	movq	40(%rbp), %rdi		# D

	# Step 1: Zero tmp (ni x nj)
	movq	-8(%rbp), %rax
	movq	-16(%rbp), %rcx
	lea	(%r14), %rsi
.Lzero_outer:
	testq	%rax, %rax
	jle	.Lzero_done
	movq	%rcx, %rdx
.Lzero_inner:
	testq	%rdx, %rdx
	jle	.Lzero_inner_done
	movq	$0, (%rsi)
	addq	$8, %rsi
	decq	%rdx
	jmp	.Lzero_inner
.Lzero_inner_done:
	decq	%rax
	jmp	.Lzero_outer
.Lzero_done:

	# Step 2: T = A * B
	# T[i][j] = sum_{k=0}^{nk-1} A[i][k] * B[k][j]
	movq	-8(%rbp), %rax		# ni
	movq	$0, %rbx			# i
.Lstep2_i:
	cmpq	%rax, %rbx
	jge	.Lstep2_i_done

	movq	-16(%rbp), %rcx		# nj
	movq	$0, %rdx			# j
.Lstep2_j:
	cmpq	%rcx, %rdx
	jge	.Lstep2_j_done

	xorpd	%xmm0, %xmm0		# sum = 0
	movq	-24(%rbp), %r8		# nk
	movq	$0, %r9			# k
.Lstep2_k:
	cmpq	%r8, %r9
	jge	.Lstep2_k_done

	# A[i*nk+k]
	movq	%rbx, %r12
	imulq	%r8, %r12
	addq	%r9, %r12
	movsd	(%r15, %r12, 8), %xmm1

	# B[k*nj+j]
	movq	%r9, %r13
	imulq	%rcx, %r13
	addq	%rdx, %r13
	movsd	(%r10, %r13, 8), %xmm2

	mulsd	%xmm1, %xmm2
	addsd	%xmm0, %xmm2
	movsd	%xmm2, %xmm0

	incq	%r9
	jmp	.Lstep2_k
.Lstep2_k_done:

	# T[i*nj+j] = sum
	movq	%rbx, %r12
	imulq	%rcx, %r12
	addq	%rdx, %r12
	movsd	%xmm0, (%r14, %r12, 8)

	incq	%rdx
	jmp	.Lstep2_j
.Lstep2_j_done:
	incq	%rbx
	jmp	.Lstep2_i
.Lstep2_i_done:

	# Step 3: D = beta*D + alpha*T*C
	# D[i][l] = beta*D[i][l] + alpha * sum_{j=0}^{nj-1} T[i][j] * C[j][l]
	movq	-8(%rbp), %rax		# ni
	movq	$0, %rbx			# i
.Lstep3_i:
	cmpq	%rax, %rbx
	jge	.Lstep3_i_done

	movq	-32(%rbp), %rcx		# nl
	movq	$0, %rdx			# l
.Lstep3_l:
	cmpq	%rcx, %rdx
	jge	.Lstep3_l_done

	xorpd	%xmm0, %xmm0		# sum = 0
	movq	-16(%rbp), %r8		# nj
	movq	$0, %r9			# j
.Lstep3_j:
	cmpq	%r8, %r9
	jge	.Lstep3_j_done

	# T[i*nj+j]
	movq	%rbx, %r12
	imulq	%r8, %r12
	addq	%r9, %r12
	movsd	(%r14, %r12, 8), %xmm1

	# C[j*nl+l]
	movq	%r9, %r13
	imulq	%rcx, %r13
	addq	%rdx, %r13
	movsd	(%r11, %r13, 8), %xmm2

	mulsd	%xmm1, %xmm2
	movsd	-40(%rbp), %xmm3		# alpha
	mulsd	%xmm3, %xmm2
	addsd	%xmm0, %xmm2
	movsd	%xmm2, %xmm0

	incq	%r9
	jmp	.Lstep3_j
.Lstep3_j_done:

	# D[i*nl+l] = beta * D[i*nl+l] + sum
	movq	%rbx, %r12
	imulq	%rcx, %r12
	addq	%rdx, %r12
	movsd	(%rdi, %r12, 8), %xmm1
	movsd	-48(%rbp), %xmm3		# beta
	mulsd	%xmm3, %xmm1
	addsd	%xmm0, %xmm1
	movsd	%xmm1, (%rdi, %r12, 8)

	incq	%rdx
	jmp	.Lstep3_l
.Lstep3_l_done:
	incq	%rbx
	jmp	.Lstep3_i
.Lstep3_i_done:

	leave
	ret

	.size mm2, .-mm2
	.section .note.GNU-stack,"",@progbits

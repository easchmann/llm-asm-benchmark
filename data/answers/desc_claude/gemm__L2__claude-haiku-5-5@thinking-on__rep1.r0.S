	.text
	.globl	gemm
	.type	gemm, @function

# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta,
# rcx=C, r8=A, r9=B
#
# Step 1: C[p] *= beta for all ni*nj elements.
# Step 2: for i, for k: a = alpha*A[i][k];
#         for j: C[i][j] += a*B[k][j]
#
# Only SSE2 scalar double instructions are used. No calls are made.

gemm:
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	mov	%rdi, %r15		# r15 = ni
	mov	%rsi, %r14		# r14 = nj
	mov	%rdx, %r13		# r13 = nk
	mov	%rcx, %r12		# r12 = C
	mov	%r8,  %rbx		# rbx = A
	mov	%r9,  %rbp		# rbp = B

	# ---- Step 1: C *= beta ----
	mov	%r15, %rax
	imul	%r14, %rax		# rax = ni*nj
	xor	%r10d, %r10d
1:
	cmp	%rax, %r10
	jge	2f
	movsd	(%r12,%r10,8), %xmm2
	mulsd	%xmm1, %xmm2
	movsd	%xmm2, (%r12,%r10,8)
	inc	%r10
	jmp	1b
2:

	# ---- Step 2: C += alpha * A * B ----
	mov	%r12, %rdi		# rdi = curC (row i of C)
	mov	%rbx, %rsi		# rsi = curA (row i of A)
	xor	%r8d, %r8d		# r8 = i
3:
	cmp	%r15, %r8
	jge	9f				# all rows done

	mov	%rbp, %r10		# r10 = pBk (row k of B), starts at B
	xor	%r9d, %r9d		# r9 = k
4:
	cmp	%r13, %r9
	jge	5f				# k loop done

	movsd	(%rsi), %xmm2		# A[i][k]
	mulsd	%xmm0, %xmm2		# xmm2 = alpha * A[i][k]

	mov	%rdi, %rdx		# rdx = pCij, starts at row i of C
	mov	%r10, %r11		# r11 = pBkj, starts at row k of B
	xor	%ecx, %ecx		# rcx = j
6:
	cmp	%r14, %rcx
	jge	7f				# j loop done

	movsd	(%r11), %xmm3		# B[k][j]
	mulsd	%xmm2, %xmm3		# a * B[k][j]
	addsd	(%rdx), %xmm3		# + C[i][j]
	movsd	%xmm3, (%rdx)
	add	$8, %r11
	add	$8, %rdx
	inc	%rcx
	jmp	6b
7:
	add	$8, %rsi			# next element of row i of A
	lea	(,%r14,8), %rax		# nj*8
	add	%rax, %r10			# next row of B
	inc	%r9
	jmp	4b
5:
	# rsi now points to row i+1 of A (advanced by nk*8)
	lea	(,%r14,8), %rax		# nj*8
	add	%rax, %rdi			# next row of C
	inc	%r8
	jmp	3b
9:
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret

	.size	gemm, .-gemm

	.section	.note.GNU-stack,"",@progbits

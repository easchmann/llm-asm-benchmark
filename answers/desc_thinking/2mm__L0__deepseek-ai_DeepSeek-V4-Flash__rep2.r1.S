	.globl mm2
	.text

# void mm2(long ni, long nj, long nk, long nl, 
#          double alpha, double beta, double *tmp, 
#          const double *A, const double *B, const double *C, double *D)
#
# Arguments:
#   rdi = ni
#   rsi = nj
#   rdx = nk
#   rcx = nl
#   xmm0 = alpha
#   xmm1 = beta
#   r8  = tmp
#   r9  = A
#   Stack: [rsp+8]  = B
#          [rsp+16] = C
#          [rsp+24] = D

mm2:
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$40, %rsp

	# Save arguments that are used often
	mov	%rdi, -24(%rbp)		# ni
	mov	%rsi, -32(%rbp)		# nj
	mov	%rdx, -40(%rbp)		# nk
	mov	%rcx, -48(%rbp)		# nl

	# Load B, C, D from stack
	mov	16(%rbp), %r10		# B
	mov	24(%rbp), %r11		# C
	mov	32(%rbp), %r12		# D  (callee-saved, but we preserve it)

	# Save alpha and beta
	movsd	%xmm0, -8(%rbp)		# alpha
	movsd	%xmm1, -16(%rbp)	# beta

	# Use r13 = ni, r14 = nj, r15 = nk for the first loop
	mov	-24(%rbp), %r13		# ni
	mov	-32(%rbp), %r14		# nj
	mov	-40(%rbp), %r15		# nk

	# ---------- First loop: tmp[i*nj + j] = sum_k alpha*A[i*nk+k]*B[k*nj+j] ----------
	xor	%rax, %rax		# i = 0
.L1_outer_i:
	cmp	%r13, %rax
	jge	.L1_done
	# j in 0..nj-1
	xor	%rcx, %rcx		# j = 0
.L1_inner_j:
	cmp	%r14, %rcx
	jge	.L1_next_i
	# Compute index: i*nj + j => rdx = i*nj + j
	mov	%rax, %rdx
	imul	%r14, %rdx
	add	%rcx, %rdx
	# tmp[rdx] = 0
	pxor	%xmm2, %xmm2
	movsd	%xmm2, (%r8,%rdx,8)
	# k loop
	xor	%rsi, %rsi		# k = 0
	pxor	%xmm3, %xmm3		# sum = 0
.L1_k:
	cmp	%r15, %rsi
	jge	.L1_store
	# A[i*nk + k] -> address = A + (i*nk + k)*8
	mov	%rax, %rdi
	imul	%r15, %rdi
	add	%rsi, %rdi
	movsd	(%r9,%rdi,8), %xmm4
	# B[k*nj + j] -> address = B + (k*nj + j)*8
	mov	%rsi, %rdi
	imul	%r14, %rdi
	add	%rcx, %rdi
	movsd	(%r10,%rdi,8), %xmm5
	# multiply
	mulsd	%xmm5, %xmm4
	mulsd	-8(%rbp), %xmm4		# * alpha
	addsd	%xmm4, %xmm3
	inc	%rsi
	jmp	.L1_k
.L1_store:
	movsd	%xmm3, (%r8,%rdx,8)
	inc	%rcx
	jmp	.L1_inner_j
.L1_next_i:
	inc	%rax
	jmp	.L1_outer_i
.L1_done:

	# ---------- Second loop: D[i*nl + j] = beta*D[i*nl+j] + sum_k tmp[i*nj+k]*C[k*nl+j] ----------
	# r13 = ni, r15 = nl, r14 = nj
	mov	-48(%rbp), %r15		# nl
	xor	%rax, %rax		# i = 0
.L2_outer_i:
	cmp	%r13, %rax
	jge	.L2_done
	xor	%rcx, %rcx		# j = 0
.L2_inner_j:
	cmp	%r15, %rcx
	jge	.L2_next_i
	# index = i*nl + j
	mov	%rax, %rdx
	imul	%r15, %rdx
	add	%rcx, %rdx
	# D[rdx] *= beta
	movsd	(%r12,%rdx,8), %xmm2
	mulsd	-16(%rbp), %xmm2
	# k loop over nj
	xor	%rsi, %rsi		# k = 0
	pxor	%xmm3, %xmm3		# sum = 0
.L2_k:
	cmp	%r14, %rsi
	jge	.L2_store
	# tmp[i*nj + k] -> tmp + (i*nj + k)*8
	mov	%rax, %rdi
	imul	%r14, %rdi
	add	%rsi, %rdi
	movsd	(%r8,%rdi,8), %xmm4
	# C[k*nl + j] -> C + (k*nl + j)*8
	mov	%rsi, %rdi
	imul	%r15, %rdi
	add	%rcx, %rdi
	movsd	(%r11,%rdi,8), %xmm5
	mulsd	%xmm5, %xmm4
	addsd	%xmm4, %xmm3
	inc	%rsi
	jmp	.L2_k
.L2_store:
	addsd	%xmm3, %xmm2
	movsd	%xmm2, (%r12,%rdx,8)
	inc	%rcx
	jmp	.L2_inner_j
.L2_next_i:
	inc	%rax
	jmp	.L2_outer_i
.L2_done:

	# Restore registers and return
	add	$40, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret

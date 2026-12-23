	.text
	.globl mm2
	.p2align 4

# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C, double *D)
#
# System V AMD64 ABI:
# rdi = ni
# rsi = nj
# rdx = nk
# rcx = nl
# xmm0 = alpha
# xmm1 = beta
# (stack) [rsp+16] = tmp   (after push rbp, rsp+16 is original [rsp])
# (stack) [rsp+24] = A
# (stack) [rsp+32] = B
# (stack) [rsp+40] = C
# (stack) [rsp+48] = D

mm2:
	push	rbp
	mov	rbp, rsp
	push	rbx
	push	r12
	push	r13
	push	r14
	push	r15
	push	r11
	push	r10
	sub	rsp, 16

	# Save alpha and beta to stack
	movsd	QWORD PTR [rsp], xmm0      # save alpha
	movsd	QWORD PTR [rsp+8], xmm1    # save beta

	# Load pointers from stack
	# After push rbp, the original stack args are at:
	# [rbp+8]  = return address
	# [rbp+16] = tmp
	# [rbp+24] = A
	# [rbp+32] = B
	# [rbp+40] = C
	# [rbp+48] = D
	mov	rbx,  QWORD PTR [rbp+16]   # tmp
	mov	r12,  QWORD PTR [rbp+24]   # A
	mov	r13,  QWORD PTR [rbp+32]   # B
	mov	r14,  QWORD PTR [rbp+40]   # C
	mov	r15,  QWORD PTR [rbp+48]   # D

	# Reload alpha and beta
	movsd	xmm0, QWORD PTR [rsp]      # alpha
	movsd	xmm1, QWORD PTR [rsp+8]    # beta

	# Register assignments:
	# rdi = ni
	# rsi = nj
	# rdx = nk
	# rcx = nl
	# rbx = tmp
	# r12 = A
	# r13 = B
	# r14 = C
	# r15 = D
	# xmm0 = alpha
	# xmm1 = beta

	# Phase 1: tmp = alpha * A * B
	# for i in 0..ni-1:
	#   for j in 0..nj-1:
	#     sum = 0
	#     for k in 0..nk-1:
	#       sum += alpha * A[i*nk+k] * B[k*nj+j]
	#     tmp[i*nj+j] = sum

	mov	rax, 0          # i = 0
.Lp1_i:
	cmp	rax, rdi        # i < ni?
	je	.Lp1_done
	mov	r8, 0           # j = 0
.Lp1_j:
	cmp	r8, rsi         # j < nj?
	je	.Lp1_next_i
	mov	r9, 0           # k = 0
	pxor	xmm2, xmm2    # sum = 0.0
.Lp1_k:
	cmp	r9, rdx         # k < nk?
	je	.Lp1_store
	# A[i*nk + k] is at r12 + (rax*rdx + r9)*8
	# B[k*nj + j] is at r13 + (r9*rsi + r8)*8
	# Compute A index: (rax*rdx + r9)
	mov	r11, rax
	imul	r11, rdx
	add	r11, r9
	lea	r11, [r12 + r11*8]
	
	# Compute B index: (r9*rsi + r8)
	mov	r10, r9
	imul	r10, rsi
	add	r10, r8
	lea	r10, [r13 + r10*8]
	
	movsd	xmm3, [r11]    # xmm3 = A[i*nk+k]
	mulsd	xmm3, [r10]    # xmm3 = A*B
	mulsd	xmm3, xmm0     # xmm3 = alpha * A * B
	addsd	xmm2, xmm3     # sum += alpha * A * B
	inc	r9
	jmp	.Lp1_k
.Lp1_store:
	# Store xmm2 to tmp[i*nj + j]
	# tmp[i*nj+j] is at rbx + (rax*rsi + r8)*8
	mov	r11, rax
	imul	r11, rsi
	add	r11, r8
	lea	r11, [rbx + r11*8]
	movsd	[r11], xmm2
	inc	r8
	jmp	.Lp1_j
.Lp1_next_i:
	inc	rax
	jmp	.Lp1_i
.Lp1_done:

	# Phase 2: D = beta * D + tmp * C
	# for i in 0..ni-1:
	#   for j in 0..nl-1:
	#     D[i*nl+j] *= beta
	#     for k = 0..nj-1:
	#       D[i*nl+j] += tmp[i*nj+k] * C[k*nl+j]

	mov	rax, 0          # i = 0
.Lp2_i:
	cmp	rax, rdi        # i < ni?
	je	.Lp2_done
	mov	r8, 0           # j = 0
.Lp2_j:
	cmp	r8, rcx         # j < nl?
	je	.Lp2_next_i
	# D[i*nl+j] is at r15 + (rax*rcx + r8)*8
	mov	r11, rax
	imul	r11, rcx
	add	r11, r8
	lea	r11, [r15 + r11*8]
	# Load D and multiply by beta
	movsd	xmm2, [r11]    # xmm2 = D[i*nl+j]
	mulsd	xmm2, xmm1     # xmm2 *= beta
	# Inner loop over k (0..nj-1)
	mov	r9, 0
.Lp2_k:
	cmp	r9, rsi         # k < nj?
	je	.Lp2_store
	# tmp[i*nj+k] is at rbx + (rax*rsi + r9)*8
	mov	r10, rax
	imul	r10, rsi
	add	r10, r9
	lea	r10, [rbx + r10*8]
	
	# C[k*nl+j] is at r14 + (r9*rcx + r8)*8
	mov	r11, r9
	imul	r11, rcx
	add	r11, r8
	lea	r11, [r14 + r11*8]
	
	movsd	xmm3, [r10]    # xmm3 = tmp[i*nj+k]
	mulsd	xmm3, [r11]    # xmm3 *= C[k*nl+j]
	addsd	xmm2, xmm3     # sum += product
	inc	r9
	jmp	.Lp2_k
.Lp2_store:
	# Recompute D address: D[i*nl+j]
	mov	r11, rax
	imul	r11, rcx
	add	r11, r8
	lea	r11, [r15 + r11*8]
	movsd	[r11], xmm2
	inc	r8
	jmp	.Lp2_j
.Lp2_next_i:
	inc	rax
	jmp	.Lp2_i
.Lp2_done:

	# Epilogue
	add	rsp, 16
	pop	r10
	pop	r11
	pop	r15
	pop	r14
	pop	r13
	pop	r12
	pop	rbx
	leave
	ret

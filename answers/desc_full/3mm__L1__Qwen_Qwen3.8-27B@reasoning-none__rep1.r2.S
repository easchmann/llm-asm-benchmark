	.file	"mm3.S"
	.text
	.globl	mm3
	.type	mm3, @function
mm3:
	push	rbp
	push	rbx
	push	r12
	push	r13
	push	r14
	push	r15
	mov	rbp, rsp
	sub	rsp, 16

	# Arguments in registers:
	# rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
	# Pointers are on the stack (after the 6 pushes):
	# [rbp+16] = A, [rbp+24] = B, [rbp+32] = F, [rbp+40] = C, [rbp+48] = D, [rbp+56] = G

	# Save dimensions
	mov	r12, rdi			# r12 = ni
	mov	r13, rsi			# r13 = nj
	mov	r14, rdx			# r14 = nk
	mov	r15, rcx			# r15 = nl

	# Save pointers
	mov	rbx, r9			# rbx = E
	mov	r11, r8			# r11 = nm
	mov	rax, [rbp+16]		# rax = A
	mov	rcx, [rbp+24]		# rcx = B
	mov	rdx, [rbp+32]		# rdx = F
	mov	r8,  [rbp+40]		# r8 = C
	mov	r9,  [rbp+48]		# r9 = D
	mov	r10, [rbp+56]		# r10 = G

	# Part 1: E = A * B
	# E[i][j] = sum_k A[i][k] * B[k][j]
	# A is ni x nk, B is nk x nj, E is ni x nj
	mov	rsi, 0
.L_p1_i:
	cmp	rsi, r12
	je	.L_p1_i_done
	mov	rdi, 0
.L_p1_j:
	cmp	rdi, r13
	je	.L_p1_j_done
	vpxorpd	xmm0, xmm0, xmm0
	mov	r10, 0
.L_p1_k:
	cmp	r10, r14
	je	.L_p1_k_done
	# A[i*nk + k]
	mov	r11, rsi
	imul	r11, r14
	add	r11, r10
	shl	r11, 3
	add	r11, rax
	vmovsd	xmm1, [r11]
	# B[k*nj + j]
	mov	r11, r10
	imul	r11, r13
	add	r11, rdi
	shl	r11, 3
	add	r11, rcx
	vmovsd	xmm2, [r11]
	vmulsd	xmm1, xmm1, xmm2
	vaddsd	xmm0, xmm0, xmm1
	inc	r10
	jmp	.L_p1_k
.L_p1_k_done:
	# E[i*nj + j]
	mov	r11, rsi
	imul	r11, r13
	add	r11, rdi
	shl	r11, 3
	add	r11, rbx
	vmovsd	[r11], xmm0
	inc	rdi
	jmp	.L_p1_j
.L_p1_j_done:
	inc	rsi
	jmp	.L_p1_i
.L_p1_i_done:

	# Part 2: F = C * D
	# F[i][j] = sum_k C[i][k] * D[k][j]
	# C is nj x nm, D is nm x nl, F is nj x nl
	mov	rsi, 0
.L_p2_i:
	cmp	rsi, r13
	je	.L_p2_i_done
	mov	rdi, 0
.L_p2_j:
	cmp	rdi, r15
	je	.L_p2_j_done
	vpxorpd	xmm0, xmm0, xmm0
	mov	r10, 0
.L_p2_k:
	cmp	r10, r11
	je	.L_p2_k_done
	# C[i*nm + k]
	mov	r14, rsi
	imul	r14, r11
	add	r14, r10
	shl	r14, 3
	add	r14, r8
	vmovsd	xmm1, [r14]
	# D[k*nl + j]
	mov	r14, r10
	imul	r14, r15
	add	r14, rdi
	shl	r14, 3
	add	r14, r9
	vmovsd	xmm2, [r14]
	vmulsd	xmm1, xmm1, xmm2
	vaddsd	xmm0, xmm0, xmm1
	inc	r10
	jmp	.L_p2_k
.L_p2_k_done:
	# F[i*nl + j]
	mov	r14, rsi
	imul	r14, r15
	add	r14, rdi
	shl	r14, 3
	add	r14, rdx
	vmovsd	[r14], xmm0
	inc	rdi
	jmp	.L_p2_j
.L_p2_j_done:
	inc	rsi
	jmp	.L_p2_i
.L_p2_i_done:

	# Part 3: G = E * F
	# G[i][j] = sum_k E[i][k] * F[k][j]
	# E is ni x nj, F is nj x nl, G is ni x nl
	mov	rsi, 0
.L_p3_i:
	cmp	rsi, r12
	je	.L_p3_i_done
	mov	rdi, 0
.L_p3_j:
	cmp	rdi, r15
	je	.L_p3_j_done
	vpxorpd	xmm0, xmm0, xmm0
	mov	r10, 0
.L_p3_k:
	cmp	r10, r13
	je	.L_p3_k_done
	# E[i*nj + k]
	mov	r14, rsi
	imul	r14, r13
	add	r14, r10
	shl	r14, 3
	add	r14, rbx
	vmovsd	xmm1, [r14]
	# F[k*nl + j]
	mov	r14, r10
	imul	r14, r15
	add	r14, rdi
	shl	r14, 3
	add	r14, rdx
	vmovsd	xmm2, [r14]
	vmulsd	xmm1, xmm1, xmm2
	vaddsd	xmm0, xmm0, xmm1
	inc	r10
	jmp	.L_p3_k
.L_p3_k_done:
	# G[i*nl + j]
	mov	r14, rsi
	imul	r14, r15
	add	r14, rdi
	shl	r14, 3
	add	r14, r10
	vmovsd	[r14], xmm0
	inc	rdi
	jmp	.L_p3_j
.L_p3_j_done:
	inc	rsi
	jmp	.L_p3_i
.L_p3_i_done:

	# Epilogue
	leave
	pop	r15
	pop	r14
	pop	r13
	pop	r12
	pop	rbx
	pop	rbp
	ret

	.size	mm3, .-mm3
	.section	.note.GNU-stack,"",@progbits

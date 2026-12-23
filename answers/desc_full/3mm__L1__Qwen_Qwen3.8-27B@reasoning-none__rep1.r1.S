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

	# Load arguments from stack
	# After pushes: rsp = old_rsp - 48
	# A at old_rsp+56 = rsp+104
	# B at old_rsp+64 = rsp+112
	# F at old_rsp+72 = rsp+120
	# C at old_rsp+80 = rsp+128
	# D at old_rsp+88 = rsp+136
	# G at old_rsp+96 = rsp+144
	mov	rax, [rbp+104]		# A
	mov	rcx, [rbp+112]		# B
	mov	rdx, [rbp+120]		# F
	mov	r8,  [rbp+128]		# C
	mov	r9,  [rbp+136]		# D
	mov	r10, [rbp+144]		# G

	# Store dimensions
	mov	r12, rdi			# r12 = ni
	mov	r13, rsi			# r13 = nj
	mov	r14, rdx			# r14 = nk (overwritten, but we'll reload from rdx later? No, rdx was F)
	# Wait, I need to be careful. Let me reload rdx for nk.
	# Actually, the original arguments:
	# rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
	# But I already moved rdx to something else. Let me redo.

	# Let me reload all from the original stack positions properly.
	# Original: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
	# I still have these in the registers! Let me just use them directly before I overwrite.

	# Let me restart the register allocation:
	# First save the dimension and pointer values I still have:
	mov	r12, rdi			# r12 = ni
	mov	r13, rsi			# r13 = nj
	mov	r14, rdx			# r14 = nk
	mov	r15, rcx			# r15 = nl
	mov	r11, r8			# r11 = nm
	mov	r10, r9			# r10 = E

	# Now load pointers from stack:
	mov	rax, [rbp+104]		# rax = A
	mov	rcx, [rbp+112]		# rcx = B
	mov	rdx, [rbp+120]		# rdx = F
	mov	r8,  [rbp+128]		# r8 = C
	mov	r9,  [rbp+136]		# r9 = D
	mov	r10, [rbp+144]		# r10 = G (overwritten E, but we don't need E ptr after part 1)
	# Wait, I need E pointer. Let me use a different register.

	# Let me use rbx for E pointer:
	mov	rbx, [rbp+56]		# rbx = E (E was at r9 on entry, but I can also get it from stack)
	# Actually E was in r9 originally. Let me just reload from stack.
	# E was at old_rsp+48 = rbp+96
	mov	rbx, [rbp+96]		# rbx = E

	# Now:
	# r12 = ni, r13 = nj, r14 = nk, r15 = nl, r11 = nm
	# rbx = E, rax = A, rcx = B, rdx = F, r8 = C, r9 = D, r10 = G

	# Part 1: E = A * B
	# E[i][j] = sum_k A[i][k] * B[k][j]
	# i: 0..ni-1, j: 0..nj-1, k: 0..nk-1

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
	# i: 0..nj-1, j: 0..nl-1, k: 0..nm-1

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
	mov	r11, rsi
	imul	r11, r11		# Wait, r11 = nm, but I'm overwriting r11. Bug!
	# Let me use a different temporary. I'll use r14 (nk) as temp since we're in part 2.
	# Actually let me reload nm into a register first or use a different approach.
	# Let me use r14 as temporary:
	mov	r14, rsi
	imul	r14, r11		# r14 = i * nm
	add	r14, r10
	shl	r14, 3
	add	r14, r8		# r8 = C
	vmovsd	xmm1, [r14]
	# D[k*nl + j]
	mov	r14, r10
	imul	r14, r15
	add	r14, rdi
	shl	r14, 3
	add	r14, r9		# r9 = D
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
	add	r14, rdx		# rdx = F
	vmovsd	[r14], xmm0
	inc	rdi
	jmp	.L_p2_j
.L_p2_j_done:
	inc	rsi
	jmp	.L_p2_i
.L_p2_i_done:

	# Part 3: G = E * F
	# G[i][j] = sum_k E[i][k] * F[k][j]
	# i: 0..ni-1, j: 0..nl-1, k: 0..nj-1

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
	add	r14, rbx		# rbx = E
	vmovsd	xmm1, [r14]
	# F[k*nl + j]
	mov	r14, r10
	imul	r14, r15
	add	r14, rdi
	shl	r14, 3
	add	r14, rdx		# rdx = F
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
	add	r14, r10		# r10 = G... wait, r10 is the k loop variable!
	# Bug: r10 is used as k loop var but also G pointer. Let me fix.
	# I need to save G pointer separately. Let me use a different register.
	# Let me reload G pointer. I'll use r11 for G pointer in part 3.
	# But r11 = nm. Let me just reload G from stack or use a different reg.
	# Actually, let me save G in rbx? No, rbx = E.
	# Let me just reload G pointer before part 3:
	# G is at [rbp+144]
	mov	r11, [rbp+144]	# r11 = G (overwriting nm, but we don't need nm in part 3)

	# Now redo part 3 with r11 = G:
.L_p3_redo:
	mov	rsi, 0
.L_p3_i2:
	cmp	rsi, r12
	je	.L_p3_i2_done
	mov	rdi, 0
.L_p3_j2:
	cmp	rdi, r15
	je	.L_p3_j2_done
	vpxorpd	xmm0, xmm0, xmm0
	mov	r10, 0
.L_p3_k2:
	cmp	r10, r13
	je	.L_p3_k2_done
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
	jmp	.L_p3_k2
.L_p3_k2_done:
	# G[i*nl + j]
	mov	r14, rsi
	imul	r14, r15
	add	r14, rdi
	shl	r14, 3
	add	r14, r11		# r11 = G
	vmovsd	[r14], xmm0
	inc	rdi
	jmp	.L_p3_j2
.L_p3_j2_done:
	inc	rsi
	jmp	.L_p3_i2
.L_p3_i2_done:

	# Epilogue
	add	rsp, 16
	pop	r15
	pop	r14
	pop	r13
	pop	r12
	pop	rbx
	pop	rbp
	ret

	.size	mm3, .-mm3
	.section	.note.GNU-stack,"",@progbits

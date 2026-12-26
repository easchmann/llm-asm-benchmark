	.text
	.globl mm3
	.type mm3, @function

mm3:
	push   rbp
	mov    rbp, rsp
	sub    rsp, 48

	# Save callee-saved registers
	push   rbx
	push   r12
	push   r13
	push   r14
	push   r15

	# Load scalar arguments into callee-saved registers
	mov    rbx, rdi       # ni
	mov    r12, rsi       # nj
	mov    r13, rdx       # nk
	mov    r14, rcx       # nl
	mov    r15, r8        # nm

	# Load pointer arguments
	mov    r10, r9        # E
	mov    r11, [rbp+16]  # A
	mov    r9,  [rbp+24]  # B
	mov    rdi, [rbp+32]  # F
	mov    rsi, [rbp+40]  # C
	mov    rdx, [rbp+48]  # D
	mov    r8,  [rbp+56]  # G

	# ==========================================
	# Phase 1: E = A * B
	# E[i][j] = sum_k A[i][k] * B[k][j]
	# ==========================================
	mov    rax, 0           # i
.Lp1_i:
	cmp    rax, rbx
	jge    .Lp1_done_i

	# Calculate A row pointer
	mov    rcx, rax
	imul   rcx, r13         # i * nk
	shl    rcx, 3           # i * nk * 8
	lea    r13, [r11 + rcx] # r13 = A + i*nk*8 (A row ptr) - using r13 temporarily, will restore later? No, r13 is nk. Let's use r14 for pointer.
	# Wait, r13 is nk. We can't overwrite it. Let's use r14? r14 is nl.
	# We need more registers. Let's use the stack or be more careful.
	# Actually, we can just calculate offsets with imul/shl and use base pointers r11 (A), r9 (B), r10 (E).
	
	# A row pointer: A + i*nk*8
	mov    rcx, rax
	imul   rcx, r13         # i * nk
	shl    rcx, 3
	lea    r14, [r11 + rcx] # r14 = A_row_ptr (temporary)
	
	# E row pointer: E + i*nj*8
	mov    rcx, rax
	imul   rcx, r12         # i * nj
	shl    rcx, 3
	lea    r15, [r10 + rcx] # r15 = E_row_ptr (temporary)

	# j loop
	mov    rcx, 0           # j
.Lp1_j:
	cmp    rcx, r12
	jge    .Lp1_done_j

	# k loop
	mov    r8, 0            # k
	vxorpd xmm0, xmm0, xmm0 # acc = 0.0
.Lp1_k:
	cmp    r8, r13
	jge    .Lp1_done_k

	# A[i][k]
	mov    rax, r8
	shl    rax, 3
	movsd  xmm1, [r14 + rax]

	# B[k][j]
	# Offset = k * nj * 8 + j * 8
	mov    rax, r8
	imul   rax, r12         # k * nj
	shl    rax, 3           # k * nj * 8
	lea    rax, [rax + rcx*8] # + j * 8
	movsd  xmm2, [r9 + rax]

	mulpd  xmm1, xmm1, xmm2
	addpd  xmm0, xmm0, xmm1

	inc    r8
	jmp    .Lp1_k
.Lp1_done_k:

	# Store E[i][j]
	movsd  [r15 + rcx*8], xmm0

	inc    rcx
	jmp    .Lp1_j
.Lp1_done_j:

	inc    rax
	jmp    .Lp1_i
.Lp1_done_i:

	# ==========================================
	# Phase 2: F = C * D
	# F[i][j] = sum_k C[i][k] * D[k][j]
	# C is nj x nm, D is nm x nl, F is nj x nl
	# ==========================================
	# Pointers: rsi = C, rdx = D, rdi = F
	mov    rax, 0           # i (row of F/C)
.Lp2_i:
	cmp    rax, r12         # rows = nj
	jge    .Lp2_done_i

	# C row ptr: C + i * nm * 8
	mov    rcx, rax
	imul   rcx, r15         # i * nm
	shl    rcx, 3
	lea    r8, [rsi + rcx]  # r8 = C_row_ptr

	# F row ptr: F + i * nl * 8
	mov    rcx, rax
	imul   rcx, r14         # i * nl
	shl    rcx, 3
	lea    r9, [rdi + rcx]  # r9 = F_row_ptr

	mov    rcx, 0           # j (col of F/D)
.Lp2_j:
	cmp    rcx, r14         # cols = nl
	jge    .Lp2_done_j

	mov    r11, 0           # k
	vxorpd xmm0, xmm0, xmm0
.Lp2_k:
	cmp    r11, r15         # k < nm
	jge    .Lp2_done_k

	# C[i][k]
	mov    rax, r11
	shl    rax, 3
	movsd  xmm1, [r8 + rax]

	# D[k][j]
	# Offset = k * nl * 8 + j * 8
	mov    rax, r11
	imul   rax, r14         # k * nl
	shl    rax, 3
	lea    rax, [rax + rcx*8] # + j * 8
	movsd  xmm2, [rdx + rax]

	mulpd  xmm1, xmm1, xmm2
	addpd  xmm0, xmm0, xmm1

	inc    r11
	jmp    .Lp2_k
.Lp2_done_k:

	movsd  [r9 + rcx*8], xmm0

	inc    rcx
	jmp    .Lp2_j
.Lp2_done_j:

	inc    rax
	jmp    .Lp2_i
.Lp2_done_i:

	# ==========================================
	# Phase 3: G = E * F
	# G[i][j] = sum_k E[i][k] * F[k][j]
	# E is ni x nj, F is nj x nl, G is ni x nl
	# ==========================================
	# Pointers: r10 = E, rdi = F, r8 = G
	# Note: r8 was G, but we used it as C_row_ptr in Phase 2. It's caller saved, so it's fine to reuse, but we need G's address again.
	# We saved G in r8 initially, but clobbered it. We need to reload G from stack? No, we loaded it into r8 at start.
	# But in Phase 2, we used r8 as C_row_ptr. So r8 no longer holds G.
	# We need to reload G. It's at [rbp+56].
	mov    r8, [rbp+56]     # Reload G

	mov    rax, 0           # i
.Lp3_i:
	cmp    rax, rbx         # rows = ni
	jge    .Lp3_done_i

	# E row ptr: E + i * nj * 8
	mov    rcx, rax
	imul   rcx, r12
	shl    rcx, 3
	lea    r11, [r10 + rcx] # r11 = E_row_ptr

	# G row ptr: G + i * nl * 8
	mov    rcx, rax
	imul   rcx, r14
	shl    rcx, 3
	lea    r9, [r8 + rcx]   # r9 = G_row_ptr

	mov    rcx, 0           # j
.Lp3_j:
	cmp    rcx, r14         # cols = nl
	jge    .Lp3_done_j

	mov    r13, 0           # k
	vxorpd xmm0, xmm0, xmm0
.Lp3_k:
	cmp    r13, r12         # k < nj
	jge    .Lp3_done_k

	# E[i][k]
	mov    rax, r13
	shl    rax, 3
	movsd  xmm1, [r11 + rax]

	# F[k][j]
	# Offset = k * nl * 8 + j * 8
	mov    rax, r13
	imul   rax, r14
	shl    rax, 3
	lea    rax, [rax + rcx*8]
	movsd  xmm2, [rdi + rax]

	mulpd  xmm1, xmm1, xmm2
	addpd  xmm0, xmm0, xmm1

	inc    r13
	jmp    .Lp3_k
.Lp3_done_k:

	movsd  [r9 + rcx*8], xmm0

	inc    rcx
	jmp    .Lp3_j
.Lp3_done_j:

	inc    rax
	jmp    .Lp3_i
.Lp3_done_i:

	# Epilogue
	pop    r15
	pop    r14
	pop    r13
	pop    r12
	pop    rbx
	leave
	ret

	.size mm3, .-mm3
	.section .note.GNU-stack, "", @progbits

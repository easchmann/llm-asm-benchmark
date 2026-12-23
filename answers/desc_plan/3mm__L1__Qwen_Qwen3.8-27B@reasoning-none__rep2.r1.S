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

	# Pre-compute row strides in bytes
	mov    rax, r13
	lea    rax, [rax + rax*7]   # rax = nk * 8
	mov    rdx, rax             # save nk*8 (will overwrite rdx later)
	
	mov    rcx, r12
	lea    rcx, [rcx + rcx*7]   # rcx = nj * 8
	mov    r11, rcx             # save nj*8 (r11 was A, but we'll reload A)
	
	# We need to keep A, B, C, D, E, F, G pointers.
	# Current state:
	# rbx = ni, r12 = nj, r13 = nk, r14 = nl, r15 = nm
	# r10 = E, r11 = nj*8 (oops, clobbered A), r9 = B, rdi = F, rsi = C, rdx = D, r8 = G
	# Let's reload A and fix pointers properly.
	
	# Correct pointer mapping:
	# r10: E
	# r9:  B
	# rdi: F
	# rsi: C
	# rdx: D
	# r8:  G
	# We need A. Reload it.
	mov    r11, [rbp+16]  # A

	# Let's define dedicated registers for base pointers to avoid clobbering:
	# r10 = E
	# r11 = A
	# r9  = B
	# rdi = F
	# rsi = C
	# rdx = D
	# r8  = G
	
	# Strides:
	# stride_A = nk * 8
	# stride_B = nj * 8
	# stride_C = nm * 8
	# stride_D = nl * 8
	# stride_E = nj * 8
	# stride_F = nl * 8
	# stride_G = nl * 8

	# We will calculate offsets on the fly or use lea.
	
	# ==========================================
	# Phase 1: E = A * B
	# E[i][j] = sum_k A[i][k] * B[k][j]
	# ==========================================
	mov    rax, 0           # i
.Lp1_i:
	cmp    rax, rbx
	jge    .Lp1_done_i

	# Calculate A row pointer and E row pointer
	mov    rcx, rax
	imul   rcx, r13         # i * nk
	shl    rcx, 3           # i * nk * 8
	lea    rdx, [r11 + rcx] # rdx = A + i*nk*8 (A row ptr)
	
	mov    rcx, rax
	imul   rcx, r12         # i * nj
	shl    rcx, 3           # i * nj * 8
	lea    rsi, [r10 + rcx] # rsi = E + i*nj*8 (E row ptr)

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
	mov    rdx_tmp, rdx     # Use a temp? No, rdx is A row ptr.
	# Offset = k * 8
	mov    rax, r8
	shl    rax, 3
	movsd  xmm1, [rdx + rax]

	# B[k][j]
	# Offset = k * nj * 8 + j * 8
	mov    rax, r8
	imul   rax, r12         # k * nj
	shl    rax, 3           # k * nj * 8
	mov    rcx_tmp, rcx     # j
	shl    rcx_tmp, 3       # j * 8
	lea    rax, [rax + rcx_tmp]
	movsd  xmm2, [r9 + rax]

	mulpd  xmm1, xmm1, xmm2
	addpd  xmm0, xmm0, xmm1

	inc    r8
	jmp    .Lp1_k
.Lp1_done_k:

	# Store E[i][j]
	mov    rax, rcx
	shl    rax, 3
	movsd  [rsi + rax], xmm0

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
	# rsi = C, rdx = D, rdi = F
	mov    rax, 0           # i (row of F/C)
.Lp2_i:
	cmp    rax, r12         # rows = nj
	jge    .Lp2_done_i

	# C row ptr: C + i * nm * 8
	mov    rcx, rax
	imul   rcx, r15         # i * nm
	shl    rcx, 3
	lea    r8, [rsi + rcx]  # r8 = C row ptr

	# F row ptr: F + i * nl * 8
	mov    rcx, rax
	imul   rcx, r14         # i * nl
	shl    rcx, 3
	lea    r10, [rdi + rcx] # r10 = F row ptr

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
	mov    rcx_tmp, rcx
	shl    rcx_tmp, 3
	lea    rax, [rax + rcx_tmp]
	movsd  xmm2, [rdx + rax]

	mulpd  xmm1, xmm1, xmm2
	addpd  xmm0, xmm0, xmm1

	inc    r11
	jmp    .Lp2_k
.Lp2_done_k:

	mov    rax, rcx
	shl    rax, 3
	movsd  [r10 + rax], xmm0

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
	# r10 = E, rdi = F, r8 = G
	mov    rax, 0           # i
.Lp3_i:
	cmp    rax, rbx         # rows = ni
	jge    .Lp3_done_i

	# E row ptr: E + i * nj * 8
	mov    rcx, rax
	imul   rcx, r12
	shl    rcx, 3
	lea    r11, [r10 + rcx] # r11 = E row ptr

	# G row ptr: G + i * nl * 8
	mov    rcx, rax
	imul   rcx, r14
	shl    rcx, 3
	lea    r9, [r8 + rcx]   # r9 = G row ptr

	mov    rcx, 0           # j
.Lp3_j:
	cmp    rcx, r14         # cols = nl
	jge    .Lp3_done_j

	mov    r8, 0            # k
	vxorpd xmm0, xmm0, xmm0
.Lp3_k:
	cmp    r8, r12          # k < nj
	jge    .Lp3_done_k

	# E[i][k]
	mov    rax, r8
	shl    rax, 3
	movsd  xmm1, [r11 + rax]

	# F[k][j]
	# Offset = k * nl * 8 + j * 8
	mov    rax, r8
	imul   rax, r14
	shl    rax, 3
	mov    rcx_tmp, rcx
	shl    rcx_tmp, 3
	lea    rax, [rax + rcx_tmp]
	movsd  xmm2, [rdi + rax]

	mulpd  xmm1, xmm1, xmm2
	addpd  xmm0, xmm0, xmm1

	inc    r8
	jmp    .Lp3_k
.Lp3_done_k:

	mov    rax, rcx
	shl    rax, 3
	movsd  [r9 + rax], xmm0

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

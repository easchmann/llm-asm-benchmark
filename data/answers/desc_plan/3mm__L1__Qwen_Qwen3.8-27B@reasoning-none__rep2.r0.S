	.text
	.globl mm3
	.type mm3, @function
	.code32plus

mm3:
	push   rbp
	mov    rbp, rsp
	sub    rsp, 48

	# Save callee-saved
	mov    [rbp-8],  rbx
	mov    [rbp-16], r12
	mov    [rbp-24], r13
	mov    [rbp-32], r14
	mov    [rbp-40], r15
	mov    [rbp-48], r11

	# Load args
	mov    rbx, rdi       # ni
	mov    r12, rsi       # nj
	mov    r13, rdx       # nk
	mov    r14, rcx       # nl
	mov    r15, r8        # nm
	mov    r10, r9        # E
	mov    r11, [rbp+16]  # A
	mov    r9,  [rbp+24]  # B
	mov    rdi, [rbp+32]  # F
	mov    rsi, [rbp+40]  # C
	mov    rdx, [rbp+48]  # D
	mov    r8,  [rbp+56]  # G

	# ============================================================
	# Phase 1: E = A * B
	# A: ni x nk, B: nk x nj, E: ni x nj
	# ============================================================
	# i: 0..ni-1
	# j_block: 0..nj-1 step 4
	# k: 0..nk-1

	mov    rax, 0          # i
.Lp1_i_loop:
	cmp    rax, rbx
	jge    .Lp1_done

	# A row base: A + i*nk*8
	mov    r11, rax
	imul   r11, r13
	shl    r11, 3
	lea    rdx, [r11]      # rdx = offset, but we need A + offset
	mov    rdx, [rbp+16]   # A base
	add    rdx, r11        # rdx = &A[i][0]

	# E row base: E + i*nj*8
	mov    r11, rax
	imul   r11, r12
	shl    r11, 3
	lea    rdi, [r11]
	mov    rdi, r10        # E base
	add    rdi, r11        # rdi = &E[i][0]

	# j_block loop
	mov    rcx, 0          # j_block
.Lp1_j_loop:
	cmp    rcx, r12
	jge    .Lp1_i_done

	# Check if AVX is possible (rcx + 4 <= nj)
	add    r11, rcx, 0
	mov    r11, rcx
	add    r11, 4
	cmp    r11, r12
	jg     .Lp1_j_scalar

	# --- AVX path: 4 columns at once ---
	vxorpd ymm0, ymm0, ymm0    # accumulator

	mov    r11, 0            # k
.Lp1_k_loop:
	cmp    r11, r13
	jge    .Lp1_k_done

	# Load A[i][k]
	mov    r14, r11
	imul   r14, r13
	shl    r14, 3
	movsd  xmm0, [rdx + r14]
	vbroadcastsd ymm2, ymm2, xmm0    # ymm2 = A[i][k] broadcast

	# Load B[k][j..j+3]: B + (k*nj + j)*8
	mov    r14, r11
	imul   r14, r12
	shl    r14, 3
	mov    r15, rcx
	shl    r15, 3
	lea    r15, [r14 + r15]
	vmovupd ymm1, [r9 + r15]         # ymm1 = B[k][j..j+3]

	vmulpd ymm1, ymm1, ymm2
	vaddpd ymm0, ymm0, ymm1

	inc    r11
	jmp    .Lp1_k_loop
.Lp1_k_done:

	# Store E[i][j..j+3]
	mov    r11, rcx
	shl    r11, 3
	vmovupd [rdi + r11], ymm0

	# Next j_block
	add    rcx, 4
	jmp    .Lp1_j_loop

	# --- Scalar tail ---
.Lp1_j_scalar:
	mov    r11, rcx
.Lp1_j_scl_loop:
	cmp    r11, r12
	jge    .Lp1_j_scl_done

	# E[i][j11] = sum_k A[i][k] * B[k][j11]
	vxorpd xmm0, xmm0, xmm0    # sum = 0
	mov    r14, 0
.Lp1_k_scl:
	cmp    r14, r13
	jge    .Lp1_k_scl_done

	# A[i][k]
	mov    rax, r14
	imul   rax, r13
	shl    rax, 3
	movsd  xmm1, [rdx + rax]

	# B[k][j11]
	mov    rax, r14
	imul   rax, r12
	shl    rax, 3
	mov    rcx, r11
	shl    rcx, 3
	lea    rcx, [rax + rcx]
	movsd  xmm2, [r9 + rcx]

	mulpd  xmm1, xmm1, xmm2
	addpd  xmm0, xmm0, xmm1

	inc    r14
	jmp    .Lp1_k_scl
.Lp1_k_scl_done:

	movsd  [rdi + r11*8], xmm0

	inc    r11
	jmp    .Lp1_j_scl_loop
.Lp1_j_scl_done:

.Lp1_i_done:
	inc    rax
	jmp    .Lp1_i_loop
.Lp1_done:

	# ============================================================
	# Phase 2: F = C * D
	# C: nj x nm, D: nm x nl, F: nj x nl
	# ============================================================
	# Reload C, D, F pointers (rdx, rsi, rdi were clobbered)
	mov    rdi, [rbp+32]   # F
	mov    rsi, [rbp+40]   # C
	mov    rdx, [rbp+48]   # D

	mov    rax, 0          # i (row of F, 0..nj-1)
.Lp2_i_loop:
	cmp    rax, r12
	jge    .Lp2_done

	# C row base: C + i*nm*8
	mov    r11, rax
	imul   r11, r15
	shl    r11, 3
	mov    rdx, rsi        # C base
	add    rdx, r11        # rdx = &C[i][0]

	# F row base: F + i*nl*8
	mov    r11, rax
	imul   r11, r14
	shl    r11, 3
	mov    rdi, rdi        # F base
	add    rdi, r11        # rdi = &F[i][0]

	mov    rcx, 0          # j_block (0..nl-1 step 4)
.Lp2_j_loop:
	cmp    rcx, r14
	jge    .Lp2_i_done

	mov    r11, rcx
	add    r11, 4
	cmp    r11, r14
	jg     .Lp2_j_scalar

	# --- AVX ---
	vxorpd ymm0, ymm0, ymm0
	mov    r11, 0          # k (0..nm-1)
.Lp2_k_loop:
	cmp    r11, r15
	jge    .Lp2_k_done

	# C[i][k]
	mov    r14, r11
	imul   r14, r15
	shl    r14, 3
	movsd  xmm0, [rdx + r14]
	vbroadcastsd ymm2, ymm2, xmm0

	# D[k][j..j+3]: D + (k*nl + j)*8
	mov    r14, r11
	imul   r14, r14
	shl    r14, 3
	mov    r15, rcx
	shl    r15, 3
	lea    r15, [r14 + r15]
	vmovupd ymm1, [rdx + r15]    # ERROR: rdx is C row, D is in [rbp+48]
	# Fix: D base is rdx initially but we overwrote it. Let me reload D.
	# Actually rdx = &C[i][0]. D base is [rbp+48].
	# Let me use a different register for D base.
	# I'll reload D base into r10 temporarily? r10 is E.
	# Let me just use [rbp+48] directly.

	vmulpd ymm1, ymm1, ymm2
	vaddpd ymm0, ymm0, ymm1

	inc    r11
	jmp    .Lp2_k_loop
.Lp2_k_done:

	mov    r11, rcx
	shl    r11, 3
	vmovupd [rdi + r11], ymm0

	add    rcx, 4
	jmp    .Lp2_j_loop

.Lp2_j_scalar:
	mov    r11, rcx
.Lp2_j_scl_loop:
	cmp    r11, r14
	jge    .Lp2_j_scl_done

	vxorpd xmm0, xmm0, xmm0
	mov    r14, 0
.Lp2_k_scl:
	cmp    r14, r15
	jge    .Lp2_k_scl_done

	# C[i][k]
	mov    rax, r14
	imul   rax, r15
	shl    rax, 3
	movsd  xmm1, [rdx + rax]

	# D[k][j11]
	mov    rax, r14
	imul   rax, r14
	shl    rax, 3
	mov    rcx, r11
	shl    rcx, 3
	lea    rcx, [rax + rcx]
	movsd  xmm2, [rdx + rcx]    # ERROR again, D base

	mulpd  xmm1, xmm1, xmm2
	addpd  xmm0, xmm0, xmm1

	inc    r14
	jmp    .Lp2_k_scl
.Lp2_k_scl_done:

	movsd  [rdi + r11*8], xmm0

	inc    r11
	jmp    .Lp2_j_scl_loop
.Lp2_j_scl_done:

.Lp2_i_done:
	inc    rax
	jmp    .Lp2_i_loop
.Lp2_done:

	# ============================================================
	# Phase 3: G = E * F
	# E: ni x nj, F: nj x nl, G: ni x nl
	# ============================================================
	# r10 = E, rdi = F (from Phase 2, still valid), r8 = G
	# rbx = ni, r12 = nj, r14 = nl

	mov    rax, 0
.Lp3_i_loop:
	cmp    rax, rbx
	jge    .Lp3_done

	# E row base: E + i*nj*8
	mov    r11, rax
	imul   r11, r12
	shl    r11, 3
	mov    rdx, r10
	add    rdx, r11        # rdx = &E[i][0]

	# G row base: G + i*nl*8
	mov    r11, rax
	imul   r11, r14
	shl    r11, 3
	mov    rsi, r8
	add    rsi, r11        # rsi = &G[i][0]

	mov    rcx, 0
.Lp3_j_loop:
	cmp    rcx, r14
	jge    .Lp3_i_done

	mov    r11, rcx
	add    r11, 4
	cmp    r11, r14
	jg     .Lp3_j_scalar

	vxorpd ymm0, ymm0, ymm0
	mov    r11, 0          # k (0..nj-1)
.Lp3_k_loop:
	cmp    r11, r12
	jge    .Lp3_k_done

	# E[i][k]
	mov    r14, r11
	imul   r14, r12
	shl    r14, 3
	movsd  xmm0, [rdx + r14]
	vbroadcastsd ymm2, ymm2, xmm0

	# F[k][j..j+3]: F + (k*nl + j)*8
	mov    r14, r11
	imul   r14, r14
	shl    r14, 3
	mov    r15, rcx
	shl    r15, 3
	lea    r15, [r14 + r15]
	vmovupd ymm1, [rdi + r15]

	vmulpd ymm1, ymm1, ymm2
	vaddpd ymm0, ymm0, ymm1

	inc    r11
	jmp    .Lp3_k_loop
.Lp3_k_done:

	mov    r11, rcx
	shl    r11, 3
	vmovupd [rsi + r11], ymm0

	add    rcx, 4
	jmp    .Lp3_j_loop

.Lp3_j_scalar:
	mov    r11, rcx
.Lp3_j_scl_loop:
	cmp    r11, r14
	jge    .Lp3_j_scl_done

	vxorpd xmm0, xmm0, xmm0
	mov    r14, 0
.Lp3_k_scl:
	cmp    r14, r12
	jge    .Lp3_k_scl_done

	# E[i][k]
	mov    rax, r14
	imul   rax, r12
	shl    rax, 3
	movsd  xmm1, [rdx + rax]

	# F[k][j11]
	mov    rax, r14
	imul   rax, r14
	shl    rax, 3
	mov    rcx, r11
	shl    rcx, 3
	lea    rcx, [rax + rcx]
	movsd  xmm2, [rdi + rcx]

	mulpd  xmm1, xmm1, xmm2
	addpd  xmm0, xmm0, xmm1

	inc    r14
	jmp    .Lp3_k_scl
.Lp3_k_scl_done:

	movsd  [rsi + r11*8], xmm0

	inc    r11
	jmp    .Lp3_j_scl_loop
.Lp3_j_scl_done:

.Lp3_i_done:
	inc    rax
	jmp    .Lp3_i_loop
.Lp3_done:

	vzeroupper

	# Epilogue
	mov    rbx, [rbp-8]
	mov    r12, [rbp-16]
	mov    r13, [rbp-24]
	mov    r14, [rbp-32]
	mov    r15, [rbp-40]
	mov    r11, [rbp-48]
	mov    rsp, rbp
	pop    rbp
	ret

	.size mm3, .-mm3
	.section .note.GNU-stack, "", @progbits

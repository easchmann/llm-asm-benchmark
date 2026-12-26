	.text
	.globl mm3
	.type mm3, @function

# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# System V AMD64 calling convention:
#   %rdi = ni
#   %rsi = nj
#   %rdx = nk
#   %rcx = nl
#   %r8  = nm
#   %r9  = E
#   [rsp+0]  = A
#   [rsp+8]  = B
#   [rsp+16] = F
#   [rsp+24] = C
#   [rsp+32] = D
#   [rsp+40] = G
#
# G = (A * B) * (C * D)
# E = A * B   (scratch)
# F = C * D   (scratch)
# G = E * F

mm3:
	push %rbp
	mov  %rsp, %rbp
	sub  $128, %rsp

	# Save callee-saved registers we'll use
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15

	# Local variables (below rbp):
	# [rbp-8]  = ni
	# [rbp-16] = nj
	# [rbp-24] = nk
	# [rbp-32] = nl
	# [rbp-40] = nm
	# [rbp-48] = E
	# [rbp-56] = A
	# [rbp-64] = B
	# [rbp-72] = F
	# [rbp-80] = C
	# [rbp-88] = D
	# [rbp-96] = G

	mov  %rdi, [rbp-8]     # ni
	mov  %rsi, [rbp-16]    # nj
	mov  %rdx, [rbp-24]    # nk
	mov  %rcx, [rbp-32]    # nl
	mov  %r8,  [rbp-40]    # nm

	# Pointers: at entry, [rsp+0]=A etc., but rsp has changed.
	# After push rbp: rbp+0 = return addr, rbp+8 = A, rbp+16 = B, rbp+24 = F, rbp+32 = C, rbp+40 = D, rbp+48 = G
	# After sub 128: same offsets from rbp
	# After 5 pushes: same offsets from rbp
	mov  %r9,  [rbp-48]    # E
	mov  [rbp+8],  [rbp-56]  # A
	mov  [rbp+16], [rbp-64]  # B
	mov  [rbp+24], [rbp-72]  # F
	mov  [rbp+32], [rbp-80]  # C
	mov  [rbp+40], [rbp-88]  # D
	mov  [rbp+48], [rbp-96]  # G

	# ============================================================
	# Phase 1: E = A * B
	# A: ni x nk, B: nk x nj, E: ni x nj
	# ============================================================

	mov  [rbp-8],  %rax     # rax = ni
	mov  [rbp-16], %rcx     # rcx = nj
	mov  [rbp-24], %rdx     # rdx = nk
	mov  [rbp-56], %rsi     # rsi = A
	mov  [rbp-64], %rdi     # rdi = B
	mov  [rbp-48], %r8      # r8  = E

	mov  %rdx, %r11         # r11 = nk (inner loop count)
	mov  %rcx, %r12         # r12 = nj (mid loop count)

	mov  $0, %r13           # i = 0
	mov  %rax, %r14         # r14 = ni

.L_E_outer:
	cmp  %r14, %r13
	jge  .L_E_outer_done

	# rax = &A[i][0] = A + i * nk * 8
	mov  %r13, %rax
	mov  %rdx, %rcx
	imul %rcx, %rax         # rax = i * nk
	shl  $3, %rax
	add  %rsi, %rax         # rax = &A[i][0]
	mov  %rax, %rbx         # rbx = A_row_ptr

	mov  $0, %r15           # j = 0
	mov  %r12, %r14         # r14 = nj

.L_E_mid:
	cmp  %r14, %r15
	jge  .L_E_mid_done

	# sum = 0
	vxorpd %xmm0, %xmm0

	# A_ptr = &A[i][k] starts at rbx
	mov  %rbx, %rax         # rax = A_ptr

	# B_ptr = &B[0][j] = B + j * 8
	mov  %r15, %rcx
	shl  $3, %rcx
	add  %rdi, %rcx         # rcx = &B[0][j]
	mov  %rcx, %rdx         # rdx = B_ptr (we'll use rdx for B_col_ptr)

	# Save B row stride: nj * 8
	mov  %r12, %rcx
	shl  $3, %rcx
	mov  %rcx, %r9          # r9 = nj * 8 (B row stride in bytes)

	mov  $0, %rcx           # k = 0
	mov  %r11, %r14         # r14 = nk

.L_E_inner:
	cmp  %r14, %rcx
	jge  .L_E_inner_done

	movsd (%rax), %xmm1     # xmm1 = A[i][k]
	mulsd (%rdx), %xmm1     # xmm1 *= B[k][j]
	addsd %xmm1, %xmm0      # sum += ...
	add  $8, %rax           # A_ptr += 8
	add  %r9, %rdx          # B_ptr += nj * 8
	inc  %rcx
	jmp  .L_E_inner

.L_E_inner_done:
	# Store E[i][j] = sum
	# &E[i][j] = E + (i*nj + j) * 8
	mov  %r13, %rax
	mov  %r12, %rcx
	imul %rcx, %rax         # rax = i * nj
	add  %r15, %rax         # rax = i*nj + j
	shl  $3, %rax
	add  %r8, %rax          # rax = &E[i][j]
	movsd %xmm0, (%rax)

	inc  %r15
	jmp  .L_E_mid

.L_E_mid_done:
	inc  %r13
	jmp  .L_E_outer

.L_E_outer_done:

	# ============================================================
	# Phase 2: F = C * D
	# C: nj x nm, D: nm x nl, F: nj x nl
	# ============================================================

	mov  [rbp-16], %rax     # rax = nj
	mov  [rbp-40], %rcx     # rcx = nm
	mov  [rbp-32], %rdx     # rdx = nl
	mov  [rbp-80], %rsi     # rsi = C
	mov  [rbp-88], %rdi     # rdi = D
	mov  [rbp-72], %r8      # r8  = F

	mov  %rcx, %r11         # r11 = nm (inner loop count)
	mov  %rdx, %r12         # r12 = nl (mid loop count)

	mov  $0, %r13           # i = 0
	mov  %rax, %r14         # r14 = nj

.L_F_outer:
	cmp  %r14, %r13
	jge  .L_F_outer_done

	# &C[i][0] = C + i * nm * 8
	mov  %r13, %rax
	mov  %rcx, %rcx
	imul %rcx, %rax
	shl  $3, %rax
	add  %rsi, %rax
	mov  %rax, %rbx         # rbx = C_row_ptr

	mov  $0, %r15           # j = 0
	mov  %r12, %r14         # r14 = nl

.L_F_mid:
	cmp  %r14, %r15
	jge  .L_F_mid_done

	vxorpd %xmm0, %xmm0

	mov  %rbx, %rax         # rax = C_ptr

	# &D[0][j] = D + j * 8
	mov  %r15, %rcx
	shl  $3, %rcx
	add  %rdi, %rcx
	mov  %rcx, %rdx         # rdx = D_col_ptr

	# D row stride: nl * 8
	mov  %r12, %rcx
	shl  $3, %rcx
	mov  %rcx, %r9          # r9 = nl * 8

	mov  $0, %rcx           # k = 0
	mov  %r11, %r14         # r14 = nm

.L_F_inner:
	cmp  %r14, %rcx
	jge  .L_F_inner_done

	movsd (%rax), %xmm1
	mulsd (%rdx), %xmm1
	addsd %xmm1, %xmm0
	add  $8, %rax
	add  %r9, %rdx
	inc  %rcx
	jmp  .L_F_inner

.L_F_inner_done:
	# &F[i][j] = F + (i*nl + j) * 8
	mov  %r13, %rax
	mov  %r12, %rcx
	imul %rcx, %rax
	add  %r15, %rax
	shl  $3, %rax
	add  %r8, %rax
	movsd %xmm0, (%rax)

	inc  %r15
	jmp  .L_F_mid

.L_F_mid_done:
	inc  %r13
	jmp  .L_F_outer

.L_F_outer_done:

	# ============================================================
	# Phase 3: G = E * F
	# E: ni x nj, F: nj x nl, G: ni x nl
	# ============================================================

	mov  [rbp-8],  %rax     # rax = ni
	mov  [rbp-16], %rcx     # rcx = nj
	mov  [rbp-32], %rdx     # rdx = nl
	mov  [rbp-48], %rsi     # rsi = E
	mov  [rbp-72], %rdi     # rdi = F
	mov  [rbp-96], %r8      # r8  = G

	mov  %rcx, %r11         # r11 = nj (inner loop count)
	mov  %rdx, %r12         # r12 = nl (mid loop count)

	mov  $0, %r13           # i = 0
	mov  %rax, %r14         # r14 = ni

.L_G_outer:
	cmp  %r14, %r13
	jge  .L_G_outer_done

	# &E[i][0] = E + i * nj * 8
	mov  %r13, %rax
	mov  %rcx, %rcx
	imul %rcx, %rax
	shl  $3, %rax
	add  %rsi, %rax
	mov  %rax, %rbx         # rbx = E_row_ptr

	mov  $0, %r15           # j = 0
	mov  %r12, %r14         # r14 = nl

.L_G_mid:
	cmp  %r14, %r15
	jge  .L_G_mid_done

	vxorpd %xmm0, %xmm0

	mov  %rbx, %rax         # rax = E_ptr

	# &F[0][j] = F + j * 8
	mov  %r15, %rcx
	shl  $3, %rcx
	add  %rdi, %rcx
	mov  %rcx, %rdx         # rdx = F_col_ptr

	# F row stride: nl * 8
	mov  %r12, %rcx
	shl  $3, %rcx
	mov  %rcx, %r9          # r9 = nl * 8

	mov  $0, %rcx           # k = 0
	mov  %r11, %r14         # r14 = nj

.L_G_inner:
	cmp  %r14, %rcx
	jge  .L_G_inner_done

	movsd (%rax), %xmm1
	mulsd (%rdx), %xmm1
	addsd %xmm1, %xmm0
	add  $8, %rax
	add  %r9, %rdx
	inc  %rcx
	jmp  .L_G_inner

.L_G_inner_done:
	# &G[i][j] = G + (i*nl + j) * 8
	mov  %r13, %rax
	mov  %r12, %rcx
	imul %rcx, %rax
	add  %r15, %rax
	shl  $3, %rax
	add  %r8, %rax
	movsd %xmm0, (%rax)

	inc  %r15
	jmp  .L_G_mid

.L_G_mid_done:
	inc  %r13
	jmp  .L_G_outer

.L_G_outer_done:

	# Epilogue
	leave
	ret

	.size mm3, .-mm3

	.section .note.GNU-stack,"",@progbits

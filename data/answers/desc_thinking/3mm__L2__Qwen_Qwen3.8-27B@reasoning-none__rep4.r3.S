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
#   [rsp+8]  = A
#   [rsp+16] = B
#   [rsp+24] = F
#   [rsp+32] = C
#   [rsp+40] = D
#   [rsp+48] = G
#
# G = (A * B) * (C * D)
# E = A * B   (scratch)
# F = C * D   (scratch)
# G = E * F

mm3:
	push %rbp
	mov  %rsp, %rbp
	sub  $64, %rsp

	# Save callee-saved registers
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15

	# Save all arguments to stack-allocated space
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

	mov  %rdi, -8(%rbp)    # ni
	mov  %rsi, -16(%rbp)   # nj
	mov  %rdx, -24(%rbp)   # nk
	mov  %rcx, -32(%rbp)   # nl
	mov  %r8,  -40(%rbp)   # nm
	mov  %r9,  -48(%rbp)   # E

	# Stack arguments: at entry [rsp+8]=A, etc.
	# After push rbp, they're at [rbp+8], [rbp+16], etc.
	mov  8(%rbp),   -56(%rbp)   # A
	mov  16(%rbp),  -64(%rbp)   # B
	mov  24(%rbp),  -72(%rbp)   # F
	mov  32(%rbp),  -80(%rbp)   # C
	mov  40(%rbp),  -88(%rbp)   # D
	mov  48(%rbp),  -96(%rbp)   # G

	# ============================================================
	# Phase 1: E = A * B
	# A: ni x nk, B: nk x nj, E: ni x nj
	# ============================================================

	mov  -8(%rbp),  %rax    # ni
	mov  -16(%rbp), %rcx    # nj
	mov  -24(%rbp), %rdx    # nk
	mov  -56(%rbp), %rsi    # A
	mov  -64(%rbp), %rdi    # B
	mov  -48(%rbp), %r8     # E

	mov  %rdx, %r11         # r11 = nk (inner loop count)
	mov  %rcx, %r12         # r12 = nj (mid loop count)

	mov  $0, %r13           # i = 0
	mov  %rax, %r14         # r14 = ni

.L_E_outer:
	cmp  %r14, %r13
	jge  .L_E_outer_done

	# rbx = &A[i][0] = A + i * nk * 8
	mov  %r13, %rax
	mov  %r11, %rcx
	imul %rcx, %rax
	shl  $3, %rax
	add  %rsi, %rax
	mov  %rax, %rbx

	mov  $0, %r15           # j = 0
	mov  %r12, %r14         # r14 = nj

.L_E_mid:
	cmp  %r14, %r15
	jge  .L_E_mid_done

	vxorpd %xmm0, %xmm0, %xmm0

	mov  %rbx, %rax         # A_ptr

	# B_ptr = &B[0][j] = B + j * 8
	mov  %r15, %rcx
	shl  $3, %rcx
	add  %rdi, %rcx
	mov  %rcx, %rdx         # B_col_ptr

	# B row stride: nj * 8
	mov  %r12, %rcx
	shl  $3, %rcx
	mov  %rcx, %r9

	mov  $0, %rcx           # k = 0
	mov  %r11, %r14

.L_E_inner:
	cmp  %r14, %rcx
	jge  .L_E_inner_done

	movsd (%rax), %xmm1
	mulsd (%rdx), %xmm1
	addsd %xmm1, %xmm0
	add  $8, %rax
	add  %r9, %rdx
	inc  %rcx
	jmp  .L_E_inner

.L_E_inner_done:
	# Store E[i][j]
	mov  %r13, %rax
	mov  %r12, %rcx
	imul %rcx, %rax
	add  %r15, %rax
	shl  $3, %rax
	add  %r8, %rax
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

	mov  -16(%rbp), %rax    # nj
	mov  -40(%rbp), %rcx    # nm
	mov  -32(%rbp), %rdx    # nl
	mov  -80(%rbp), %rsi    # C
	mov  -88(%rbp), %rdi    # D
	mov  -72(%rbp), %r8     # F

	mov  %rcx, %r11         # r11 = nm (inner loop count)
	mov  %rdx, %r12         # r12 = nl (mid loop count)

	mov  $0, %r13           # i = 0
	mov  %rax, %r14         # r14 = nj

.L_F_outer:
	cmp  %r14, %r13
	jge  .L_F_outer_done

	# rbx = &C[i][0] = C + i * nm * 8
	mov  %r13, %rax
	mov  %r11, %rcx
	imul %rcx, %rax
	shl  $3, %rax
	add  %rsi, %rax
	mov  %rax, %rbx

	mov  $0, %r15           # j = 0
	mov  %r12, %r14         # r14 = nl

.L_F_mid:
	cmp  %r14, %r15
	jge  .L_F_mid_done

	vxorpd %xmm0, %xmm0, %xmm0

	mov  %rbx, %rax         # C_ptr

	# D_ptr = &D[0][j] = D + j * 8
	mov  %r15, %rcx
	shl  $3, %rcx
	add  %rdi, %rcx
	mov  %rcx, %rdx

	# D row stride: nl * 8
	mov  %r12, %rcx
	shl  $3, %rcx
	mov  %rcx, %r9

	mov  $0, %rcx           # k = 0
	mov  %r11, %r14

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
	# Store F[i][j]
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

	mov  -8(%rbp),  %rax    # ni
	mov  -16(%rbp), %rcx    # nj
	mov  -32(%rbp), %rdx    # nl
	mov  -48(%rbp), %rsi    # E
	mov  -72(%rbp), %rdi    # F
	mov  -96(%rbp), %r8     # G

	mov  %rcx, %r11         # r11 = nj (inner loop count)
	mov  %rdx, %r12         # r12 = nl (mid loop count)

	mov  $0, %r13           # i = 0
	mov  %rax, %r14         # r14 = ni

.L_G_outer:
	cmp  %r14, %r13
	jge  .L_G_outer_done

	# rbx = &E[i][0] = E + i * nj * 8
	mov  %r13, %rax
	mov  %r11, %rcx
	imul %rcx, %rax
	shl  $3, %rax
	add  %rsi, %rax
	mov  %rax, %rbx

	mov  $0, %r15           # j = 0
	mov  %r12, %r14         # r14 = nl

.L_G_mid:
	cmp  %r14, %r15
	jge  .L_G_mid_done

	vxorpd %xmm0, %xmm0, %xmm0

	mov  %rbx, %rax         # E_ptr

	# F_ptr = &F[0][j] = F + j * 8
	mov  %r15, %rcx
	shl  $3, %rcx
	add  %rdi, %rcx
	mov  %rcx, %rdx

	# F row stride: nl * 8
	mov  %r12, %rcx
	shl  $3, %rcx
	mov  %rcx, %r9

	mov  $0, %rcx           # k = 0
	mov  %r11, %r14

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
	# Store G[i][j]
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
	add  $64, %rsp
	pop  %r15
	pop  %r14
	pop  %r13
	pop  %r12
	pop  %rbx
	leave
	ret

	.size mm3, .-mm3

	.section .note.GNU-stack,"",@progbits

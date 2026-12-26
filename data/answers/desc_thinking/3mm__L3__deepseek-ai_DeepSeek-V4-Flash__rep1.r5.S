	.globl mm3
	.text
mm3:
	# Prologue
	pushq %rbp
	movq  %rsp, %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	subq  $120, %rsp

	# Save all dimension arguments
	movq  %rdi, -8(%rbp)    # ni
	movq  %rsi, -16(%rbp)   # nj
	movq  %rdx, -24(%rbp)   # nk
	movq  %rcx, -32(%rbp)   # nl
	movq  %r8,  -40(%rbp)   # nm

	# Save all pointer arguments
	movq  %r9,  -48(%rbp)   # E
	movq  16(%rbp), %rax
	movq  %rax, -56(%rbp)   # A
	movq  24(%rbp), %rax
	movq  %rax, -64(%rbp)   # B
	movq  32(%rbp), %rax
	movq  %rax, -72(%rbp)   # F
	movq  40(%rbp), %rax
	movq  %rax, -80(%rbp)   # C
	movq  48(%rbp), %rax
	movq  %rax, -88(%rbp)   # D
	movq  56(%rbp), %rax
	movq  %rax, -96(%rbp)   # G

	# ---- Compute E = A * B   (E is ni x nj) ----
	movq  -8(%rbp), %r8     # ni
	movq  -16(%rbp), %r9    # nj
	movq  -24(%rbp), %r10   # nk
	xorq  %r11, %r11        # i = 0
.L_ab_i:
	cmpq  %r8, %r11
	jge   .L_ab_done
	xorq  %rax, %rax        # j = 0
.L_ab_j:
	cmpq  %r9, %rax
	jge   .L_ab_next_i
	xorpd %xmm0, %xmm0
	xorq  %rcx, %rcx        # k = 0
.L_ab_k:
	cmpq  %r10, %rcx
	jge   .L_ab_store
	# A[i][k] = A + (i*nk + k)*8
	movq  %r11, %rdx
	imulq %r10, %rdx
	addq  %rcx, %rdx
	shlq  $3, %rdx
	addq  -56(%rbp), %rdx
	movsd (%rdx), %xmm1
	# B[k][j] = B + (k*nj + j)*8
	movq  %rcx, %rdx
	imulq %r9, %rdx
	addq  %rax, %rdx
	shlq  $3, %rdx
	addq  -64(%rbp), %rdx
	movsd (%rdx), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	incq  %rcx
	jmp   .L_ab_k
.L_ab_store:
	# E[i][j] = E + (i*nj + j)*8
	movq  %r11, %rdx
	imulq %r9, %rdx
	addq  %rax, %rdx
	shlq  $3, %rdx
	addq  -48(%rbp), %rdx
	movsd %xmm0, (%rdx)
	incq  %rax
	jmp   .L_ab_j
.L_ab_next_i:
	incq  %r11
	jmp   .L_ab_i
.L_ab_done:

	# ---- Compute F = C * D   (F is nj x nl) ----
	movq  -16(%rbp), %r8    # nj
	movq  -32(%rbp), %r9    # nl
	movq  -40(%rbp), %r10   # nm
	xorq  %r11, %r11        # i = 0
.L_cd_i:
	cmpq  %r8, %r11
	jge   .L_cd_done
	xorq  %rax, %rax        # j = 0
.L_cd_j:
	cmpq  %r9, %rax
	jge   .L_cd_next_i
	xorpd %xmm0, %xmm0
	xorq  %rcx, %rcx        # k = 0
.L_cd_k:
	cmpq  %r10, %rcx
	jge   .L_cd_store
	# C[i][k] = C + (i*nm + k)*8
	movq  %r11, %rdx
	imulq %r10, %rdx
	addq  %rcx, %rdx
	shlq  $3, %rdx
	addq  -80(%rbp), %rdx
	movsd (%rdx), %xmm1
	# D[k][j] = D + (k*nl + j)*8
	movq  %rcx, %rdx
	imulq %r9, %rdx
	addq  %rax, %rdx
	shlq  $3, %rdx
	addq  -88(%rbp), %rdx
	movsd (%rdx), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	incq  %rcx
	jmp   .L_cd_k
.L_cd_store:
	# F[i][j] = F + (i*nl + j)*8
	movq  %r11, %rdx
	imulq %r9, %rdx
	addq  %rax, %rdx
	shlq  $3, %rdx
	addq  -72(%rbp), %rdx
	movsd %xmm0, (%rdx)
	incq  %rax
	jmp   .L_cd_j
.L_cd_next_i:
	incq  %r11
	jmp   .L_cd_i
.L_cd_done:

	# ---- Compute G = E * F   (G is ni x nl) ----
	movq  -8(%rbp), %r8     # ni
	movq  -32(%rbp), %r9    # nl
	movq  -16(%rbp), %r10   # nj
	xorq  %r11, %r11        # i = 0
.L_g_i:
	cmpq  %r8, %r11
	jge   .L_g_done
	xorq  %rax, %rax        # j = 0
.L_g_j:
	cmpq  %r9, %rax
	jge   .L_g_next_i
	xorpd %xmm0, %xmm0
	xorq  %rcx, %rcx        # k = 0
.L_g_k:
	cmpq  %r10, %rcx
	jge   .L_g_store
	# E[i][k] = E + (i*nj + k)*8
	movq  %r11, %rdx
	imulq %r10, %rdx
	addq  %rcx, %rdx
	shlq  $3, %rdx
	addq  -48(%rbp), %rdx
	movsd (%rdx), %xmm1
	# F[k][j] = F + (k*nl + j)*8
	movq  %rcx, %rdx
	imulq %r9, %rdx
	addq  %rax, %rdx
	shlq  $3, %rdx
	addq  -72(%rbp), %rdx
	movsd (%rdx), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	incq  %rcx
	jmp   .L_g_k
.L_g_store:
	# G[i][j] = G + (i*nl + j)*8
	movq  %r11, %rdx
	imulq %r9, %rdx
	addq  %rax, %rdx
	shlq  $3, %rdx
	addq  -96(%rbp), %rdx
	movsd %xmm0, (%rdx)
	incq  %rax
	jmp   .L_g_j
.L_g_next_i:
	incq  %r11
	jmp   .L_g_i
.L_g_done:

	# Epilogue
	addq  $120, %rsp
	popq  %r15
	popq  %r14
	popq  %r13
	popq  %r12
	popq  %rbx
	popq  %rbp
	ret

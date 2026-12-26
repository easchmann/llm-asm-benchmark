	.text
	.globl mm3
mm3:
	# Save callee-saved registers
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Allocate local stack space (7 pointers, align to 16)
	subq	$56, %rsp

	# Save sizes in callee-saved registers
	movq	%rdi, %r12	# ni
	movq	%rsi, %r13	# nj
	movq	%rdx, %r14	# nk
	movq	%rcx, %r15	# nl
	movq	%r8, %rbx	# nm
	movq	%r9, %rbp	# E

	# Load and store stack arguments (A,B,F,C,D,G)
	movq	112(%rsp), %rax	# A
	movq	%rax, 0(%rsp)
	movq	120(%rsp), %rax	# B
	movq	%rax, 8(%rsp)
	movq	128(%rsp), %rax	# F
	movq	%rax, 16(%rsp)
	movq	136(%rsp), %rax	# C
	movq	%rax, 24(%rsp)
	movq	144(%rsp), %rax	# D
	movq	%rax, 32(%rsp)
	movq	152(%rsp), %rax	# G
	movq	%rax, 40(%rsp)

	# ============================================
	# Compute E = A * B, with E at %rbp
	# Loop: i in %r8, j in %r9, k in %r10
	# ============================================
	xorl	%r8d, %r8d		# i = 0
.L_E_i:
	cmpq	%r12, %r8		# i < ni?
	jge	.L_E_done
	xorl	%r9d, %r9d		# j = 0
.L_E_j:
	cmpq	%r13, %r9		# j < nj?
	jge	.L_E_j_done

	# sum = 0.0
	xorpd	%xmm0, %xmm0

	# A_row = A + 8*(i*nk)
	movq	0(%rsp), %rax		# A
	movq	%r8, %rcx
	imulq	%r14, %rcx		# i*nk
	leaq	(%rax, %rcx, 8), %r11	# A_row

	# B_col = B + 8*j
	movq	8(%rsp), %rax		# B
	leaq	(%rax, %r9, 8), %rsi	# B_col

	xorl	%r10d, %r10d		# k = 0
.L_E_k:
	cmpq	%r14, %r10		# k < nk?
	jge	.L_E_k_done

	movsd	(%r11, %r10, 8), %xmm1	# A_row[k]
	# index in B_col: k*nj + j (but B_col already +j, so k*nj*j? actually B_col gives B + 8*j, need B + 8*(k*nj+j) = B_col + 8*k*nj)
	movq	%r10, %rcx
	imulq	%r13, %rcx		# k*nj
	movsd	(%rsi, %rcx, 8), %xmm2	# B_col[k*nj]
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0

	incq	%r10
	jmp	.L_E_k
.L_E_k_done:
	# E[i*nj + j] = sum
	movq	%rbp, %rax		# E
	movq	%r8, %rcx
	imulq	%r13, %rcx		# i*nj
	addq	%r9, %rcx		# i*nj + j
	movsd	%xmm0, (%rax, %rcx, 8)

	incq	%r9
	jmp	.L_E_j
.L_E_j_done:
	incq	%r8
	jmp	.L_E_i
.L_E_done:

	# ============================================
	# Compute F = C * D
	# Loop: i in %r8, j in %r9, k in %r10
	# ============================================
	xorl	%r8d, %r8d		# i = 0
.L_F_i:
	cmpq	%r13, %r8		# i < nj?
	jge	.L_F_done
	xorl	%r9d, %r9d		# j = 0
.L_F_j:
	cmpq	%r15, %r9		# j < nl?
	jge	.L_F_j_done

	xorpd	%xmm0, %xmm0

	# C_row = C + 8*(i*nm)
	movq	24(%rsp), %rax		# C
	movq	%r8, %rcx
	imulq	%rbx, %rcx		# i*nm
	leaq	(%rax, %rcx, 8), %r11	# C_row

	# D_col = D + 8*j
	movq	32(%rsp), %rax		# D
	leaq	(%rax, %r9, 8), %rsi	# D_col

	xorl	%r10d, %r10d		# k = 0
.L_F_k:
	cmpq	%rbx, %r10		# k < nm?
	jge	.L_F_k_done

	movsd	(%r11, %r10, 8), %xmm1	# C_row[k]
	# D index: k*nl + j -> D_col + 8*k*nl
	movq	%r10, %rcx
	imulq	%r15, %rcx		# k*nl
	movsd	(%rsi, %rcx, 8), %xmm2	# D_col[k*nl]
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0

	incq	%r10
	jmp	.L_F_k
.L_F_k_done:
	# F[i*nl + j] = sum
	movq	16(%rsp), %rax		# F
	movq	%r8, %rcx
	imulq	%r15, %rcx		# i*nl
	addq	%r9, %rcx		# i*nl + j
	movsd	%xmm0, (%rax, %rcx, 8)

	incq	%r9
	jmp	.L_F_j
.L_F_j_done:
	incq	%r8
	jmp	.L_F_i
.L_F_done:

	# ============================================
	# Compute G = E * F
	# Loop: i in %r8, j in %r9, k in %r10
	# ============================================
	xorl	%r8d, %r8d		# i = 0
.L_G_i:
	cmpq	%r12, %r8		# i < ni?
	jge	.L_G_done
	xorl	%r9d, %r9d		# j = 0
.L_G_j:
	cmpq	%r15, %r9		# j < nl?
	jge	.L_G_j_done

	xorpd	%xmm0, %xmm0

	# E_row = E + 8*(i*nj)
	movq	%rbp, %rax		# E
	movq	%r8, %rcx
	imulq	%r13, %rcx		# i*nj
	leaq	(%rax, %rcx, 8), %r11	# E_row

	# F_col = F + 8*j
	movq	16(%rsp), %rax		# F
	leaq	(%rax, %r9, 8), %rsi	# F_col

	xorl	%r10d, %r10d		# k = 0
.L_G_k:
	cmpq	%r13, %r10		# k < nj?
	jge	.L_G_k_done

	movsd	(%r11, %r10, 8), %xmm1	# E_row[k]
	# F index: k*nl + j -> F_col + 8*k*nl
	movq	%r10, %rcx
	imulq	%r15, %rcx		# k*nl
	movsd	(%rsi, %rcx, 8), %xmm2	# F_col[k*nl]
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0

	incq	%r10
	jmp	.L_G_k
.L_G_k_done:
	# G[i*nl + j] = sum
	movq	40(%rsp), %rax		# G
	movq	%r8, %rcx
	imulq	%r15, %rcx		# i*nl
	addq	%r9, %rcx		# i*nl + j
	movsd	%xmm0, (%rax, %rcx, 8)

	incq	%r9
	jmp	.L_G_j
.L_G_j_done:
	incq	%r8
	jmp	.L_G_i
.L_G_done:

	# ============================================
	# Epilogue
	# ============================================
	addq	$56, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

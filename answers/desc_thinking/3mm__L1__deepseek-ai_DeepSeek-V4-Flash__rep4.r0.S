	.text
	.globl mm3
	.type mm3, @function

mm3:
	# Save callee-saved registers
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Function arguments:
	# rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm
	# r9  = E, 8(%rbp) = A, 16(%rbp) = B, 24(%rbp) = F
	# 32(%rbp) = C, 40(%rbp) = D, 48(%rbp) = G
	# (note: rbp is already set above)
	movq	%rdi, -8(%rbp)   # ni
	movq	%rsi, -16(%rbp)  # nj
	movq	%rdx, -24(%rbp)  # nk
	movq	%rcx, -32(%rbp)  # nl
	movq	%r8, -40(%rbp)   # nm

	# Compute E = A * B
	movq	-8(%rbp), %r12   # ni
	movq	-16(%rbp), %r13  # nj
	movq	-24(%rbp), %r14  # nk
	movq	%r9, %r15        # E

	# For each i in 0..ni-1
	xorl	%ebx, %ebx       # i = 0
.L_E_loop_i:
	cmpl	%r12d, %ebx
	jge	.L_E_done
	# For each j in 0..nj-1
	xorl	%r10d, %r10d     # j = 0
.L_E_loop_j:
	cmpl	%r13d, %r10d
	jge	.L_E_next_i
	# Compute sum over k
	xorpd	%xmm0, %xmm0     # accumulate in xmm0 (double)
	xorl	%r11d, %r11d     # k = 0
.L_E_loop_k:
	cmpl	%r14d, %r11d
	jge	.L_E_store
	# A[i][k] = A[i*nk + k]
	movq	8(%rbp), %rax    # A
	movq	%rbx, %rcx
	imulq	%r14, %rcx       # i*nk
	addq	%r11, %rcx
	movsd	(%rax,%rcx,8), %xmm1
	# B[k][j] = B[k*nj + j]
	movq	16(%rbp), %rax   # B
	movq	%r11, %rdx
	imulq	%r13, %rdx       # k*nj
	addq	%r10, %rdx
	mulsd	(%rax,%rdx,8), %xmm1
	addsd	%xmm1, %xmm0
	incq	%r11
	jmp	.L_E_loop_k
.L_E_store:
	# E[i][j] = xmm0
	movq	%r15, %rax
	movq	%rbx, %rcx
	imulq	%r13, %rcx       # i*nj
	addq	%r10, %rcx
	movsd	%xmm0, (%rax,%rcx,8)
	incq	%r10
	jmp	.L_E_loop_j
.L_E_next_i:
	incq	%rbx
	jmp	.L_E_loop_i
.L_E_done:

	# Compute F = C * D
	movq	-16(%rbp), %r12  # nj
	movq	-40(%rbp), %r14  # nm
	movq	-32(%rbp), %r13  # nl
	movq	24(%rbp), %r15   # F

	xorl	%ebx, %ebx       # i = 0
.L_F_loop_i:
	cmpl	%r12d, %ebx
	jge	.L_F_done
	xorl	%r10d, %r10d     # j = 0
.L_F_loop_j:
	cmpl	%r13d, %r10d
	jge	.L_F_next_i
	xorpd	%xmm0, %xmm0
	xorl	%r11d, %r11d     # k = 0
.L_F_loop_k:
	cmpl	%r14d, %r11d
	jge	.L_F_store
	# C[i][k] = C[i*nm + k]
	movq	32(%rbp), %rax   # C
	movq	%rbx, %rcx
	imulq	%r14, %rcx
	addq	%r11, %rcx
	movsd	(%rax,%rcx,8), %xmm1
	# D[k][j] = D[k*nl + j]
	movq	40(%rbp), %rax   # D
	movq	%r11, %rdx
	imulq	%r13, %rdx
	addq	%r10, %rdx
	mulsd	(%rax,%rdx,8), %xmm1
	addsd	%xmm1, %xmm0
	incq	%r11
	jmp	.L_F_loop_k
.L_F_store:
	# F[i][j] = xmm0
	movq	%r15, %rax
	movq	%rbx, %rcx
	imulq	%r13, %rcx
	addq	%r10, %rcx
	movsd	%xmm0, (%rax,%rcx,8)
	incq	%r10
	jmp	.L_F_loop_j
.L_F_next_i:
	incq	%rbx
	jmp	.L_F_loop_i
.L_F_done:

	# Compute G = E * F
	movq	-8(%rbp), %r12   # ni
	movq	-32(%rbp), %r13  # nl
	movq	-16(%rbp), %r14  # nj (inner dim)
	movq	48(%rbp), %r15   # G

	xorl	%ebx, %ebx       # i = 0
.L_G_loop_i:
	cmpl	%r12d, %ebx
	jge	.L_G_done
	xorl	%r10d, %r10d     # j = 0
.L_G_loop_j:
	cmpl	%r13d, %r10d
	jge	.L_G_next_i
	xorpd	%xmm0, %xmm0
	xorl	%r11d, %r11d     # k = 0
.L_G_loop_k:
	cmpl	%r14d, %r11d
	jge	.L_G_store
	# E[i][k] = E[i*nj + k]
	movq	%r9, %rax        # E
	movq	%rbx, %rcx
	imulq	%r14, %rcx
	addq	%r11, %rcx
	movsd	(%rax,%rcx,8), %xmm1
	# F[k][j] = F[k*nl + j]
	movq	24(%rbp), %rax   # F
	movq	%r11, %rdx
	imulq	%r13, %rdx
	addq	%r10, %rdx
	mulsd	(%rax,%rdx,8), %xmm1
	addsd	%xmm1, %xmm0
	incq	%r11
	jmp	.L_G_loop_k
.L_G_store:
	# G[i][j] = xmm0
	movq	%r15, %rax
	movq	%rbx, %rcx
	imulq	%r13, %rcx
	addq	%r10, %rcx
	movsd	%xmm0, (%rax,%rcx,8)
	incq	%r10
	jmp	.L_G_loop_j
.L_G_next_i:
	incq	%rbx
	jmp	.L_G_loop_i
.L_G_done:

	# Restore callee-saved registers and return
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size mm3, .-mm3

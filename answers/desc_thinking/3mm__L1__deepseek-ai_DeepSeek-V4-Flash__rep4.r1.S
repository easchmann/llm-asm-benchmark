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
	
	# Arguments:
	# rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm
	# r9 = E, 16(%rbp) = A, 24(%rbp) = B, 32(%rbp) = F
	# 40(%rbp) = C, 48(%rbp) = D, 56(%rbp) = G
	
	# Save arguments in callee-saved registers
	movq	%rdi, %r12   # ni
	movq	%rsi, %r13   # nj
	movq	%rdx, %r14   # nk
	movq	%rcx, %r15   # nl
	movq	%r8, %rbx    # nm
	
	# --- Compute E = A * B ---
	# r12=ni, r13=nj, r14=nk
	# r9=E, 16(%rbp)=A, 24(%rbp)=B
	
	xorl	%r11d, %r11d   # i = 0
.L_E_loop_i:
	cmpq	%r12, %r11
	jge	.L_E_done
	
	xorl	%r8d, %r8d     # j = 0
.L_E_loop_j:
	cmpq	%r13, %r8
	jge	.L_E_next_i
	
	xorpd	%xmm0, %xmm0
	xorl	%r10d, %r10d   # k = 0
.L_E_loop_k:
	cmpq	%r14, %r10
	jge	.L_E_store
	
	# A[i][k] = A + (i*nk + k)*8
	movq	16(%rbp), %rax   # A
	movq	%r11, %rcx
	imulq	%r14, %rcx
	addq	%r10, %rcx
	movsd	(%rax,%rcx,8), %xmm1
	
	# B[k][j] = B + (k*nj + j)*8
	movq	24(%rbp), %rax   # B
	movq	%r10, %rdx
	imulq	%r13, %rdx
	addq	%r8, %rdx
	mulsd	(%rax,%rdx,8), %xmm1
	addsd	%xmm1, %xmm0
	
	incq	%r10
	jmp	.L_E_loop_k
	
.L_E_store:
	# E[i][j] = E + (i*nj + j)*8
	movq	%r9, %rax
	movq	%r11, %rcx
	imulq	%r13, %rcx
	addq	%r8, %rcx
	movsd	%xmm0, (%rax,%rcx,8)
	
	incq	%r8
	jmp	.L_E_loop_j
	
.L_E_next_i:
	incq	%r11
	jmp	.L_E_loop_i
.L_E_done:

	# --- Compute F = C * D ---
	# r13=nj, r15=nl, rbx=nm
	# 32(%rbp)=F, 40(%rbp)=C, 48(%rbp)=D
	
	xorl	%r11d, %r11d   # i = 0
.L_F_loop_i:
	cmpq	%r13, %r11
	jge	.L_F_done
	
	xorl	%r8d, %r8d     # j = 0
.L_F_loop_j:
	cmpq	%r15, %r8
	jge	.L_F_next_i
	
	xorpd	%xmm0, %xmm0
	xorl	%r10d, %r10d   # k = 0
.L_F_loop_k:
	cmpq	%rbx, %r10
	jge	.L_F_store
	
	# C[i][k] = C + (i*nm + k)*8
	movq	40(%rbp), %rax  # C
	movq	%r11, %rcx
	imulq	%rbx, %rcx
	addq	%r10, %rcx
	movsd	(%rax,%rcx,8), %xmm1
	
	# D[k][j] = D + (k*nl + j)*8
	movq	48(%rbp), %rax  # D
	movq	%r10, %rdx
	imulq	%r15, %rdx
	addq	%r8, %rdx
	mulsd	(%rax,%rdx,8), %xmm1
	addsd	%xmm1, %xmm0
	
	incq	%r10
	jmp	.L_F_loop_k
	
.L_F_store:
	# F[i][j] = F + (i*nl + j)*8
	movq	32(%rbp), %rax  # F
	movq	%r11, %rcx
	imulq	%r15, %rcx
	addq	%r8, %rcx
	movsd	%xmm0, (%rax,%rcx,8)
	
	incq	%r8
	jmp	.L_F_loop_j
	
.L_F_next_i:
	incq	%r11
	jmp	.L_F_loop_i
.L_F_done:

	# --- Compute G = E * F ---
	# r12=ni, r15=nl, r13=nj (inner dim)
	# 56(%rbp)=G, r9=E, 32(%rbp)=F
	
	xorl	%r11d, %r11d   # i = 0
.L_G_loop_i:
	cmpq	%r12, %r11
	jge	.L_G_done
	
	xorl	%r8d, %r8d     # j = 0
.L_G_loop_j:
	cmpq	%r15, %r8
	jge	.L_G_next_i
	
	xorpd	%xmm0, %xmm0
	xorl	%r10d, %r10d   # k = 0
.L_G_loop_k:
	cmpq	%r13, %r10
	jge	.L_G_store
	
	# E[i][k] = E + (i*nj + k)*8
	movq	%r9, %rax
	movq	%r11, %rcx
	imulq	%r13, %rcx
	addq	%r10, %rcx
	movsd	(%rax,%rcx,8), %xmm1
	
	# F[k][j] = F + (k*nl + j)*8
	movq	32(%rbp), %rax  # F
	movq	%r10, %rdx
	imulq	%r15, %rdx
	addq	%r8, %rdx
	mulsd	(%rax,%rdx,8), %xmm1
	addsd	%xmm1, %xmm0
	
	incq	%r10
	jmp	.L_G_loop_k
	
.L_G_store:
	# G[i][j] = G + (i*nl + j)*8
	movq	56(%rbp), %rax  # G
	movq	%r11, %rcx
	imulq	%r15, %rcx
	addq	%r8, %rcx
	movsd	%xmm0, (%rax,%rcx,8)
	
	incq	%r8
	jmp	.L_G_loop_j
	
.L_G_next_i:
	incq	%r11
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

	.file	"mm3.s"
	.globl	mm3
	.type	mm3, @function
	.text
	.section .note.GNU-stack,"",@progbits

mm3:
	# Arguments (System V, x86-64 Linux):
	# %rdi = ni
	# %rsi = nj
	# %rdx = nk
	# %rcx = nl
	# %r8  = nm
	# %r9  = E (double*)
	# %r10 = A (const double*)
	# %r11 = B (const double*)
	# %r12 = F (double*)
	# %r13 = C (const double*)
	# %r14 = D (const double*)
	# %r15 = G (double*)

	# We need to compute G = (A*B) * (C*D)
	# E = A*B (ni x nj)
	# F = C*D (nj x nl)
	# G = E*F (ni x nl)

	# Save callee-saved registers we'll use
	pushq	%rbp
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%r11
	pushq	%r10
	pushq	%rbx
	subq	$8, %rsp

	# Save all arguments to stack since we'll need many
	# Stack layout (relative to rbp after setting it):
	# rbp+0: rbp saved
	# rbp+8: r15 saved
	# rbp+16: r14 saved
	# rbp+24: r13 saved
	# rbp+32: r12 saved
	# rbp+40: r11 saved
	# rbp+48: r10 saved
	# rbp+56: rbx saved
	# rbp+64: (8 bytes padding)
	# rbp+72: ni
	# rbp+80: nj
	# rbp+88: nk
	# rbp+96: nl
	# rbp+104: nm
	# rbp+112: E
	# rbp+120: A
	# rbp+128: B
	# rbp+136: F
	# rbp+144: C
	# rbp+152: D
	# rbp+160: G

	movq	%rdi, 72(%rbp)		# ni
	movq	%rsi, 80(%rbp)		# nj
	movq	%rdx, 88(%rbp)		# nk
	movq	%rcx, 96(%rbp)		# nl
	movq	%r8, 104(%rbp)		# nm
	movq	%r9, 112(%rbp)		# E
	movq	%r10, 120(%rbp)		# A
	movq	%r11, 128(%rbp)		# B
	movq	%r12, 136(%rbp)		# F
	movq	%r13, 144(%rbp)		# C
	movq	%r14, 152(%rbp)		# D
	movq	%r15, 160(%rbp)		# G

	# ============================================================
	# Compute E = A * B
	# E[i][j] = sum_{k=0}^{nk-1} A[i][k] * B[k][j]
	# A is ni x nk (row-major, so A[i][k] = A + i*nk + k)
	# B is nk x nj (row-major, so B[k][j] = B + k*nj + j)
	# E is ni x nj (row-major, so E[i][j] = E + i*nj + j)
	# ============================================================

	# i = 0
	movq	$0, %r12
.L_e_i_loop:
	cmpq	72(%rbp), %r12		# i < ni?
	jge	.L_e_done
	movq	$0, %r13
.L_e_j_loop:
	cmpq	80(%rbp), %r13		# j < nj?
	jge	.L_e_i_next
	# sum = 0.0
	movsd	%.zero, %xmm0
	movq	$0, %r14
.L_e_k_loop:
	cmpq	88(%rbp), %r14		# k < nk?
	jge	.L_e_store
	# A[i][k] = A + i*nk + k
	movq	88(%rbp), %rax		# nk
	imulq	%r12, %rax			# i * nk
	addq	%r14, %rax			# i*nk + k
	movq	120(%rbp), %rcx		# A
	addq	%rax, %rcx			# &A[i][k]
	movsd	(%rcx), %xmm1		# A[i][k]
	# B[k][j] = B + k*nj + j
	movq	80(%rbp), %rax		# nj
	imulq	%r14, %rax			# k * nj
	addq	%r13, %rax			# k*nj + j
	movq	128(%rbp), %rcx		# B
	addq	%rax, %rcx			# &B[k][j]
	movsd	(%rcx), %xmm2		# B[k][j]
	mulsd	%xmm1, %xmm2		# xmm2 = A[i][k] * B[k][j]
	addsd	%xmm2, %xmm0		# sum += product
	incq	%r14
	jmp	.L_e_k_loop
.L_e_store:
	# E[i][j] = E + i*nj + j
	movq	80(%rbp), %rax		# nj
	imulq	%r12, %rax			# i * nj
	addq	%r13, %rax			# i*nj + j
	movq	112(%rbp), %rcx		# E
	addq	%rax, %rcx			# &E[i][j]
	movsd	%xmm0, (%rcx)
	incq	%r13
	jmp	.L_e_j_loop
.L_e_i_next:
	incq	%r12
	jmp	.L_e_i_loop
.L_e_done:

	# ============================================================
	# Compute F = C * D
	# F[i][j] = sum_{k=0}^{nm-1} C[i][k] * D[k][j]
	# C is nj x nm (row-major, so C[i][k] = C + i*nm + k)
	# D is nm x nl (row-major, so D[k][j] = D + k*nl + j)
	# F is nj x nl (row-major, so F[i][j] = F + i*nl + j)
	# ============================================================

	# i = 0
	movq	$0, %r12
.L_f_i_loop:
	cmpq	80(%rbp), %r12		# i < nj?
	jge	.L_f_done
	movq	$0, %r13
.L_f_j_loop:
	cmpq	96(%rbp), %r13		# j < nl?
	jge	.L_f_i_next
	# sum = 0.0
	movsd	%.zero, %xmm0
	movq	$0, %r14
.L_f_k_loop:
	cmpq	104(%rbp), %r14		# k < nm?
	jge	.L_f_store
	# C[i][k] = C + i*nm + k
	movq	104(%rbp), %rax		# nm
	imulq	%r12, %rax			# i * nm
	addq	%r14, %rax			# i*nm + k
	movq	144(%rbp), %rcx		# C
	addq	%rax, %rcx			# &C[i][k]
	movsd	(%rcx), %xmm1		# C[i][k]
	# D[k][j] = D + k*nl + j
	movq	96(%rbp), %rax		# nl
	imulq	%r14, %rax			# k * nl
	addq	%r13, %rax			# k*nl + j
	movq	152(%rbp), %rcx		# D
	addq	%rax, %rcx			# &D[k][j]
	movsd	(%rcx), %xmm2		# D[k][j]
	mulsd	%xmm1, %xmm2		# xmm2 = C[i][k] * D[k][j]
	addsd	%xmm2, %xmm0		# sum += product
	incq	%r14
	jmp	.L_f_k_loop
.L_f_store:
	# F[i][j] = F + i*nl + j
	movq	96(%rbp), %rax		# nl
	imulq	%r12, %rax			# i * nl
	addq	%r13, %rax			# i*nl + j
	movq	136(%rbp), %rcx		# F
	addq	%rax, %rcx			# &F[i][j]
	movsd	%xmm0, (%rcx)
	incq	%r13
	jmp	.L_f_j_loop
.L_f_i_next:
	incq	%r12
	jmp	.L_f_i_loop
.L_f_done:

	# ============================================================
	# Compute G = E * F
	# G[i][j] = sum_{k=0}^{nj-1} E[i][k] * F[k][j]
	# E is ni x nj (row-major, so E[i][k] = E + i*nj + k)
	# F is nj x nl (row-major, so F[k][j] = F + k*nl + j)
	# G is ni x nl (row-major, so G[i][j] = G + i*nl + j)
	# ============================================================

	# i = 0
	movq	$0, %r12
.L_g_i_loop:
	cmpq	72(%rbp), %r12		# i < ni?
	jge	.L_g_done
	movq	$0, %r13
.L_g_j_loop:
	cmpq	96(%rbp), %r13		# j < nl?
	jge	.L_g_i_next
	# sum = 0.0
	movsd	%.zero, %xmm0
	movq	$0, %r14
.L_g_k_loop:
	cmpq	80(%rbp), %r14		# k < nj?
	jge	.L_g_store
	# E[i][k] = E + i*nj + k
	movq	80(%rbp), %rax		# nj
	imulq	%r12, %rax			# i * nj
	addq	%r14, %rax			# i*nj + k
	movq	112(%rbp), %rcx		# E
	addq	%rax, %rcx			# &E[i][k]
	movsd	(%rcx), %xmm1		# E[i][k]
	# F[k][j] = F + k*nl + j
	movq	96(%rbp), %rax		# nl
	imulq	%r14, %rax			# k * nl
	addq	%r13, %rax			# k*nl + j
	movq	136(%rbp), %rcx		# F
	addq	%rax, %rcx			# &F[k][j]
	movsd	(%rcx), %xmm2		# F[k][j]
	mulsd	%xmm1, %xmm2		# xmm2 = E[i][k] * F[k][j]
	addsd	%xmm2, %xmm0		# sum += product
	incq	%r14
	jmp	.L_g_k_loop
.L_g_store:
	# G[i][j] = G + i*nl + j
	movq	96(%rbp), %rax		# nl
	imulq	%r12, %rax			# i * nl
	addq	%r13, %rax			# i*nl + j
	movq	160(%rbp), %rcx		# G
	addq	%rax, %rcx			# &G[i][j]
	movsd	%xmm0, (%rcx)
	incq	%r13
	jmp	.L_g_j_loop
.L_g_i_next:
	incq	%r12
	jmp	.L_g_i_loop
.L_g_done:

	# Restore stack
	addq	$8, %rsp
	popq	%rbx
	popq	%r10
	popq	%r11
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	popq	%rbp
	ret

	.size	mm3, .-mm3

	.section .rodata
	.align 8
	.zero:
	.long	0
	.long	0
	.ident	"GCC: (Ubuntu 11.4.0) 11.4.0"

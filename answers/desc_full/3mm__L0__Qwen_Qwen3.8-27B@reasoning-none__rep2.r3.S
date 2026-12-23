	.text
	.globl mm3
	.type mm3, @function
	.code64

mm3:
	# System V AMD64 ABI:
	# %rdi = ni
	# %rsi = nj
	# %rdx = nk
	# %rcx = nl
	# %r8  = nm
	# %r9  = E
	# [%rsp+0]  = A
	# [%rsp+8]  = B
	# [%rsp+16] = F
	# [%rsp+24] = C
	# [%rsp+32] = D
	# [%rsp+40] = G

	# We need to save the callee-saved registers we will use.
	# We'll use: rbx, r12, r13, r14, r15, rbp (not needed, skip)
	# Let's save: rbx, r12, r13, r14, r15
	# Also need to preserve r9 (E) but we'll load it and store to a callee-saved reg.

	pushq	%rbp
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbx
	# Now rsp is 48 below original.
	# Original stack args:
	#   A = [rsp+48]
	#   B = [rsp+56]
	#   F = [rsp+64]
	#   C = [rsp+72]
	#   D = [rsp+80]
	#   G = [rsp+88]

	# Allocate space on stack for saving the 6 pointers.
	# We'll save them in registers and also keep on stack for easy access.
	# Let's use registers:
	# r15 = ni
	# rbx = nj
	# r12 = nk
	# r13 = nl
	# r14 = nm
	# r10 = E (scratch, but E is input so we need to keep its pointer)
	# r11 = A
	# For B, C, D, F, G we'll load from stack as needed or save to stack.

	movq	%rdi, %r15		# r15 = ni
	movq	%rsi, %rbx		# rbx = nj
	movq	%rdx, %r12		# r12 = nk
	movq	%rcx, %r13		# r13 = nl
	movq	%r8,  %r14		# r14 = nm
	movq	%r9,  %r10		# r10 = E
	movq	48(%rsp), %r11	# r11 = A

	# Phase 1: E = A * B
	# E[i,j] = sum_{k=0}^{nk-1} A[i,k] * B[k,j]
	# B is at [rsp+56]
	movq	56(%rsp), %r9		# r9 = B

	movq	$0, %rax
.Lp1_i:
	cmpq	%r15, %rax
	jge	.Lp1_done
	movq	$0, %rcx
.Lp1_j:
	cmpq	%rbx, %rcx
	jge	.Lp1_next_i
	pxor	%xmm0, %xmm0
	movq	$0, %rdx
.Lp1_k:
	cmpq	%r12, %rdx
	jge	.Lp1_end_k
	# A[i*nk + k]
	movq	%rax, %r8
	imulq	%r12, %r8
	addq	%rdx, %r8
	shlq	$3, %r8
	addq	%r11, %r8
	movsd	(%r8), %xmm1
	# B[k*nj + j]
	movq	%rdx, %r8
	imulq	%rbx, %r8
	addq	%rcx, %r8
	shlq	$3, %r8
	addq	%r9, %r8
	movsd	(%r8), %xmm2
	mulpd	%xmm2, %xmm1
	addpd	%xmm1, %xmm0
	incq	%rdx
	jmp	.Lp1_k
.Lp1_end_k:
	# Store E[i*nj + j]
	movq	%rax, %r8
	imulq	%rbx, %r8
	addq	%rcx, %r8
	shlq	$3, %r8
	addq	%r10, %r8
	movsd	%xmm0, (%r8)
	incq	%rcx
	jmp	.Lp1_j
.Lp1_next_i:
	incq	%rax
	jmp	.Lp1_i
.Lp1_done:

	# Phase 2: F = C * D
	# F[i,j] = sum_{k=0}^{nm-1} C[i,k] * D[k,j]
	# C = [rsp+72], D = [rsp+80], F = [rsp+64]
	movq	72(%rsp), %r9		# r9 = C
	movq	80(%rsp), %r8		# r8 = D

	movq	$0, %rax
.Lp2_i:
	cmpq	%rbx, %rax
	jge	.Lp2_done
	movq	$0, %rcx
.Lp2_j:
	cmpq	%r13, %rcx
	jge	.Lp2_next_i
	pxor	%xmm0, %xmm0
	movq	$0, %rdx
.Lp2_k:
	cmpq	%r14, %rdx
	jge	.Lp2_end_k
	# C[i*nm + k]
	movq	%rax, %r11
	imulq	%r14, %r11
	addq	%rdx, %r11
	shlq	$3, %r11
	addq	%r9, %r11
	movsd	(%r11), %xmm1
	# D[k*nl + j]
	movq	%rdx, %r11
	imulq	%r13, %r11
	addq	%rcx, %r11
	shlq	$3, %r11
	addq	%r8, %r11
	movsd	(%r11), %xmm2
	mulpd	%xmm2, %xmm1
	addpd	%xmm1, %xmm0
	incq	%rdx
	jmp	.Lp2_k
.Lp2_end_k:
	# Store F[i*nl + j]
	movq	%rax, %r11
	imulq	%r13, %r11
	addq	%rcx, %r11
	shlq	$3, %r11
	movq	64(%rsp), %r9		# r9 = F
	addq	%r9, %r11
	movsd	%xmm0, (%r11)
	incq	%rcx
	jmp	.Lp2_j
.Lp2_next_i:
	incq	%rax
	jmp	.Lp2_i
.Lp2_done:

	# Phase 3: G = E * F
	# G[i,j] = sum_{k=0}^{nj-1} E[i,k] * F[k,j]
	# E = r10, F = [rsp+64], G = [rsp+88]
	movq	64(%rsp), %r9		# r9 = F
	movq	88(%rsp), %r8		# r8 = G

	movq	$0, %rax
.Lp3_i:
	cmpq	%r15, %rax
	jge	.Lp3_done
	movq	$0, %rcx
.Lp3_j:
	cmpq	%r13, %rcx
	jge	.Lp3_next_i
	pxor	%xmm0, %xmm0
	movq	$0, %rdx
.Lp3_k:
	cmpq	%rbx, %rdx
	jge	.Lp3_end_k
	# E[i*nj + k]
	movq	%rax, %r11
	imulq	%rbx, %r11
	addq	%rdx, %r11
	shlq	$3, %r11
	addq	%r10, %r11
	movsd	(%r11), %xmm1
	# F[k*nl + j]
	movq	%rdx, %r11
	imulq	%r13, %r11
	addq	%rcx, %r11
	shlq	$3, %r11
	addq	%r9, %r11
	movsd	(%r11), %xmm2
	mulpd	%xmm2, %xmm1
	addpd	%xmm1, %xmm0
	incq	%rdx
	jmp	.Lp3_k
.Lp3_end_k:
	# Store G[i*nl + j]
	movq	%rax, %r11
	imulq	%r13, %r11
	addq	%rcx, %r11
	shlq	$3, %r11
	addq	%r8, %r11
	movsd	%xmm0, (%r11)
	incq	%rcx
	jmp	.Lp3_j
.Lp3_next_i:
	incq	%rax
	jmp	.Lp3_i
.Lp3_done:

	# Epilogue
	popq	%rbx
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	popq	%rbp
	ret

	.size mm3, .-mm3

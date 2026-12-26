	.section .text
	.globl mm3
	.type mm3, @function

mm3:
	# Arguments (System V x86-64):
	# %rdi = ni
	# %rsi = nj
	# %rdx = nk
	# %rcx = nl
	# %r8  = nm
	# %r9  = E (double*)
	# Stack: A, B, F, C, D, G

	# Save callee-saved registers
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	movq	%rsp, %rbp

	# Load remaining arguments from stack
	# [rsp+8]   = A (const double*)
	# [rsp+16]  = B (const double*)
	# [rsp+24]  = F (double*)
	# [rsp+32]  = C (const double*)
	# [rsp+40]  = D (const double*)
	# [rsp+48]  = G (double*)
	movq	8(%rsp), %r12      # r12 = A
	movq	16(%rsp), %r13     # r13 = B
	movq	24(%rsp), %r14     # r14 = F
	movq	32(%rsp), %r15     # r15 = C
	movq	40(%rsp), %rbx     # rbx = D
	movq	48(%rsp), %r10     # Let's use r10 for G
	# Actually r10 is caller-saved, but we're in our function so it's fine to use.
	# Let me re-think. We have r12-r15 and rbx saved. Let me use other registers.
	# %r10, %r11 are also caller-saved and available.

	# Let me restart with a cleaner approach.
	# We'll use:
	# %r12 = ni
	# %r13 = nj
	# %r14 = nk
	# %r15 = nl
	# %rbx = nm
	# %r10 = E
	# %r11 = A
	# %r8  = B (already in r8? no, r8=nm... wait)
	
	# Let me re-examine the argument mapping:
	# %rdi = ni
	# %rsi = nj
	# %rdx = nk
	# %rcx = nl
	# %r8  = nm
	# %r9  = E
	# stack[0] = A
	# stack[1] = B
	# stack[2] = F
	# stack[3] = C
	# stack[4] = D
	# stack[5] = G

	# I need to save r12-r15 and rbx. Let me also use r10, r11 which are caller-saved.
	# After push, rsp is at rbp. Stack args are at 8(%rsp) through 48(%rsp).

	# Let me restart cleanly.
	.section .text
	.globl mm3
	.type mm3, @function

mm3:
	# Prologue
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	movq	%rsp, %rbp

	# Load stack arguments
	# A at 8(%rsp), B at 16(%rsp), F at 24(%rsp), C at 32(%rsp), D at 40(%rsp), G at 48(%rsp)
	movq	8(%rsp),  %r10     # r10 = A
	movq	16(%rsp), %r11     # r11 = B
	movq	24(%rsp), %r8      # r8 = F  (overwriting nm, but we'll reload nm)
	# Wait, we need nm. Let me save it first.
	
	# Actually let me be more careful. Let me save all needed values in callee-saved regs.
	# ni in rdi, nj in rsi, nk in rdx, nl in rcx, nm in r8, E in r9
	# A, B, F, C, D, G on stack.

	# I'll use:
	# r12 = ni
	# r13 = nj
	# r14 = nk
	# r15 = nl
	# rbx = nm
	# r10 = E
	# r11 = A
	# and load B, F, C, D, G as needed, or save them too.
	
	# Let me use a different strategy. Save more registers.

	# Actually, let me just be straightforward:
	movq	%rdi, %r12     # r12 = ni
	movq	%rsi, %r13     # r13 = nj
	movq	%rdx, %r14     # r14 = nk
	movq	%rcx, %r15     # r15 = nl
	movq	%r8,  %rbx     # rbx = nm
	movq	%r9,  %r10     # r10 = E

	# Load from stack
	movq	8(%rsp),  %r11     # r11 = A
	# B, F, C, D, G: I'll load them when needed or keep on stack.
	# Let me use rsi for B temporarily? No, r13 = nj.
	# I'll just reference them from the stack.
	# B at 16(%rsp), F at 24(%rsp), C at 32(%rsp), D at 40(%rsp), G at 48(%rsp)

	# ============================================================
	# Phase 1: Compute E = A * B
	# E is ni x nj, A is ni x nk, B is nk x nj
	# for i in [0, ni):
	#   for j in [0, nj):
	#     E[i*nj + j] = 0
	#     for k in [0, nk):
	#       E[i*nj+j] += A[i*nk+k] * B[k*nj+j]
	# ============================================================

	# We'll do straightforward triple loop.
	# i loop
	movq	$0, %rax       # i = 0
.Lp1_i_loop:
	cmpq	%r12, %rax
	jge	.Lp1_done

	# j loop
	movq	$0, %rcx       # j = 0
.Lp1_j_loop:
	cmpq	%r13, %rcx
	jge	.Lp1_i_next

	# Initialize E[i*nj + j] = 0
	# index = rax * r13 + rcx
	movq	%r13, %rdx
	imulq	%rax, %rdx
	addq	%rcx, %rdx
	mulq	$8, %rdx       # offset in bytes
	# Store 0.0
	movq	$0, %xmm0
	movlpd	%xmm0, (%r10, %rdx)
	movhpd	%xmm0, 8(%r10, %rdx)

	# k loop: accumulate
	movsd	0, %xmm0       # accumulator = 0.0
	movq	$0, %rdi       # k = 0
.Lp1_k_loop:
	cmpq	%r14, %rdi
	jge	.Lp1_k_done

	# a_val = A[i*nk + k]
	# index_a = rax * r14 + rdi
	movq	%r14, %rsi
	imulq	%rax, %rsi
	addq	%rdi, %rsi
	mulq	$8, %rsi
	movsd	(%r11, %rsi), %xmm1

	# b_val = B[k*nj + j]
	# index_b = rdi * r13 + rcx
	movq	%r13, %rsi
	imulq	%rdi, %rsi
	addq	%rcx, %rsi
	mulq	$8, %rsi
	# B is at 16(%rsp)
	movsd	16(%rsp, %rsi), %xmm2

	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0

	incq	%rdi
	jmp	.Lp1_k_loop
.Lp1_k_done:
	# Store back to E[i*nj + j]
	movsd	%xmm0, (%r10, %rdx)

	# Next j
	incq	%rcx
	jmp	.Lp1_j_loop
.Lp1_i_next:
	incq	%rax
	jmp	.Lp1_i_loop
.Lp1_done:

	# ============================================================
	# Phase 2: Compute F = C * D
	# F is nj x nl, C is nj x nm, D is nm x nl
	# for i in [0, nj):
	#   for j in [0, nl):
	#     F[i*nl + j] = 0
	#     for k in [0, nm):
	#       F[i*nl+j] += C[i*nm+k] * D[k*nl+j]
	# ============================================================

	movq	$0, %rax       # i (over nj)
.Lp2_i_loop:
	cmpq	%r13, %rax
	jge	.Lp2_done

	movq	$0, %rcx       # j (over nl)
.Lp2_j_loop:
	cmpq	%r15, %rcx
	jge	.Lp2_i_next

	# F index = rax * r15 + rcx
	movq	%r15, %rdx
	imulq	%rax, %rdx
	addq	%rcx, %rdx
	mulq	$8, %rdx
	movq	$0, %xmm0
	movlpd	%xmm0, (%r8, %rdx)
	movhpd	%xmm0, 8(%r8, %rdx)

	# k loop
	movsd	0, %xmm0
	movq	$0, %rdi       # k
.Lp2_k_loop:
	cmpq	%rbx, %rdi
	jge	.Lp2_k_done

	# C[i*nm + k], C at 32(%rsp)
	movq	%rbx, %rsi
	imulq	%rax, %rsi
	addq	%rdi, %rsi
	mulq	$8, %rsi
	movsd	32(%rsp, %rsi), %xmm1

	# D[k*nl + j], D at 40(%rsp)
	movq	%r15, %rsi
	imulq	%rdi, %rsi
	addq	%rcx, %rsi
	mulq	$8, %rsi
	movsd	40(%rsp, %rsi), %xmm2

	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0

	incq	%rdi
	jmp	.Lp2_k_loop
.Lp2_k_done:
	movsd	%xmm0, (%r8, %rdx)

	incq	%rcx
	jmp	.Lp2_j_loop
.Lp2_i_next:
	incq	%rax
	jmp	.Lp2_i_loop
.Lp2_done:

	# ============================================================
	# Phase 3: Compute G = E * F
	# G is ni x nl, E is ni x nj, F is nj x nl
	# for i in [0, ni):
	#   for j in [0, nl):
	#     G[i*nl + j] = 0
	#     for k in [0, nj):
	#       G[i*nl+j] += E[i*nj+k] * F[k*nl+j]
	# ============================================================

	# G is at 48(%rsp)
	movq	$0, %rax       # i (over ni)
.Lp3_i_loop:
	cmpq	%r12, %rax
	jge	.Lp3_done

	movq	$0, %rcx       # j (over nl)
.Lp3_j_loop:
	cmpq	%r15, %rcx
	jge	.Lp3_i_next

	# G index = rax * r15 + rcx
	movq	%r15, %rdx
	imulq	%rax, %rdx
	addq	%rcx, %rdx
	mulq	$8, %rdx
	movq	$0, %xmm0
	movlpd	%xmm0, 48(%rsp, %rdx)
	movhpd	%xmm0, 56(%rsp, %rdx)

	# k loop
	movsd	0, %xmm0
	movq	$0, %rdi       # k (over nj)
.Lp3_k_loop:
	cmpq	%r13, %rdi
	jge	.Lp3_k_done

	# E[i*nj + k]
	movq	%r13, %rsi
	imulq	%rax, %rsi
	addq	%rdi, %rsi
	mulq	$8, %rsi
	movsd	(%r10, %rsi), %xmm1

	# F[k*nl + j], F at r8
	movq	%r15, %rsi
	imulq	%rdi, %rsi
	addq	%rcx, %rsi
	mulq	$8, %rsi
	movsd	(%r8, %rsi), %xmm2

	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0

	incq	%rdi
	jmp	.Lp3_k_loop
.Lp3_k_done:
	movsd	%xmm0, 48(%rsp, %rdx)

	incq	%rcx
	jmp	.Lp3_j_loop
.Lp3_i_next:
	incq	%rax
	jmp	.Lp3_i_loop
.Lp3_done:

	# Epilogue
	movq	%rbp, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size mm3, .-mm3

	.text
	.globl mm3
	.type mm3, @function

mm3:
	# Save callee-saved registers we will use
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# Arguments (System V x86-64):
	# rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm
	# r9 = E, [rsp+40] = A, [rsp+48] = B, [rsp+56] = F
	# [rsp+64] = C, [rsp+72] = D, [rsp+80] = G

	# Save all scalar arguments to registers we control
	movq %rdi, %r10    # ni
	movq %rsi, %r11    # nj
	movq %rdx, %r13    # nk
	movq %rcx, %r12    # nl
	movq %r8,  %r14    # nm
	movq %r9,  %rdi    # E

	# Load pointer arguments from stack
	# After 5 pushes, rsp has moved down by 40 bytes.
	# Original caller's rsp is at rsp+40
	# A is at original_rsp+40 = rsp+80? Let me recalculate.
	
	# Let's use a frame pointer approach or just be very careful.
	# Original: rsp points to return address.
	# push %rbx: rsp -= 8, [rsp] = rbx
	# push %r12: rsp -= 8, [rsp] = r12
	# push %r13: rsp -= 8, [rsp] = r13
	# push %r14: rsp -= 8, [rsp] = r14
	# push %r15: rsp -= 8, [rsp] = r15
	# Now rsp is 40 bytes below original rsp.
	# The 7th arg (A) is at original_rsp + 48 (since first 6 args are in registers, 7th is at [orig_rsp+8])
	# Wait, System V: args 1-6 in registers, arg 7 at [rsp+8], arg 8 at [rsp+16], etc.
	# So A (arg 7) is at orig_rsp + 8
	# B (arg 8) is at orig_rsp + 16
	# F (arg 9) is at orig_rsp + 24
	# C (arg 10) is at orig_rsp + 32
	# D (arg 11) is at orig_rsp + 40
	# G (arg 12) is at orig_rsp + 48
	
	# Current rsp = orig_rsp - 40
	# So orig_rsp = current_rsp + 40
	# A at current_rsp + 40 + 8 = current_rsp + 48
	# B at current_rsp + 40 + 16 = current_rsp + 56
	# F at current_rsp + 40 + 24 = current_rsp + 64
	# C at current_rsp + 40 + 32 = current_rsp + 72
	# D at current_rsp + 40 + 40 = current_rsp + 80
	# G at current_rsp + 40 + 48 = current_rsp + 88

	movq 48(%rsp), %r8     # A
	movq 56(%rsp), %r9     # B
	movq 64(%rsp), %rbx    # F
	movq 72(%rsp), %rcx    # C
	movq 80(%rsp), %rdx    # D
	movq 88(%rsp), %rsi    # G

	# ===================================================================
	# Step 1: E = A * B
	# E is ni x nj, A is ni x nk, B is nk x nj
	# ===================================================================
	movq $0, %rax
.L1_i:
	cmpq %r10, %rax
	jge .L1_end
	movq $0, %r15
.L1_j:
	cmpq %r11, %r15
	jge .L1_next_i
	pxor %xmm0, %xmm0
	movq $0, %r14
.L1_k:
	cmpq %r13, %r14
	jge .L1_store_e
	# A[i][k]: index = i*nk + k
	movq %rax, %r12
	imulq %r13, %r12
	addq %r14, %r12
	shlq $3, %r12
	movsd (%r8,%r12), %xmm1
	# B[k][j]: index = k*nj + j
	movq %r14, %r12
	imulq %r11, %r12
	addq %r15, %r12
	shlq $3, %r12
	movsd (%r9,%r12), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	incq %r14
	jmp .L1_k
.L1_store_e:
	# E[i][j]: index = i*nj + j
	movq %rax, %r12
	imulq %r11, %r12
	addq %r15, %r12
	shlq $3, %r12
	movsd %xmm0, (%rdi,%r12)
	incq %r15
	jmp .L1_j
.L1_next_i:
	incq %rax
	jmp .L1_i
.L1_end:

	# ===================================================================
	# Step 2: F = C * D
	# F is nj x nl, C is nj x nm, D is nm x nl
	# ===================================================================
	movq $0, %rax
.L2_i:
	cmpq %r11, %rax
	jge .L2_end
	movq $0, %r15
.L2_j:
	cmpq %r12, %r15
	jge .L2_next_i
	pxor %xmm0, %xmm0
	movq $0, %r13
.L2_k:
	cmpq %r14, %r13
	jge .L2_store_f
	# C[i][k]: index = i*nm + k
	movq %rax, %r12
	imulq %r14, %r12
	addq %r13, %r12
	shlq $3, %r12
	movsd (%rcx,%r12), %xmm1
	# D[k][j]: index = k*nl + j
	movq %r13, %r12
	imulq %r12, %r12
	addq %r15, %r12
	shlq $3, %r12
	movsd (%rdx,%r12), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	incq %r13
	jmp .L2_k
.L2_store_f:
	# F[i][j]: index = i*nl + j
	movq %rax, %r12
	imulq %r12, %r12
	addq %r15, %r12
	shlq $3, %r12
	movsd %xmm0, (%rbx,%r12)
	incq %r15
	jmp .L2_j
.L2_next_i:
	incq %rax
	jmp .L2_i
.L2_end:

	# ===================================================================
	# Step 3: G = E * F
	# G is ni x nl, E is ni x nj, F is nj x nl
	# ===================================================================
	movq $0, %rax
.L3_i:
	cmpq %r10, %rax
	jge .L3_end
	movq $0, %r15
.L3_j:
	cmpq %r12, %r15
	jge .L3_next_i
	pxor %xmm0, %xmm0
	movq $0, %r13
.L3_k:
	cmpq %r11, %r13
	jge .L3_store_g
	# E[i][k]: index = i*nj + k
	movq %rax, %r12
	imulq %r11, %r12
	addq %r13, %r12
	shlq $3, %r12
	movsd (%rdi,%r12), %xmm1
	# F[k][j]: index = k*nl + j
	movq %r13, %r12
	imulq %r12, %r12
	addq %r15, %r12
	shlq $3, %r12
	movsd (%rbx,%r12), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	incq %r13
	jmp .L3_k
.L3_store_g:
	# G[i][j]: index = i*nl + j
	movq %rax, %r12
	imulq %r12, %r12
	addq %r15, %r12
	shlq $3, %r12
	movsd %xmm0, (%rsi,%r12)
	incq %r15
	jmp .L3_j
.L3_next_i:
	incq %rax
	jmp .L3_i
.L3_end:

	# Restore callee-saved registers
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	ret
	.size mm3, .-mm3

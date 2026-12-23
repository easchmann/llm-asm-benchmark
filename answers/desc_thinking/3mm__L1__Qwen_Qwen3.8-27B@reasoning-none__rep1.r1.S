	.text
	.globl mm3
	.type mm3, @function

mm3:
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# Arguments (System V x86-64):
	# rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm
	# r9 = E, [rsp+8+32] = A, [rsp+8+40] = B, [rsp+8+48] = F
	# [rsp+8+56] = C, [rsp+8+64] = D, [rsp+8+72] = G

	movq %rdi, %r10    # ni
	movq %rsi, %r11    # nj
	movq %rdx, %r13    # nk
	movq %rcx, %r12    # nl
	movq %r8,  %r14    # nm
	movq %r9,  %rdi    # E

	# Load A, B, F, C, D, G from stack
	addq $8, %rsp       # adjust to access args on stack (after pushes)
	# After 5 pushes, rsp points to last pushed reg. The first arg is at rsp+8 (original rsp + 8)
	# Actually, let's be more careful.
	# Original stack: [rdi][rsi][rdx][rcx][r8][r9][A][B][F][C][D][G]
	# After push %rbx: [rbx][rdi][rsi][rdx][rcx][r8][r9][A][B][F][C][D][G]
	# After push %r12: [r12][rbx][rdi][rsi][rdx][rcx][r8][r9][A][B][F][C][D][G]
	# After push %r13: [r13][r12][rbx][rdi][rsi][rdx][rcx][r8][r9][A][B][F][C][D][G]
	# After push %r14: [r14][r13][r12][rbx][rdi][rsi][rdx][rcx][r8][r9][A][B][F][C][D][G]
	# After push %r15: [r15][r14][r13][r12][rbx][rdi][rsi][rdx][rcx][r8][r9][A][B][F][C][D][G]
	# So A is at rsp+6*8 = rsp+48
	# B is at rsp+56
	# F is at rsp+64
	# C is at rsp+72
	# D is at rsp+80
	# G is at rsp+88

	movq 48(%rsp), %r8     # A
	movq 56(%rsp), %r9     # B
	movq 64(%rsp), %rbx    # F
	movq 72(%rsp), %rcx    # C
	movq 80(%rsp), %rdx    # D
	movq 88(%rsp), %rsi    # G

	# Step 1: E = A*B
	# E is ni x nj, A is ni x nk, B is nk x nj
	movq $0, %rax
.L1_i:
	cmpq %r10, %rax
	jge .L1_end
	movq $0, %r15
.L1_j:
	cmpq %r11, %r15
	jge .L1_next
	pxor %xmm0, %xmm0
	movq $0, %r14
.L1_k:
	cmpq %r13, %r14
	jge .L1_store
	# A[i][k]: A is ni x nk, index = i*nk + k
	movq %rax, %r12
	imulq %r13, %r12
	addq %r14, %r12
	shlq $3, %r12
	movsd (%r8,%r12), %xmm1
	# B[k][j]: B is nk x nj, index = k*nj + j
	movq %r14, %r12
	imulq %r11, %r12
	addq %r15, %r12
	shlq $3, %r12
	movsd (%r9,%r12), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	incq %r14
	jmp .L1_k
.L1_store:
	# E[i][j]: E is ni x nj, index = i*nj + j
	movq %rax, %r12
	imulq %r11, %r12
	addq %r15, %r12
	shlq $3, %r12
	movsd %xmm0, (%rdi,%r12)
	incq %r15
	jmp .L1_j
.L1_next:
	incq %rax
	jmp .L1_i
.L1_end:

	# Step 2: F = C*D
	# F is nj x nl, C is nj x nm, D is nm x nl
	movq $0, %rax
.L2_i:
	cmpq %r11, %rax
	jge .L2_end
	movq $0, %r15
.L2_j:
	cmpq %r12, %r15
	jge .L2_next
	pxor %xmm0, %xmm0
	movq $0, %r13
.L2_k:
	cmpq %r14, %r13
	jge .L2_store
	# C[i][k]: C is nj x nm, index = i*nm + k
	movq %rax, %r12
	imulq %r14, %r12
	addq %r13, %r12
	shlq $3, %r12
	movsd (%rcx,%r12), %xmm1
	# D[k][j]: D is nm x nl, index = k*nl + j
	movq %r13, %r12
	imulq %r12, %r12
	addq %r15, %r12
	shlq $3, %r12
	movsd (%rdx,%r12), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	incq %r13
	jmp .L2_k
.L2_store:
	# F[i][j]: F is nj x nl, index = i*nl + j
	movq %rax, %r12
	imulq %r12, %r12
	addq %r15, %r12
	shlq $3, %r12
	movsd %xmm0, (%rbx,%r12)
	incq %r15
	jmp .L2_j
.L2_next:
	incq %rax
	jmp .L2_i
.L2_end:

	# Step 3: G = E*F
	# G is ni x nl, E is ni x nj, F is nj x nl
	movq $0, %rax
.L3_i:
	cmpq %r10, %rax
	jge .L3_end
	movq $0, %r15
.L3_j:
	cmpq %r12, %r15
	jge .L3_next
	pxor %xmm0, %xmm0
	movq $0, %r13
.L3_k:
	cmpq %r11, %r13
	jge .L3_store
	# E[i][k]: E is ni x nj, index = i*nj + k
	movq %rax, %r12
	imulq %r11, %r12
	addq %r13, %r12
	shlq $3, %r12
	movsd (%rdi,%r12), %xmm1
	# F[k][j]: F is nj x nl, index = k*nl + j
	movq %r13, %r12
	imulq %r12, %r12
	addq %r15, %r12
	shlq $3, %r12
	movsd (%rbx,%r12), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	incq %r13
	jmp .L3_k
.L3_store:
	# G[i][j]: G is ni x nl, index = i*nl + j
	movq %rax, %r12
	imulq %r12, %r12
	addq %r15, %r12
	shlq $3, %r12
	movsd %xmm0, (%rsi,%r12)
	incq %r15
	jmp .L3_j
.L3_next:
	incq %rax
	jmp .L3_i
.L3_end:

	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	ret
	.size mm3, .-mm3

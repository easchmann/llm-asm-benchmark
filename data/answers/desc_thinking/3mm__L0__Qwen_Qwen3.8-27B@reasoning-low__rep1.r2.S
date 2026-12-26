	.text
	.globl mm3
	.type mm3, @function

mm3:
	push %rbp
	mov %rsp, %rbp
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	push %r11
	push %r10

	# Arguments at entry:
	# rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
	# [rbp+16]=A, [rbp+24]=B, [rbp+32]=F, [rbp+40]=C, [rbp+48]=D, [rbp+56]=G

	# Save to local slots
	mov %rdi, -8(%rbp)     # ni
	mov %rsi, -16(%rbp)    # nj
	mov %rdx, -24(%rbp)    # nk
	mov %rcx, -32(%rbp)    # nl
	mov %r8,  -40(%rbp)    # nm
	mov %r9,  -48(%rbp)    # E
	mov 16(%rbp), %rax
	mov %rax, -56(%rbp)    # A
	mov 24(%rbp), %rax
	mov %rax, -64(%rbp)    # B
	mov 32(%rbp), %rax
	mov %rax, -72(%rbp)    # F
	mov 40(%rbp), %rax
	mov %rax, -80(%rbp)    # C
	mov 48(%rbp), %rax
	mov %rax, -88(%rbp)    # D
	mov 56(%rbp), %rax
	mov %rax, -96(%rbp)    # G

	# ========== Phase 1: E = A * B ==========
	# A: ni x nk, B: nk x nj, E: ni x nj
	mov -8(%rbp), %rbx      # ni
	mov -16(%rbp), %r12     # nj
	mov -24(%rbp), %r13     # nk
	mov -48(%rbp), %r14     # E
	mov -56(%rbp), %r15     # A
	mov -64(%rbp), %r11     # B
	mov %r12, %r10
	shl $3, %r10            # r10 = nj*8 (B column stride)

	xor %rax, %rax
.L1_outer:
	cmp %rbx, %rax
	jge .L1_done
	mov %rax, %r8
	imul %r13, %r8
	shl $3, %r8
	lea (%r15, %r8), %r8    # r8 = &A[i][0]
	mov %rax, %r9
	imul %r12, %r9
	shl $3, %r9
	lea (%r14, %r9), %r9    # r9 = &E[i][0]
	xor %rcx, %rcx
.L1_middle:
	cmp %r12, %rcx
	jge .L1_mid_done
	mov %rcx, %rdx
	imul %r12, %rdx
	shl $3, %rdx
	lea (%r11, %rdx), %rsi  # rsi = &B[0][j]
	xorpd %xmm0, %xmm0
	mov %r8, %rdi
	mov %r13, %rdx
.L1_inner:
	test %rdx, %rdx
	jz .L1_i_done
	movsd (%rdi), %xmm1
	mulsd (%rsi), %xmm1
	addsd %xmm1, %xmm0
	add $8, %rdi
	add %r10, %rsi
	dec %rdx
	jmp .L1_inner
.L1_i_done:
	movsd %xmm0, (%r9)
	add $8, %r9
	inc %rcx
	jmp .L1_middle
.L1_mid_done:
	inc %rax
	jmp .L1_outer
.L1_done:

	# ========== Phase 2: F = C * D ==========
	# C: nj x nm, D: nm x nl, F: nj x nl
	mov -16(%rbp), %rbx     # nj
	mov -32(%rbp), %r12     # nl
	mov -40(%rbp), %r13     # nm
	mov -72(%rbp), %r14     # F
	mov -80(%rbp), %r15     # C
	mov -88(%rbp), %r11     # D
	mov %r12, %r10
	shl $3, %r10            # r10 = nl*8 (D column stride)

	xor %rax, %rax
.L2_outer:
	cmp %rbx, %rax
	jge .L2_done
	mov %rax, %r8
	imul %r13, %r8
	shl $3, %r8
	lea (%r15, %r8), %r8    # r8 = &C[i][0]
	mov %rax, %r9
	imul %r12, %r9
	shl $3, %r9
	lea (%r14, %r9), %r9    # r9 = &F[i][0]
	xor %rcx, %rcx
.L2_middle:
	cmp %r12, %rcx
	jge .L2_mid_done
	mov %rcx, %rdx
	imul %r12, %rdx
	shl $3, %rdx
	lea (%r11, %rdx), %rsi  # rsi = &D[0][j]
	xorpd %xmm0, %xmm0
	mov %r8, %rdi
	mov %r13, %rdx
.L2_inner:
	test %rdx, %rdx
	jz .L2_i_done
	movsd (%rdi), %xmm1
	mulsd (%rsi), %xmm1
	addsd %xmm1, %xmm0
	add $8, %rdi
	add %r10, %rsi
	dec %rdx
	jmp .L2_inner
.L2_i_done:
	movsd %xmm0, (%r9)
	add $8, %r9
	inc %rcx
	jmp .L2_middle
.L2_mid_done:
	inc %rax
	jmp .L2_outer
.L2_done:

	# ========== Phase 3: G = E * F ==========
	# E: ni x nj, F: nj x nl, G: ni x nl
	mov -8(%rbp), %rbx      # ni
	mov -32(%rbp), %r12     # nl
	mov -16(%rbp), %r13     # nj
	mov -96(%rbp), %r14     # G
	mov -48(%rbp), %r15     # E
	mov -72(%rbp), %r11     # F
	mov %r12, %r10
	shl $3, %r10            # r10 = nl*8 (F column stride)

	xor %rax, %rax
.L3_outer:
	cmp %rbx, %rax
	jge .L3_done
	mov %rax, %r8
	imul %r13, %r8
	shl $3, %r8
	lea (%r15, %r8), %r8    # r8 = &E[i][0]
	mov %rax, %r9
	imul %r12, %r9
	shl $3, %r9
	lea (%r14, %r9), %r9    # r9 = &G[i][0]
	xor %rcx, %rcx
.L3_middle:
	cmp %r12, %rcx
	jge .L3_mid_done
	mov %rcx, %rdx
	imul %r12, %rdx
	shl $3, %rdx
	lea (%r11, %rdx), %rsi  # rsi = &F[0][j]
	xorpd %xmm0, %xmm0
	mov %r8, %rdi
	mov %r13, %rdx
.L3_inner:
	test %rdx, %rdx
	jz .L3_i_done
	movsd (%rdi), %xmm1
	mulsd (%rsi), %xmm1
	addsd %xmm1, %xmm0
	add $8, %rdi
	add %r10, %rsi
	dec %rdx
	jmp .L3_inner
.L3_i_done:
	movsd %xmm0, (%r9)
	add $8, %r9
	inc %rcx
	jmp .L3_middle
.L3_mid_done:
	inc %rax
	jmp .L3_outer
.L3_done:

	# Epilogue
	pop %r10
	pop %r11
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	pop %rbp
	ret

	.size mm3, .-mm3
